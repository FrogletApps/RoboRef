import 'dart:convert';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/state/referee_name_provider.dart';
import 'package:roboref/features/incidents/widgets/note_edit_history_sheet.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Ref Alice',
      'device_id': 'dev-alice',
      'server_url': 'http://127.0.0.1:8080',
    });
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('RefereeNames Drift table', () {
    test('authoritative names are not overwritten by older or newer note snapshots', () async {
      await db.upsertRefereeName(
        deviceId: 'dev-peer',
        refereeName: 'Peer Live Name',
        updatedAt: 1000,
        isAuthoritative: true,
      );

      // Incoming note with higher timestamp (e.g. clock skew) must not downgrade authoritative name
      await db.upsertRefereeName(
        deviceId: 'dev-peer',
        refereeName: 'Stale Snapshot Name',
        updatedAt: 99999,
        isAuthoritative: false,
      );

      final names = await db.getRefereeNameMap();
      expect(names['dev-peer'], 'Peer Live Name');

      // A newer authoritative update replaces it cleanly
      await db.upsertRefereeName(
        deviceId: 'dev-peer',
        refereeName: 'Peer Updated Name',
        updatedAt: 2000,
        isAuthoritative: true,
      );

      final updatedNames = await db.getRefereeNameMap();
      expect(updatedNames['dev-peer'], 'Peer Updated Name');
    });

    test('upsertRemoteNotes seeds RefereeNames with latest timestamp per deviceId', () async {
      await db.upsertRemoteNotes([
        IncidentNotesCompanion(
          id: const Value('n1'),
          sku: const Value('RE-V5RC-26-4487'),
          teamNumber: const Value('1114A'),
          ruleCodesJson: const Value('[]'),
          severity: const Value('minor'),
          notes: const Value('First'),
          refereeName: const Value('Old Bob'),
          deviceId: const Value('dev-bob'),
          createdAt: const Value(1000),
          updatedAt: const Value(2500),
          editHistoryJson: Value(
            encodeNoteEditHistory([
              NoteEditEntry(
                editedBy: 'Newer Bob',
                editedByDeviceId: 'dev-bob',
                editedAt: 2500,
                changes: const NoteEditChanges(
                  notes: NoteValueChange(from: 'First', to: 'First edited'),
                ),
              ),
              NoteEditEntry(
                editedBy: 'Ref Charlie',
                editedByDeviceId: 'dev-charlie',
                editedAt: 2600,
                changes: const NoteEditChanges(
                  severity: NoteValueChange(from: 'minor', to: 'major'),
                ),
              ),
            ]),
          ),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      ]);

      final names = await db.getRefereeNameMap();
      expect(names['dev-bob'], 'Newer Bob');
      expect(names['dev-charlie'], 'Ref Charlie');
    });

    test('resolveRefereeName falls back cleanly when deviceId is unknown or empty', () {
      const map = {'dev-1': 'Current Name'};
      expect(
        resolveRefereeName(deviceId: 'dev-1', fallbackName: 'Old Name', refereeNames: map),
        'Current Name',
      );
      expect(
        resolveRefereeName(deviceId: 'dev-unknown', fallbackName: 'Fallback', refereeNames: map),
        'Fallback',
      );
      expect(
        resolveRefereeName(deviceId: '', fallbackName: 'Fallback', refereeNames: map),
        'Fallback',
      );
    });
  });

  group('UI & ShareController live referee name resolution', () {
    testWidgets('changing local referee name updates NoteAttributionColumn and NoteEditHistorySheet immediately', (tester) async {
      final createdAt = DateTime(2026, 11, 28, 9, 15, 0).millisecondsSinceEpoch;
      final editedAt = DateTime(2026, 11, 28, 9, 25, 0).millisecondsSinceEpoch;

      final note = IncidentNote(
        id: 'note-local-rename',
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1114A',
        matchId: 'Q1',
        ruleCodesJson: '["<SG1>"]',
        severity: 'major',
        notes: 'Updated note text',
        refereeName: 'Ref Alice',
        deviceId: 'dev-alice',
        createdAt: createdAt,
        updatedAt: editedAt,
        editHistoryJson: encodeNoteEditHistory([
          NoteEditEntry(
            editedBy: 'Ref Alice',
            editedByDeviceId: 'dev-alice',
            editedAt: editedAt,
            changes: const NoteEditChanges(
              notes: NoteValueChange(from: 'Initial text', to: 'Updated note text'),
            ),
          ),
        ]),
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: true,
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  NoteAttributionColumn(
                    note: note,
                    editHistory: parseNoteEditHistory(note.editHistoryJson),
                  ),
                  Expanded(child: NoteEditHistorySheet(note: note)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Created by Ref Alice at 09:15:00'), findsOneWidget);
      expect(find.text('Last edited by Ref Alice at 09:25:00'), findsOneWidget);
      expect(find.textContaining('Edited by Ref Alice'), findsOneWidget);
      expect(find.textContaining('Created by Ref Alice •'), findsOneWidget);

      // Local referee renames themselves
      container.read(syncSettingsProvider.notifier).setRefereeName('Head Ref Alicia');
      await tester.pumpAndSettle();

      expect(find.text('Created by Head Ref Alicia at 09:15:00'), findsOneWidget);
      expect(find.text('Last edited by Head Ref Alicia at 09:25:00'), findsOneWidget);
      expect(find.textContaining('Edited by Head Ref Alicia'), findsOneWidget);
      expect(find.textContaining('Created by Head Ref Alicia •'), findsOneWidget);

      // Allow the debounce timer to fire and verify persistence in RefereeNames table
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect((await db.getRefereeNameMap())['dev-alice'], 'Head Ref Alicia');
    });

    testWidgets('peer referee rename via share status updates attribution and persists offline', (tester) async {
      const sku = 'RE-V5RC-26-4487';
      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'SHARE9',
        shareRole: 'admin',
        adminRefereeName: 'Ref Alice',
        adminDeviceId: 'dev-alice',
      );

      var peerServerName = 'Ref Bob';
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE9',
                'sku': sku,
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Ref Alice',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': <String>[],
                  },
                  {
                    'deviceId': 'dev-bob',
                    'refereeName': peerServerName,
                    'role': 'member',
                    'joinedAt': 1100,
                    'previousNames': peerServerName == 'Ref Bob' ? <String>[] : ['Ref Bob'],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final createdAt = DateTime(2026, 11, 28, 10, 0, 0).millisecondsSinceEpoch;
      final editedAt = DateTime(2026, 11, 28, 10, 5, 0).millisecondsSinceEpoch;
      final peerNote = IncidentNote(
        id: 'note-peer-rename',
        sku: sku,
        teamNumber: '2056A',
        matchId: 'Q4',
        ruleCodesJson: '["<G12>"]',
        severity: 'minor',
        notes: 'Contact warning',
        refereeName: 'Ref Bob',
        deviceId: 'dev-bob',
        createdAt: createdAt,
        updatedAt: editedAt,
        editHistoryJson: encodeNoteEditHistory([
          NoteEditEntry(
            editedBy: 'Ref Bob',
            editedByDeviceId: 'dev-bob',
            editedAt: editedAt,
            changes: const NoteEditChanges(
              severity: NoteValueChange(from: 'general', to: 'minor'),
            ),
          ),
        ]),
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 2,
        isSynced: true,
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: NoteAttributionColumn(
                note: peerNote,
                editHistory: parseNoteEditHistory(peerNote.editHistoryJson),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Created by Ref Bob at 10:00:00'), findsOneWidget);
      expect(find.text('Last edited by Ref Bob at 10:05:00'), findsOneWidget);

      // Peer renames themselves on server; local client refreshes share status
      peerServerName = 'Field 2 Bob';
      await container.read(shareControllerProvider.notifier).refreshShareStatus(sku);
      await tester.pumpAndSettle();

      expect(find.text('Created by Field 2 Bob at 10:00:00'), findsOneWidget);
      expect(find.text('Last edited by Field 2 Bob at 10:05:00'), findsOneWidget);

      // Verify persisted in RefereeNames table even in a brand-new offline container
      final offlineClient = MockClient((_) async => throw Exception('Offline'));
      final offlineContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(offlineClient),
        ],
      );
      addTearDown(offlineContainer.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: offlineContainer,
          child: MaterialApp(
            home: Scaffold(
              body: NoteEditHistorySheet(note: peerNote),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Created by Field 2 Bob'), findsOneWidget);
      expect(find.textContaining('Edited by Field 2 Bob'), findsOneWidget);
    });

    test('offline local referee name change reconciles with server upon reconnect', () async {
      const sku = 'RE-V5RC-26-4487';
      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'OFF123',
        shareRole: 'admin',
        adminRefereeName: 'Ref Alice',
        adminDeviceId: 'dev-alice',
      );

      var isOnline = false;
      var serverAliceName = 'Ref Alice';
      var updateNameCalls = 0;

      final mockClient = MockClient((request) async {
        if (!isOnline) {
          throw Exception('Network unreachable');
        }
        if (request.url.path == '/api/share/update-name') {
          updateNameCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          serverAliceName = body['refereeName'] as String;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'OFF123',
                'sku': sku,
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': serverAliceName,
                'createdAt': 1000,
                'updatedAt': 3000,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': serverAliceName,
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': ['Ref Alice'],
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'OFF123',
                'sku': sku,
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': serverAliceName,
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': serverAliceName,
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': <String>[],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      // Load share state while offline
      await container.read(shareControllerProvider.notifier).loadEventShareState(sku);

      // Change name while offline -> saved to local RefereeNames table immediately
      container.read(syncSettingsProvider.notifier).setRefereeName('Offline Alice');
      await container.read(shareControllerProvider.notifier).updateRefereeName('Offline Alice');
      expect((await db.getRefereeNameMap())['dev-alice'], 'Offline Alice');
      expect(serverAliceName, 'Ref Alice');

      // Reconnect and refresh share status -> should reconcile name to server
      isOnline = true;
      await container.read(shareControllerProvider.notifier).refreshShareStatus(sku);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(updateNameCalls, 1);
      expect(serverAliceName, 'Offline Alice');
    });
  });

  group('Duplicate referee name disambiguation', () {
    test('disambiguateRefereeNames numbers duplicates deterministically and leaves unique names untouched', () {
      // Unique names remain unchanged
      expect(
        disambiguateRefereeNames(
          baseNamesByDeviceId: {
            'dev-1': 'Alice',
            'dev-2': 'Bob',
          },
        ),
        equals({'dev-1': 'Alice', 'dev-2': 'Bob'}),
      );

      // Duplicate names (case-insensitive) order admin first, then joinedAt/orderHint, then deviceId
      expect(
        disambiguateRefereeNames(
          baseNamesByDeviceId: {
            'dev-c': 'head referee',
            'dev-a': 'Head Referee',
            'dev-b': 'Head Referee',
            'dev-unique': 'Field 1 Head Ref',
          },
          orderHintByDeviceId: {
            'dev-a': 3000,
            'dev-b': 2000,
            'dev-c': 1000,
          },
          adminDeviceId: 'dev-a',
        ),
        equals({
          'dev-a': 'Head Referee - 1',
          'dev-c': 'head referee - 2',
          'dev-b': 'Head Referee - 3',
          'dev-unique': 'Field 1 Head Ref',
        }),
      );

      // Collision avoidance when another referee explicitly typed "Head Referee - 1"
      expect(
        disambiguateRefereeNames(
          baseNamesByDeviceId: {
            'dev-1': 'Head Referee',
            'dev-2': 'Head Referee',
            'dev-3': 'Head Referee - 1',
          },
          adminDeviceId: 'dev-1',
        ),
        equals({
          'dev-1': 'Head Referee - 2',
          'dev-2': 'Head Referee - 3',
          'dev-3': 'Head Referee - 1',
        }),
      );
    });

    testWidgets('duplicate referee names show - 1 / - 2 in notes, edit history, share sheet, and non-editable Settings suffix', (tester) async {
      const sku = 'RE-V5RC-26-4487';
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Head Referee',
        'device_id': 'dev-alice',
        'server_url': 'http://127.0.0.1:8080',
      });
      final localPrefs = await SharedPreferences.getInstance();

      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'DUP123',
        shareRole: 'admin',
        adminRefereeName: 'Head Referee',
        adminDeviceId: 'dev-alice',
      );

      var bobName = 'Head Referee';
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'DUP123',
                'sku': sku,
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Head Referee',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Head Referee',
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': <String>[],
                  },
                  {
                    'deviceId': 'dev-bob',
                    'refereeName': bobName,
                    'role': 'member',
                    'joinedAt': 2000,
                    'previousNames': <String>[],
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/update-name') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final updatedName = body['refereeName'] as String;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'DUP123',
                'sku': sku,
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': updatedName,
                'createdAt': 1000,
                'updatedAt': 3000,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': updatedName,
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': ['Head Referee'],
                  },
                  {
                    'deviceId': 'dev-bob',
                    'refereeName': bobName,
                    'role': 'member',
                    'joinedAt': 2000,
                    'previousNames': <String>[],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final createdAt = DateTime(2026, 11, 28, 11, 0, 0).millisecondsSinceEpoch;
      final editedAt = DateTime(2026, 11, 28, 11, 5, 0).millisecondsSinceEpoch;
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value('dup-note-1'),
          sku: const Value(sku),
          teamNumber: const Value('1114A'),
          matchId: const Value('Q1'),
          ruleCodesJson: const Value('["<SG1>"]'),
          severity: const Value('minor'),
          notes: const Value('Edited by second head ref'),
          refereeName: const Value('Head Referee'),
          deviceId: const Value('dev-alice'),
          createdAt: Value(createdAt),
          updatedAt: Value(editedAt),
          editHistoryJson: Value(
            encodeNoteEditHistory([
              NoteEditEntry(
                editedBy: 'Head Referee',
                editedByDeviceId: 'dev-bob',
                editedAt: editedAt,
                changes: const NoteEditChanges(
                  notes: NoteValueChange(from: 'Original', to: 'Edited by second head ref'),
                ),
              ),
            ]),
          ),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );
      final note = await (db.select(db.incidentNotes)
            ..where((t) => t.id.equals('dup-note-1')))
          .getSingle();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(localPrefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      // Load and refresh share session with two "Head Referee" participants
      await container.read(shareControllerProvider.notifier).loadEventShareState(sku);
      await container.read(shareControllerProvider.notifier).refreshShareStatus(sku);

      // 1. Verify NoteAttributionColumn & NoteEditHistorySheet show Head Referee - 1 and Head Referee - 2
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  NoteAttributionColumn(
                    note: note,
                    editHistory: parseNoteEditHistory(note.editHistoryJson),
                  ),
                  Expanded(child: NoteEditHistorySheet(note: note)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Created by Head Referee - 1 at 11:00:00'), findsOneWidget);
      expect(find.text('Last edited by Head Referee - 2 at 11:05:00'), findsOneWidget);
      expect(find.textContaining('Created by Head Referee - 1 •'), findsOneWidget);
      expect(find.textContaining('Edited by Head Referee - 2 •'), findsOneWidget);

      // 2. Verify SettingsScreen TextField keeps "Head Referee" editable and " - 1" non-editable as suffixText
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nameFieldFinder = find.widgetWithText(TextField, 'Head Referee');
      expect(nameFieldFinder, findsOneWidget);
      final nameField = tester.widget<TextField>(nameFieldFinder);
      expect(nameField.controller?.text, 'Head Referee');
      expect(nameField.decoration?.suffixText, ' - 1');

      // 3. Verify EventShareSheet shows Head Referee - 1 and Head Referee - 2
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: sku),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Head Referee - 1'), findsOneWidget);
      expect(find.text('Head Referee - 2'), findsOneWidget);

      // 4. When second referee changes name, suffix automatically disappears for the remaining Head Referee
      bobName = 'Field 2 Head Ref';
      await container.read(shareControllerProvider.notifier).refreshShareStatus(sku);
      await tester.pumpAndSettle();

      expect(find.text('Head Referee'), findsOneWidget);
      expect(find.text('Field 2 Head Ref'), findsOneWidget);
      expect(find.text('Head Referee - 1'), findsNothing);
      expect(container.read(localRefereeDisambiguationSuffixProvider), isNull);
    });

    test('duplicate name from a different event does not add a suffix in the current event', () async {
      // Another referee in an older/other event also had the name "Ref Alice"
      await db.upsertRefereeName(
        deviceId: 'dev-other-event',
        refereeName: 'Ref Alice',
        updatedAt: 500,
        isAuthoritative: true,
      );

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value('solo-note'),
          sku: const Value('RE-V5RC-26-4487'),
          teamNumber: const Value('1114A'),
          ruleCodesJson: const Value('[]'),
          severity: const Value('general'),
          notes: const Value('Solo event note'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('dev-alice'),
          createdAt: const Value(1000),
          updatedAt: const Value(1000),
          isDeleted: const Value(false),
          version: const Value(0),
          isSynced: const Value(false),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      // Wait for streams to emit
      await db.watchNotesForSku('RE-V5RC-26-4487').first;
      await db.watchRefereeEntries().first;
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final map = container.read(refereeNameMapProvider);
      expect(map['dev-alice'], 'Ref Alice');
      expect(container.read(localRefereeDisambiguationSuffixProvider), isNull);
    });
  });
}
