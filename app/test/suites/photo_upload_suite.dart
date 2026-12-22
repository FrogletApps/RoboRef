import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/services/photo_compressor.dart';
import 'package:roboref/features/incidents/services/photo_constants.dart';
import 'package:roboref/features/incidents/services/photo_picker_service.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/widgets/note_photo_strip.dart';
import 'package:roboref/features/incidents/widgets/note_photo_viewer_dialog.dart';
import 'package:roboref/features/matches/state/match_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/teams/state/team_controller.dart';
import 'package:roboref/l10n/app_localizations.dart';

Uint8List createTestJpeg({int width = 64, int height = 48}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(40, 120, 210));
  return Uint8List.fromList(img.encodeJpg(image, quality: 75));
}

class _FakePhotoPickerService extends PhotoPickerService {
  final PickedPhotoData? nextCameraPhoto;
  final List<PickedPhotoData> nextGalleryPhotos;
  final bool throwOnCamera;
  final Object? cameraError;
  final Object? galleryError;

  _FakePhotoPickerService({
    this.nextCameraPhoto,
    this.nextGalleryPhotos = const [],
    this.throwOnCamera = false,
    this.cameraError,
    this.galleryError,
  });

  @override
  Future<PickedPhotoData?> pickFromCamera() async {
    if (cameraError != null) {
      throw cameraError!;
    }
    if (throwOnCamera) {
      throw Exception('Camera failure');
    }
    return nextCameraPhoto;
  }

  @override
  Future<List<PickedPhotoData>> pickFromGallery({int maxCount = kMaxPhotosPerNote}) async {
    if (galleryError != null) {
      throw galleryError!;
    }
    return nextGalleryPhotos.take(maxCount).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Photo Permission Error Classification', () {
    test('isCameraPermissionDeniedCode identifies camera and generic permission codes', () {
      for (final code in [
        'camera_access_denied',
        'camera_access_restricted',
        'CAMERA_ACCESS_DENIED',
        'camera_permission_denied',
        'permission_denied',
        'access_denied',
        'not_authorized',
      ]) {
        expect(isCameraPermissionDeniedCode(code), isTrue, reason: 'Expected true for "$code"');
      }

      for (final code in [
        'photo_access_denied',
        'invalid_image',
        'already_active',
        'no_available_camera',
        '',
      ]) {
        expect(isCameraPermissionDeniedCode(code), isFalse, reason: 'Expected false for "$code"');
      }
    });

    test('isPhotoLibraryPermissionDeniedCode identifies photo library and generic permission codes', () {
      for (final code in [
        'photo_access_denied',
        'photo_access_restricted',
        'PHOTO_ACCESS_DENIED',
        'photo_permission_denied',
        'photo_library_access_denied',
        'gallery_access_denied',
        'storage_permission_denied',
        'permission_denied',
        'access_denied',
      ]) {
        expect(
          isPhotoLibraryPermissionDeniedCode(code),
          isTrue,
          reason: 'Expected true for "$code"',
        );
      }

      for (final code in [
        'camera_access_denied',
        'invalid_image',
        'already_active',
        '',
      ]) {
        expect(
          isPhotoLibraryPermissionDeniedCode(code),
          isFalse,
          reason: 'Expected false for "$code"',
        );
      }
    });
  });

  group('Photo Compression & EXIF Stripping', () {
    test('resizes large images to <= 1024px and outputs JPEG <= 250 KB', () async {
      final largeImg = img.Image(width: 1200, height: 900);
      img.fill(largeImg, color: img.ColorRgb8(200, 60, 40));
      final rawBmp = Uint8List.fromList(img.encodeBmp(largeImg));

      final result = await compressPhotoBytes(rawBmp);
      expect(result, isNotNull);
      expect(result!.mimeType, 'image/jpeg');
      expect(result.bytes.lengthInBytes, lessThanOrEqualTo(kMaxPhotoSizeBytes));
      // JPEG magic header FF D8 FF
      expect(result.bytes[0], 0xFF);
      expect(result.bytes[1], 0xD8);
      expect(result.bytes[2], 0xFF);

      final decoded = img.decodeImage(result.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(kMaxPhotoDimension));
      expect(decoded.height, lessThanOrEqualTo(kMaxPhotoDimension));
      expect(decoded.exif.isEmpty, isTrue);
    });
  });

  group('Offline Storage, 20-Photo Cap & Two-Phase Photo Sync', () {
    late AppDatabase db;
    late SharedPreferences prefs;
    const sku = 'RE-V5RC-26-5555';

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-local',
        'server_url': 'http://localhost:8080',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('saves photos offline without network and enforces 20 photos per note cap', () async {
      await db.upsertEvent(
        EventsCompanion(
          sku: const drift.Value(sku),
          name: const drift.Value('Offline Event'),
          program: const drift.Value('V5RC'),
          season: const drift.Value('2026-2027'),
          startDate: const drift.Value('2026-11-29'),
          endDate: const drift.Value('2026-11-29'),
          updatedAt: const drift.Value(1000),
          isShared: const drift.Value(false),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final sampleBytes = createTestJpeg();
      final attachments = List.generate(
        25,
        (i) => PendingPhotoAttachment(
          id: 'photo-$i',
          bytes: sampleBytes,
        ),
      );

      await container.read(incidentControllerProvider.notifier).addNote(
            teamNumber: '1234A',
            ruleCodes: const ['<G1>'],
            severity: 'minor',
            notes: 'Offline note with many photos',
            photos: attachments,
          );

      final notes = await db.watchNotesForSku(sku).first;
      expect(notes.length, 1);
      final savedIds = parsePhotoIdsList(notes.first.photoIdsJson);
      expect(savedIds.length, kMaxPhotosPerNote);

      final localPhotos = await db.getPhotosForNote(notes.first.id);
      expect(localPhotos.length, kMaxPhotosPerNote);
      expect(localPhotos.first.bytes, isNotNull);
      expect(localPhotos.first.isSynced, isFalse);

      // Edit note: remove 1 photo, add 1 new photo -> records edit history
      final kept = savedIds.sublist(1); // 19 kept
      await container.read(incidentControllerProvider.notifier).updateNote(
            id: notes.first.id,
            teamNumber: '1234A',
            ruleCodes: const ['<G1>'],
            severity: 'minor',
            notes: 'Offline note with many photos',
            keepPhotoIds: kept,
            addedPhotos: [
              PendingPhotoAttachment(id: 'photo-new', bytes: sampleBytes),
            ],
          );

      final updatedNotes = await db.watchNotesForSku(sku).first;
      final updatedIds = parsePhotoIdsList(updatedNotes.first.photoIdsJson);
      expect(updatedIds.length, 20);
      expect(updatedIds.contains('photo-0'), isFalse);
      expect(updatedIds.contains('photo-new'), isTrue);

      final history = parseNoteEditHistory(updatedNotes.first.editHistoryJson);
      expect(history.length, 1);
      expect(history.first.changes.photoCount, isNotNull);
    });

    test('uploads local photos before pushing notes, downloads remote photos, handles 410 expiry, and deletes removed photos', () async {
      await db.upsertEvent(
        EventsCompanion(
          sku: const drift.Value(sku),
          name: const drift.Value('Shared Event'),
          program: const drift.Value('V5RC'),
          season: const drift.Value('2026-2027'),
          startDate: const drift.Value('2026-11-29'),
          endDate: const drift.Value('2026-11-29'),
          updatedAt: const drift.Value(1000),
          isShared: const drift.Value(true),
          shareId: const drift.Value('SHR123'),
          shareRole: const drift.Value('admin'),
        ),
      );

      final localJpeg = createTestJpeg(width: 40, height: 30);
      final remoteJpeg = createTestJpeg(width: 32, height: 32);
      final requestOrder = <String>[];
      final deletedOnServer = <String>[];

      final mockClient = MockClient((request) async {
        final path = request.url.path;
        requestOrder.add('${request.method} $path');

        if (request.method == 'POST' && path == '/api/photos/upload') {
          expect(request.url.queryParameters['shareId'], 'SHR123');
          expect(request.url.queryParameters['deviceId'], 'dev-local');
          expect(request.bodyBytes, localJpeg);
          return http.Response(jsonEncode({'success': true}), 200);
        }

        if (request.method == 'POST' && path == '/api/sync/push') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = body['changes'] as List;
          expect(changes.isNotEmpty, isTrue);
          return http.Response(
            jsonEncode({'success': true, 'latestVersion': 1, 'appliedCount': changes.length}),
            200,
          );
        }

        if (request.method == 'GET' && path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': sku,
              'latestVersion': 2,
              'changes': [
                {
                  'id': 'remote-note-1',
                  'sku': sku,
                  'teamNumber': '9999X',
                  'matchId': 'Q5',
                  'ruleCodes': ['<SG1>'],
                  'severity': 'major',
                  'notes': 'Remote peer note with photos',
                  'refereeName': 'Peer Ref',
                  'deviceId': 'dev-peer',
                  'createdAt': 5000,
                  'updatedAt': 5000,
                  'photoIds': ['remote-photo-ok', 'remote-photo-expired'],
                  'isDeleted': false,
                  'version': 2,
                },
              ],
            }),
            200,
          );
        }

        if (request.method == 'GET' && path == '/api/photos/remote-photo-ok') {
          return http.Response.bytes(
            remoteJpeg,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }

        if (request.method == 'GET' && path == '/api/photos/remote-photo-expired') {
          return http.Response(jsonEncode({'error': 'Photo has expired', 'expired': true}), 410);
        }

        if (request.method == 'DELETE' && path.startsWith('/api/photos/')) {
          deletedOnServer.add(path.split('/').last);
          return http.Response(jsonEncode({'success': true, 'deleted': true}), 200);
        }

        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncClientHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      // Add a local note with 1 photo -> triggers sync
      await container.read(incidentControllerProvider.notifier).addNote(
            teamNumber: '1114A',
            ruleCodes: const ['<G1>'],
            severity: 'minor',
            notes: 'Local photo note',
            photos: [PendingPhotoAttachment(id: 'local-photo-1', bytes: localJpeg)],
          );

      // Wait for background sync triggered by addNote
      await container.read(incidentControllerProvider.notifier).triggerSync();

      // Verify local photo was uploaded BEFORE note push
      final uploadIdx = requestOrder.indexOf('POST /api/photos/upload');
      final pushIdx = requestOrder.indexOf('POST /api/sync/push');
      expect(uploadIdx, greaterThanOrEqualTo(0));
      expect(pushIdx, greaterThan(uploadIdx));

      // Verify remote photos were reconciled: one downloaded, one marked expired
      final remotePhotos = await db.getPhotosForNote('remote-note-1');
      final okPhoto = remotePhotos.firstWhere((p) => p.id == 'remote-photo-ok');
      final expPhoto = remotePhotos.firstWhere((p) => p.id == 'remote-photo-expired');

      expect(okPhoto.bytes, equals(remoteJpeg));
      expect(okPhoto.serverExpired, isFalse);
      expect(expPhoto.bytes, isNull);
      expect(expPhoto.serverExpired, isTrue);

      // Verify deleting the local note triggers server photo deletion
      final localNotes = await db.watchNotesForSku(sku).first;
      final localNote = localNotes.firstWhere((n) => n.teamNumber == '1114A');
      await container.read(incidentControllerProvider.notifier).deleteNote(localNote.id);
      await container.read(incidentControllerProvider.notifier).triggerSync();

      expect(deletedOnServer, contains('local-photo-1'));
    });
  });

  group('Photo UI Widget Tests', () {
    const sku = 'RE-V5RC-26-7777';

    testWidgets('NotePhotoStrip renders cached, expired, and pending thumbnails and opens full-screen viewer', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-ui',
        'server_url': 'http://localhost:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final jpeg = createTestJpeg();
      const noteId = 'ui-note-1';

      final note = IncidentNote(
        id: noteId,
        sku: sku,
        teamNumber: '2056A',
        matchId: 'Q1',
        ruleCodesJson: jsonEncode(['<G1>']),
        severity: 'minor',
        notes: 'Check mechanism',
        refereeName: 'Head Ref',
        deviceId: 'dev-ui',
        createdAt: 1000,
        updatedAt: 1000,
        editHistoryJson: '[]',
        photoIdsJson: jsonEncode(['p-ok', 'p-exp', 'p-pend']),
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: true,
      );

      final fakePhotos = [
        NotePhoto(
          id: 'p-ok',
          noteId: noteId,
          sku: sku,
          mimeType: 'image/jpeg',
          bytes: jpeg,
          sizeBytes: jpeg.lengthInBytes,
          createdAt: 1001,
          isDeleted: false,
          isSynced: true,
          serverExpired: false,
        ),
        const NotePhoto(
          id: 'p-exp',
          noteId: noteId,
          sku: sku,
          mimeType: 'image/jpeg',
          bytes: null,
          sizeBytes: 0,
          createdAt: 1002,
          isDeleted: false,
          isSynced: true,
          serverExpired: true,
        ),
        const NotePhoto(
          id: 'p-pend',
          noteId: noteId,
          sku: sku,
          mimeType: 'image/jpeg',
          bytes: null,
          sizeBytes: 0,
          createdAt: 1003,
          isDeleted: false,
          isSynced: true,
          serverExpired: false,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            notePhotosProvider(noteId).overrideWith((ref) => Stream.value(fakePhotos)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: NotePhotoStrip(note: note)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('note_photo_thumb_p-ok')), findsOneWidget);
      expect(find.byKey(const ValueKey('note_photo_expired_p-exp')), findsOneWidget);
      expect(find.byKey(const ValueKey('note_photo_pending_p-pend')), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Tap to load'), findsOneWidget);

      // Tap cached thumbnail -> opens full-screen photo viewer
      await tester.tap(find.byKey(const ValueKey('note_photo_thumb_p-ok')));
      await tester.pumpAndSettle();

      expect(find.byType(NotePhotoViewerDialog), findsOneWidget);
      expect(find.text('Photo 1 of 1'), findsOneWidget);
    });

    testWidgets('AddIncidentSheet allows attaching a photo and saves it to Drift DB', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-ui',
        'server_url': 'http://localhost:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );
      await tester.runAsync(() async {
        await db.upsertEvent(
          EventsCompanion(
            sku: const drift.Value(sku),
            name: const drift.Value('UI Event'),
            program: const drift.Value('V5RC'),
            season: const drift.Value('2026-2027'),
            startDate: const drift.Value('2026-11-29'),
            endDate: const drift.Value('2026-11-29'),
            updatedAt: const drift.Value(1000),
            isShared: const drift.Value(false),
          ),
        );
      });

      final jpeg = createTestJpeg();
      final fakePicker = _FakePhotoPickerService(
        nextCameraPhoto: PickedPhotoData(bytes: jpeg),
        nextGalleryPhotos: [PickedPhotoData(bytes: jpeg)],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            photoPickerServiceProvider.overrideWithValue(fakePicker),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const AddIncidentSheet(initialTeam: '1234A'),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('0/20'), findsNothing);
      expect(find.byKey(const ValueKey('photos_count_badge')), findsNothing);

      // Tap Add Photo -> opens source chooser bottom sheet (on non-web test platform)
      final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
      await tester.ensureVisible(addPhotoBtn);
      await tester.tap(addPhotoBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Take Photo'));
      await tester.pumpAndSettle();

      expect(find.text('1/20'), findsOneWidget);

      // Save note
      final saveBtn = find.text('Save Note');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        final savedNotes = await db.watchNotesForSku(sku).first;
        expect(savedNotes.length, 1);
        final photoIds = parsePhotoIdsList(savedNotes.first.photoIdsJson);
        expect(photoIds.length, 1);

        final savedPhotos = await db.getPhotosForNote(savedNotes.first.id);
        expect(savedPhotos.length, 1);
        expect(savedPhotos.first.bytes, equals(jpeg));
        await db.close();
      });
    });

    testWidgets('AddIncidentSheet hides counter at 0, shows at >=1, and shows limit error at 20 photos', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-ui',
        'server_url': 'http://localhost:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );

      final jpeg = createTestJpeg();
      final fakePicker = _FakePhotoPickerService(
        nextCameraPhoto: PickedPhotoData(bytes: jpeg),
        nextGalleryPhotos: [PickedPhotoData(bytes: jpeg)],
      );

      Widget buildSheet({IncidentNote? existingNote}) {
        return ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            photoPickerServiceProvider.overrideWithValue(fakePicker),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: AddIncidentSheet(
                key: ValueKey(existingNote?.id ?? 'new'),
                initialTeam: '1234A',
                existingNote: existingNote,
              ),
            ),
          ),
        );
      }

      // 1. Starts with 0 photos: counter is hidden.
      await tester.pumpWidget(buildSheet());
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photos_count_badge')), findsNothing);
      expect(find.text('0/20'), findsNothing);

      // Add 1 photo: counter appears as 1/20.
      final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
      await tester.ensureVisible(addPhotoBtn);
      await tester.tap(addPhotoBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photos_count_badge')), findsOneWidget);
      expect(find.text('1/20'), findsOneWidget);

      // Remove the photo: counter disappears again.
      final removeButtons = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('remove_photo_'),
      );
      expect(removeButtons, findsOneWidget);
      await tester.ensureVisible(removeButtons.first);
      await tester.tap(removeButtons.first);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photos_count_badge')), findsNothing);
      expect(find.text('0/20'), findsNothing);

      // 2. Load a note with 20 existing photos: counter shows 20/20, tapping Add Photo shows limit error.
      final twentyIds = List.generate(kMaxPhotosPerNote, (i) => 'p-$i');
      final fullNote = IncidentNote(
        id: 'note-full',
        sku: sku,
        teamNumber: '1234A',
        matchId: 'Q1',
        ruleCodesJson: '[]',
        severity: 'minor',
        notes: 'Max photos test',
        refereeName: 'Head Ref',
        deviceId: 'dev-ui',
        createdAt: 1000,
        updatedAt: 1000,
        editHistoryJson: '[]',
        photoIdsJson: jsonEncode(twentyIds),
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: false,
      );

      await tester.pumpWidget(buildSheet(existingNote: fullNote));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photos_count_badge')), findsOneWidget);
      expect(find.text('20/20'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo_limit_error')), findsNothing);

      final addPhotoBtnFull = find.byKey(const ValueKey('add_photo_button'));
      await tester.ensureVisible(addPhotoBtnFull);
      await tester.tap(addPhotoBtnFull);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photo_limit_error')), findsOneWidget);
      expect(
        find.text('The photo upload limit (20 photos) for this note has been reached'),
        findsOneWidget,
      );

      // Removing a photo clears the limit error and updates the counter to 19/20.
      final removeFirst = find.byKey(const ValueKey('remove_photo_p-0'));
      await tester.ensureVisible(removeFirst);
      await tester.tap(removeFirst);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('photo_limit_error')), findsNothing);
      expect(find.text('19/20'), findsOneWidget);

      await tester.runAsync(() async {
        await db.close();
      });
    });

    testWidgets('AddIncidentSheet shows photo processing error inline inside modal bottom sheet', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-ui',
        'server_url': 'http://localhost:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );
      final fakePicker = _FakePhotoPickerService(throwOnCamera: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            photoPickerServiceProvider.overrideWithValue(fakePicker),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const AddIncidentSheet(initialTeam: '1234A'),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
      await tester.ensureVisible(addPhotoBtn);
      await tester.tap(addPhotoBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Take Photo'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
      final photoErrorBanner = find.descendant(
        of: find.byType(AddIncidentSheet),
        matching: find.byKey(const ValueKey('photo_limit_error')),
      );
      expect(photoErrorBanner, findsOneWidget);
      expect(find.text('Could not process selected photo'), findsOneWidget);

      await tester.runAsync(() async {
        await db.close();
      });
    });

    for (final code in ['camera_access_denied', 'camera_access_restricted']) {
      testWidgets('AddIncidentSheet shows camera permission denied inline error for $code', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          SharedPreferences.setMockInitialValues({
            'current_sku': sku,
            'referee_name': 'Head Ref',
            'device_id': 'dev-ui',
            'server_url': 'http://localhost:8080',
          });
          final prefs = await SharedPreferences.getInstance();
          final db = AppDatabase.forTesting(
            drift.DatabaseConnection(NativeDatabase.memory()),
          );
          final fakePicker = _FakePhotoPickerService(
            cameraError: PlatformException(code: code),
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                databaseProvider.overrideWithValue(db),
                photoPickerServiceProvider.overrideWithValue(fakePicker),
                activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
                activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
                activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
                activeEventProvider.overrideWith((ref) => Stream.value(null)),
              ],
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: Builder(
                    builder: (ctx) => ElevatedButton(
                      onPressed: () {
                        showModalBottomSheet(
                          context: ctx,
                          isScrollControlled: true,
                          builder: (_) => const AddIncidentSheet(initialTeam: '1234A'),
                        );
                      },
                      child: const Text('Open Sheet'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open Sheet'));
          await tester.pumpAndSettle();

          final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
          await tester.ensureVisible(addPhotoBtn);
          await tester.tap(addPhotoBtn);
          await tester.pumpAndSettle();

          await tester.tap(find.text('Take Photo'));
          await tester.pumpAndSettle();

          expect(find.byType(SnackBar), findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          final photoErrorBanner = find.descendant(
            of: find.byType(AddIncidentSheet),
            matching: find.byKey(const ValueKey('photo_limit_error')),
          );
          expect(photoErrorBanner, findsOneWidget);
          expect(
            find.text(
              'Camera access is disabled. You can enable it for RoboRef in your device Settings to take photos.',
            ),
            findsOneWidget,
          );
          expect(
            tester.getSemantics(photoErrorBanner).getSemanticsData().flagsCollection.isLiveRegion,
            isTrue,
          );

          await tester.runAsync(() async {
            await db.close();
          });
        } finally {
          handle.dispose();
        }
      });
    }

    for (final code in ['photo_access_denied', 'photo_access_restricted']) {
      testWidgets('AddIncidentSheet shows photo library permission denied inline error for $code', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          SharedPreferences.setMockInitialValues({
            'current_sku': sku,
            'referee_name': 'Head Ref',
            'device_id': 'dev-ui',
            'server_url': 'http://localhost:8080',
          });
          final prefs = await SharedPreferences.getInstance();
          final db = AppDatabase.forTesting(
            drift.DatabaseConnection(NativeDatabase.memory()),
          );
          final fakePicker = _FakePhotoPickerService(
            galleryError: PlatformException(code: code),
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                databaseProvider.overrideWithValue(db),
                photoPickerServiceProvider.overrideWithValue(fakePicker),
                activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
                activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
                activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
                activeEventProvider.overrideWith((ref) => Stream.value(null)),
              ],
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: Builder(
                    builder: (ctx) => ElevatedButton(
                      onPressed: () {
                        showModalBottomSheet(
                          context: ctx,
                          isScrollControlled: true,
                          builder: (_) => const AddIncidentSheet(initialTeam: '1234A'),
                        );
                      },
                      child: const Text('Open Sheet'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open Sheet'));
          await tester.pumpAndSettle();

          final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
          await tester.ensureVisible(addPhotoBtn);
          await tester.tap(addPhotoBtn);
          await tester.pumpAndSettle();

          await tester.tap(find.text('Choose from Library'));
          await tester.pumpAndSettle();

          expect(find.byType(SnackBar), findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          final photoErrorBanner = find.descendant(
            of: find.byType(AddIncidentSheet),
            matching: find.byKey(const ValueKey('photo_limit_error')),
          );
          expect(photoErrorBanner, findsOneWidget);
          expect(
            find.text(
              'Photo library access is disabled. You can enable it for RoboRef in your device Settings to attach photos.',
            ),
            findsOneWidget,
          );
          expect(
            tester.getSemantics(photoErrorBanner).getSemanticsData().flagsCollection.isLiveRegion,
            isTrue,
          );

          await tester.runAsync(() async {
            await db.close();
          });
        } finally {
          handle.dispose();
        }
      });
    }

    testWidgets('AddIncidentSheet falls back to generic processing error for non-permission PlatformException', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Ref',
        'device_id': 'dev-ui',
        'server_url': 'http://localhost:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );
      final fakePicker = _FakePhotoPickerService(
        cameraError: PlatformException(code: 'invalid_image'),
        galleryError: PlatformException(code: 'invalid_image'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            photoPickerServiceProvider.overrideWithValue(fakePicker),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value(const [])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const AddIncidentSheet(initialTeam: '1234A'),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Camera non-permission PlatformException
      final addPhotoBtn = find.byKey(const ValueKey('add_photo_button'));
      await tester.ensureVisible(addPhotoBtn);
      await tester.tap(addPhotoBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo'));
      await tester.pumpAndSettle();

      final photoErrorBanner = find.descendant(
        of: find.byType(AddIncidentSheet),
        matching: find.byKey(const ValueKey('photo_limit_error')),
      );
      expect(photoErrorBanner, findsOneWidget);
      expect(find.text('Could not process selected photo'), findsOneWidget);

      // Gallery non-permission PlatformException
      await tester.ensureVisible(addPhotoBtn);
      await tester.tap(addPhotoBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from Library'));
      await tester.pumpAndSettle();

      expect(photoErrorBanner, findsOneWidget);
      expect(find.text('Could not process selected photo'), findsOneWidget);

      await tester.runAsync(() async {
        await db.close();
      });
    });
  });
}
