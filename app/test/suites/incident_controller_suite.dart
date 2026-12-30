import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roboref/core/network/sync_client.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-24-1234',
      'referee_name': 'Ref Alice',
      'device_id': 'device-test-123',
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

  ProviderContainer createContainer({
    AppDatabase? customDb,
    SharedPreferences? customPrefs,
    http.Client? syncHttpClient,
  }) {
    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(customPrefs ?? prefs),
        databaseProvider.overrideWithValue(customDb ?? db),
        if (syncHttpClient != null)
          syncClientHttpClientProvider.overrideWithValue(syncHttpClient),
      ],
    );
  }

  group('IncidentController - deleteNote', () {
    test('soft deletes existing incident note, updating isDeleted, isSynced, and updatedAt', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-to-delete-1';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch - 10000;

      // Seed a note in the database
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1234A'),
          matchId: const Value('Q1'),
          ruleCodesJson: Value(jsonEncode(['G12'])),
          severity: const Value('warning'),
          notes: const Value('Initial warning'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true), // Was synced before deletion
        ),
      );

      // Verify initial state
      final initialNotes = await (db.select(db.incidentNotes)..where((tbl) => tbl.id.equals(noteId))).get();
      expect(initialNotes.length, 1);
      expect(initialNotes.first.isDeleted, false);
      expect(initialNotes.first.isSynced, true);

      // Call deleteNote via IncidentController
      final controller = container.read(incidentControllerProvider.notifier);
      await controller.deleteNote(noteId);

      // Verify post-deletion state in database
      final updatedNotes = await (db.select(db.incidentNotes)..where((tbl) => tbl.id.equals(noteId))).get();
      expect(updatedNotes.length, 1);
      final deletedNote = updatedNotes.first;

      expect(deletedNote.isDeleted, isTrue, reason: 'isDeleted should be set to true (soft delete tombstone)');
      expect(deletedNote.isSynced, isFalse, reason: 'isSynced should be reset to false so it syncs deletion to server');
      expect(deletedNote.updatedAt, greaterThanOrEqualTo(initialTime), reason: 'updatedAt should be refreshed');
    });

    test('calling deleteNote on non-existent ID completes safely without errors', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final controller = container.read(incidentControllerProvider.notifier);

      // Ensure no error is thrown when deleting a non-existent note
      await expectLater(
        controller.deleteNote('non-existent-id-999'),
        completes,
      );

      final allNotes = await db.select(db.incidentNotes).get();
      expect(allNotes, isEmpty);
    });

    test('deleted note is included in getUnsyncedNotes as a tombstone for sync', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-tombstone-1';
      const sku = 'RE-V5RC-24-1234';

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('2056A'),
          ruleCodesJson: Value(jsonEncode(['S1'])),
          severity: const Value('general'),
          notes: const Value('Safety violation'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(DateTime.now().millisecondsSinceEpoch),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          isDeleted: const Value(false),
          version: const Value(0),
          isSynced: const Value(true),
        ),
      );

      // Soft delete note
      final controller = container.read(incidentControllerProvider.notifier);
      await controller.deleteNote(noteId);

      // getUnsyncedNotes should return the soft-deleted note so pushChanges can send the tombstone
      final unsynced = await db.getUnsyncedNotes();
      expect(unsynced.length, 1);
      expect(unsynced.first.id, noteId);
      expect(unsynced.first.isDeleted, isTrue);
      expect(unsynced.first.isSynced, isFalse);
    });

    test('addNote creates an active note and triggerSync is executed', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final controller = container.read(incidentControllerProvider.notifier);

      await controller.addNote(
        teamNumber: '1114A',
        matchId: 'Q5',
        ruleCodes: ['G12', 'SG3'],
        severity: 'warning',
        notes: 'Contact during autonomous',
      );

      final notes = await db.select(db.incidentNotes).get();
      expect(notes.length, 1);
      final note = notes.first;
      expect(note.teamNumber, '1114A');
      expect(note.matchId, 'Q5');
      expect(jsonDecode(note.ruleCodesJson), ['G12', 'SG3']);
      expect(note.severity, 'warning');
      expect(note.notes, 'Contact during autonomous');
      expect(note.isDeleted, false);
      expect(note.isSynced, false);

      // After soft deleting this newly added note
      await controller.deleteNote(note.id);

      final updatedNotes = await db.select(db.incidentNotes).get();
      expect(updatedNotes.length, 1);
      expect(updatedNotes.first.isDeleted, true);
    });

    test('triggerSync resets sync state gracefully when event is not shared online', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'unshared-event-note';
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value('RE-V5RC-24-1234'),
          teamNumber: const Value('1114A'),
          ruleCodesJson: Value(jsonEncode([])),
          severity: const Value('general'),
          notes: const Value('Note for unshared event'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(DateTime.now().millisecondsSinceEpoch),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          isDeleted: const Value(false),
          isSynced: const Value(false),
        ),
      );

      final controller = container.read(incidentControllerProvider.notifier);
      await controller.deleteNote(noteId);

      final syncSettings = container.read(syncSettingsProvider);
      expect(syncSettings.isSyncing, isFalse);

      final unsynced = await db.getUnsyncedNotes();
      expect(unsynced.length, 1);
      expect(unsynced.first.isDeleted, isTrue);
    });
  });

  group('IncidentController - updateNote & Multi-User Sync', () {
    test('updateNote overwrites existing note fields, increments updatedAt, and marks note unsynced', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-to-edit-1';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch;

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1234A'),
          matchId: const Value('Q1'),
          ruleCodesJson: Value(jsonEncode(['<SG1>'])),
          severity: const Value('minor'),
          notes: const Value('Original note text'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );

      final controller = container.read(incidentControllerProvider.notifier);
      await controller.updateNote(
        id: noteId,
        teamNumber: ' 2056b ',
        matchId: ' q12 ',
        ruleCodes: ['<SG1>', '<GG2>'],
        severity: 'major',
        notes: ' Updated note text after review ',
      );

      final allNotes = await db.select(db.incidentNotes).get();
      expect(allNotes.length, 1, reason: 'Editing a note must overwrite in place, not create a new note');

      final edited = allNotes.first;
      expect(edited.id, noteId);
      expect(edited.sku, sku);
      expect(edited.teamNumber, '2056B');
      expect(edited.matchId, 'Q12');
      expect(jsonDecode(edited.ruleCodesJson), ['<SG1>', '<GG2>']);
      expect(edited.severity, 'major');
      expect(edited.notes, 'Updated note text after review');
      expect(edited.createdAt, initialTime);
      expect(edited.updatedAt, greaterThan(initialTime), reason: 'updatedAt must be strictly greater than previous updatedAt');
      expect(edited.isDeleted, isFalse);
      expect(edited.isSynced, isFalse, reason: 'isSynced must be reset to false so changes push to server');
      expect(edited.refereeName, 'Ref Alice', reason: 'Original creator name must be preserved on edit');
      expect(edited.deviceId, 'device-test-123', reason: 'Original creator deviceId must be preserved on edit');

      final history = parseNoteEditHistory(edited.editHistoryJson);
      expect(history.length, 1);
      expect(history.first.editedBy, 'Ref Alice');
      expect(history.first.editedByDeviceId, 'device-test-123');
      expect(history.first.editedAt, edited.updatedAt);
      expect(history.first.changes.teamNumber, const NoteValueChange(from: '1234A', to: '2056B'));
      expect(history.first.changes.matchId, const NoteValueChange<String?>(from: 'Q1', to: 'Q12'));
      expect(history.first.changes.severity, const NoteValueChange(from: 'minor', to: 'major'));
      expect(history.first.changes.ruleCodes, const NoteValueChange(from: ['<SG1>'], to: ['<SG1>', '<GG2>']));
      expect(history.first.changes.notes, const NoteValueChange(from: 'Original note text', to: 'Updated note text after review'));
    });

    test('updateNote by another referee preserves creator and appends edit log entries chronologically', () async {
      const noteId = 'note-multi-editor';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch - 60000;

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1234A'),
          matchId: const Value('Q1'),
          ruleCodesJson: Value(jsonEncode(['<SG1>'])),
          severity: const Value('minor'),
          notes: const Value('Created by Alice'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-alice'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );

      // Edit 1 by Bob
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Ref Bob',
        'device_id': 'device-bob',
        'server_url': 'http://127.0.0.1:8080',
      });
      final prefsBob = await SharedPreferences.getInstance();
      final containerBob = createContainer(customPrefs: prefsBob);
      addTearDown(containerBob.dispose);

      await containerBob.read(incidentControllerProvider.notifier).updateNote(
        id: noteId,
        teamNumber: '1234A',
        matchId: 'Q1',
        ruleCodes: ['<SG1>'],
        severity: 'major',
        notes: 'Upgraded by Bob',
      );

      // Edit 2 by Charlie
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Ref Charlie',
        'device_id': 'device-charlie',
        'server_url': 'http://127.0.0.1:8080',
      });
      final prefsCharlie = await SharedPreferences.getInstance();
      final containerCharlie = createContainer(customPrefs: prefsCharlie);
      addTearDown(containerCharlie.dispose);

      await containerCharlie.read(incidentControllerProvider.notifier).updateNote(
        id: noteId,
        teamNumber: '1234A',
        matchId: 'Q2',
        ruleCodes: ['<SG1>', '<G1>'],
        severity: 'major',
        notes: 'Upgraded by Bob',
      );

      final updated = await (db.select(db.incidentNotes)..where((t) => t.id.equals(noteId))).getSingle();
      expect(updated.refereeName, 'Ref Alice');
      expect(updated.deviceId, 'device-alice');
      expect(updated.createdAt, initialTime);

      final history = parseNoteEditHistory(updated.editHistoryJson);
      expect(history.length, 2);
      expect(history[0].editedBy, 'Ref Bob');
      expect(history[0].editedByDeviceId, 'device-bob');
      expect(history[0].changes.severity, const NoteValueChange(from: 'minor', to: 'major'));
      expect(history[0].changes.notes, const NoteValueChange(from: 'Created by Alice', to: 'Upgraded by Bob'));
      expect(history[0].changes.teamNumber, isNull);
      expect(history[0].changes.matchId, isNull);

      expect(history[1].editedBy, 'Ref Charlie');
      expect(history[1].editedByDeviceId, 'device-charlie');
      expect(history[1].changes.matchId, const NoteValueChange<String?>(from: 'Q1', to: 'Q2'));
      expect(history[1].changes.ruleCodes, const NoteValueChange(from: ['<SG1>'], to: ['<SG1>', '<G1>']));
      expect(history[1].changes.severity, isNull);
      expect(history[1].changes.notes, isNull);
      expect(history[1].editedAt, greaterThan(history[0].editedAt));
    });

    test('updateNote with no actual changes does not add a spurious edit entry', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-no-op-edit';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch - 10000;

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1234A'),
          matchId: const Value('Q1'),
          ruleCodesJson: Value(jsonEncode(['<SG1>'])),
          severity: const Value('minor'),
          notes: const Value('Unchanged note'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-alice'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );

      await container.read(incidentControllerProvider.notifier).updateNote(
        id: noteId,
        teamNumber: ' 1234a ',
        matchId: ' q1 ',
        ruleCodes: ['<SG1>'],
        severity: 'minor',
        notes: '  Unchanged note  ',
      );

      final unchanged = await (db.select(db.incidentNotes)..where((t) => t.id.equals(noteId))).getSingle();
      expect(unchanged.updatedAt, initialTime);
      expect(unchanged.isSynced, isTrue);
      expect(parseNoteEditHistory(unchanged.editHistoryJson), isEmpty);
    });

    test('updateNote can clear optional matchId to null when match is emptied', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-clear-match';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch - 5000;

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1114A'),
          matchId: const Value('Q4'),
          ruleCodesJson: Value(jsonEncode([])),
          severity: const Value('general'),
          notes: const Value('Had a match initially'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );

      final controller = container.read(incidentControllerProvider.notifier);
      await controller.updateNote(
        id: noteId,
        teamNumber: '1114A',
        matchId: null,
        ruleCodes: [],
        severity: 'inspection',
        notes: 'Converted to general inspection note',
      );

      final edited = await (db.select(db.incidentNotes)..where((t) => t.id.equals(noteId))).getSingle();
      expect(edited.matchId, isNull);
      expect(edited.severity, 'inspection');
      expect(edited.notes, 'Converted to general inspection note');
    });

    test('calling updateNote on non-existent ID completes safely without errors', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final controller = container.read(incidentControllerProvider.notifier);
      await expectLater(
        controller.updateNote(
          id: 'does-not-exist',
          teamNumber: '1234A',
          ruleCodes: [],
          severity: 'general',
          notes: 'Should not insert',
        ),
        completes,
      );

      final allNotes = await db.select(db.incidentNotes).get();
      expect(allNotes, isEmpty);
    });

    test('edited note syncs and overwrites the note for all connected users', () async {
      const sku = 'RE-V5RC-24-1234';

      // In-memory mock server state matching CloudflareD1Adapter / LocalSqliteAdapter behavior
      final Map<String, Map<String, dynamic>> serverNotesById = {};
      int serverVersionCounter = 0;

      final mockSyncClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (body['changes'] as List).cast<Map<String, dynamic>>();
          for (final change in changes) {
            final id = change['id'] as String;
            final incomingUpdatedAt = change['updatedAt'] as int;
            final existing = serverNotesById[id];
            serverVersionCounter += 1;
            if (existing == null || incomingUpdatedAt > (existing['updatedAt'] as int)) {
              serverNotesById[id] = {
                ...change,
                'version': serverVersionCounter,
              };
            }
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'sku': body['sku'],
              'latestVersion': serverVersionCounter,
              'appliedCount': changes.length,
            }),
            200,
          );
        } else if (request.url.path == '/api/sync/pull' && request.method == 'GET') {
          final reqSku = request.url.queryParameters['sku'] ?? '';
          final since = int.tryParse(request.url.queryParameters['since'] ?? '0') ?? 0;
          final matching = serverNotesById.values
              .where((n) => n['sku'] == reqSku && (n['version'] as int) > since)
              .toList()
            ..sort((a, b) => (a['version'] as int).compareTo(b['version'] as int));
          final latestVer = matching.fold<int>(
            since,
            (maxV, n) => (n['version'] as int) > maxV ? (n['version'] as int) : maxV,
          );
          return http.Response(
            jsonEncode({
              'sku': reqSku,
              'latestVersion': latestVer,
              'changes': matching,
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      // Setup Device B (Connected Referee Bob)
      final dbB = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(dbB.close);

      // Mark event as shared on both Device A (db) and Device B (dbB)
      await db.updateEventShareState(sku, isShared: true, shareId: 'ABC123', shareRole: 'admin');
      await dbB.updateEventShareState(sku, isShared: true, shareId: 'ABC123', shareRole: 'member');

      final containerA = createContainer(customDb: db, syncHttpClient: mockSyncClient);
      final containerB = createContainer(customDb: dbB, syncHttpClient: mockSyncClient);
      addTearDown(containerA.dispose);
      addTearDown(containerB.dispose);

      final controllerA = containerA.read(incidentControllerProvider.notifier);
      final controllerB = containerB.read(incidentControllerProvider.notifier);

      // 1. User A adds a note and syncs
      await controllerA.addNote(
        teamNumber: '1114A',
        matchId: 'Q1',
        ruleCodes: ['<SG1>'],
        severity: 'minor',
        notes: 'Initial note from User A',
      );
      await controllerA.triggerSync();

      // 2. User B syncs and receives the note
      await controllerB.triggerSync();
      final notesOnBInitial = await dbB.watchNotesForSku(sku).first;
      expect(notesOnBInitial.length, 1);
      final noteId = notesOnBInitial.first.id;
      expect(notesOnBInitial.first.teamNumber, '1114A');
      expect(notesOnBInitial.first.matchId, 'Q1');
      expect(notesOnBInitial.first.severity, 'minor');
      expect(notesOnBInitial.first.notes, 'Initial note from User A');

      // 3. User B (different referee) edits the note and syncs
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Ref Bob',
        'device_id': 'device-bob-456',
        'server_url': 'http://127.0.0.1:8080',
      });
      final prefsB = await SharedPreferences.getInstance();
      final containerBWithBob = createContainer(
        customDb: dbB,
        customPrefs: prefsB,
        syncHttpClient: mockSyncClient,
      );
      addTearDown(containerBWithBob.dispose);
      final controllerBob = containerBWithBob.read(incidentControllerProvider.notifier);

      await controllerBob.updateNote(
        id: noteId,
        teamNumber: '2056A',
        matchId: 'Q2',
        ruleCodes: ['<SG1>', '<GG2>'],
        severity: 'major',
        notes: 'Edited note synced to all users',
      );
      await controllerBob.triggerSync();

      // 4. User A syncs and verifies creator is preserved and edit history synced
      await controllerA.triggerSync();
      final notesOnAAfterEdit = await db.watchNotesForSku(sku).first;
      expect(notesOnAAfterEdit.length, 1, reason: 'Connected user should have the single overwritten note');
      expect(notesOnAAfterEdit.first.id, noteId);
      expect(notesOnAAfterEdit.first.refereeName, 'Ref Alice', reason: 'Creator must remain Ref Alice after Bob edits');
      expect(notesOnAAfterEdit.first.deviceId, 'device-test-123');
      expect(notesOnAAfterEdit.first.teamNumber, '2056A');
      expect(notesOnAAfterEdit.first.matchId, 'Q2');
      expect(jsonDecode(notesOnAAfterEdit.first.ruleCodesJson), ['<SG1>', '<GG2>']);
      expect(notesOnAAfterEdit.first.severity, 'major');
      expect(notesOnAAfterEdit.first.notes, 'Edited note synced to all users');

      final syncedHistory = parseNoteEditHistory(notesOnAAfterEdit.first.editHistoryJson);
      expect(syncedHistory.length, 1);
      expect(syncedHistory.first.editedBy, 'Ref Bob');
      expect(syncedHistory.first.editedByDeviceId, 'device-bob-456');
      expect(syncedHistory.first.changes.notes, const NoteValueChange(from: 'Initial note from User A', to: 'Edited note synced to all users'));
    });

    test('pulling from a legacy server without editHistory preserves existing local edit history', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'LEG123', shareRole: 'admin');

      final legacyServerNotes = <String, Map<String, dynamic>>{};
      int version = 0;

      final legacyClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          for (final c in (body['changes'] as List).cast<Map<String, dynamic>>()) {
            version += 1;
            // Simulate older server that drops editHistory
            final stripped = Map<String, dynamic>.from(c)..remove('editHistory');
            legacyServerNotes[c['id'] as String] = {...stripped, 'version': version};
          }
          return http.Response(jsonEncode({'success': true, 'latestVersion': version, 'appliedCount': 1}), 200);
        } else if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({'sku': sku, 'latestVersion': version, 'changes': legacyServerNotes.values.toList()}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final container = createContainer(syncHttpClient: legacyClient);
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      await controller.addNote(
        teamNumber: '1114A',
        matchId: 'Q1',
        ruleCodes: ['<SG1>'],
        severity: 'minor',
        notes: 'Initial note',
      );
      final noteId = (await db.select(db.incidentNotes).get()).single.id;

      await controller.updateNote(
        id: noteId,
        teamNumber: '1114A',
        matchId: 'Q1',
        ruleCodes: ['<SG1>'],
        severity: 'major',
        notes: 'Edited locally',
      );

      await controller.triggerSync();

      final localNote = (await db.select(db.incidentNotes).get()).single;
      final history = parseNoteEditHistory(localNote.editHistoryJson);
      expect(history.length, 1, reason: 'Local edit history must not be wiped when server omits editHistory');
      expect(history.first.editedBy, 'Ref Alice');
      expect(history.first.changes.severity, const NoteValueChange(from: 'minor', to: 'major'));
    });

    test('triggerSync sends shareId and deviceId on pull/push and only pushes notes for the active SKU', () async {
      const activeSku = 'RE-V5RC-24-1234';
      const otherSku = 'RE-V5RC-24-LOCAL';

      await db.updateEventShareState(
        activeSku,
        isShared: true,
        shareId: '  shr42a ',
        shareRole: 'admin',
      );

      // Seed an unsynced note on another (unshared) event SKU
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'other-sku-note',
          sku: otherSku,
          teamNumber: '9999Z',
          ruleCodesJson: jsonEncode(['<G1>']),
          severity: 'minor',
          notes: 'Private local-only event note',
          refereeName: 'Ref Alice',
          deviceId: 'device-test-123',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );

      final pushPayloads = <Map<String, dynamic>>[];
      final pullQueries = <Map<String, String>>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          pushPayloads.add(body);
          return http.Response(
            jsonEncode({'success': true, 'sku': body['sku'], 'latestVersion': 1, 'appliedCount': (body['changes'] as List).length}),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull' && request.method == 'GET') {
          pullQueries.add(Map<String, String>.from(request.url.queryParameters));
          return http.Response(
            jsonEncode({'sku': activeSku, 'latestVersion': 1, 'changes': []}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      await controller.addNote(
        teamNumber: '1114A',
        matchId: 'Q5',
        ruleCodes: ['<SG2>'],
        severity: 'minor',
        notes: 'Active shared event note',
      );
      await controller.triggerSync();

      // Verify POST /api/sync/push payload includes normalized shareId, deviceId, and only activeSku's note
      expect(pushPayloads.length, greaterThanOrEqualTo(1));
      final firstPush = pushPayloads.first;
      expect(firstPush['sku'], activeSku);
      expect(firstPush['shareId'], 'SHR42A');
      expect(firstPush['deviceId'], 'device-test-123');
      final pushedChanges = (firstPush['changes'] as List).cast<Map<String, dynamic>>();
      expect(pushedChanges.length, 1);
      expect(pushedChanges.first['sku'], activeSku);
      expect(pushedChanges.first['notes'], 'Active shared event note');

      // Other SKU's private note remains unsynced locally
      final remainingUnsynced = await db.getUnsyncedNotes();
      expect(remainingUnsynced.length, 1);
      expect(remainingUnsynced.first.id, 'other-sku-note');

      // Verify GET /api/sync/pull query includes sku, since, normalized shareId, and deviceId
      expect(pullQueries.length, greaterThanOrEqualTo(1));
      final lastPull = pullQueries.last;
      expect(lastPull['sku'], activeSku);
      expect(lastPull['since'], '0');
      expect(lastPull['shareId'], 'SHR42A');
      expect(lastPull['deviceId'], 'device-test-123');
    });

    test('triggerSync skips network sync if shared event has no shareId', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: null, shareRole: 'admin');

      var requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      await controller.addNote(
        teamNumber: '1114A',
        ruleCodes: ['<G1>'],
        severity: 'minor',
        notes: 'Should not sync without shareId',
      );
      await controller.triggerSync();

      expect(requestCount, 0);
    });

    test('addNote defaults forJudges to false and persists true when set', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final controller = container.read(incidentControllerProvider.notifier);

      await controller.addNote(
        teamNumber: '1114A',
        ruleCodes: ['<G1>'],
        severity: 'general',
        notes: 'Regular note',
      );
      await controller.addNote(
        teamNumber: '2056A',
        ruleCodes: [],
        severity: 'general',
        notes: 'Helped opponent repair robot before match',
        forJudges: true,
      );

      final notes = await db.select(db.incidentNotes).get();
      expect(notes.length, 2);
      expect(notes.firstWhere((n) => n.teamNumber == '1114A').forJudges, isFalse);
      expect(notes.firstWhere((n) => n.teamNumber == '2056A').forJudges, isTrue);
    });

    test('updateNote toggling only forJudges records edit history, updates updatedAt, and marks unsynced', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      const noteId = 'note-toggle-judges';
      const sku = 'RE-V5RC-24-1234';
      final initialTime = DateTime.now().millisecondsSinceEpoch - 5000;

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value(noteId),
          sku: const Value(sku),
          teamNumber: const Value('1234A'),
          matchId: const Value('Q1'),
          ruleCodesJson: Value(jsonEncode(['<G1>'])),
          severity: const Value('general'),
          notes: const Value('Great teamwork in pits'),
          refereeName: const Value('Ref Alice'),
          deviceId: const Value('device-test-123'),
          createdAt: Value(initialTime),
          updatedAt: Value(initialTime),
          forJudges: const Value(false),
          isDeleted: const Value(false),
          version: const Value(1),
          isSynced: const Value(true),
        ),
      );

      final controller = container.read(incidentControllerProvider.notifier);
      await controller.updateNote(
        id: noteId,
        teamNumber: '1234A',
        matchId: 'Q1',
        ruleCodes: ['<G1>'],
        severity: 'general',
        notes: 'Great teamwork in pits',
        forJudges: true,
      );

      final updated = await (db.select(db.incidentNotes)..where((t) => t.id.equals(noteId))).getSingle();
      expect(updated.forJudges, isTrue);
      expect(updated.updatedAt, greaterThan(initialTime));
      expect(updated.isSynced, isFalse);

      final history = parseNoteEditHistory(updated.editHistoryJson);
      expect(history.length, 1);
      expect(history.first.changes.forJudges, const NoteValueChange<bool>(from: false, to: true));
      expect(history.first.changes.notes, isNull);
    });

    test('forJudges syncs across connected devices and legacy server omitting forJudges preserves local flag', () async {
      const sku = 'RE-V5RC-24-1234';
      final Map<String, Map<String, dynamic>> serverNotesById = {};
      int serverVersionCounter = 0;

      final mockSyncClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (body['changes'] as List).cast<Map<String, dynamic>>();
          for (final change in changes) {
            serverVersionCounter += 1;
            serverNotesById[change['id'] as String] = {
              ...change,
              'version': serverVersionCounter,
            };
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'sku': body['sku'],
              'latestVersion': serverVersionCounter,
              'appliedCount': changes.length,
            }),
            200,
          );
        } else if (request.url.path == '/api/sync/pull' && request.method == 'GET') {
          final reqSku = request.url.queryParameters['sku'] ?? '';
          final since = int.tryParse(request.url.queryParameters['since'] ?? '0') ?? 0;
          final matching = serverNotesById.values
              .where((n) => n['sku'] == reqSku && (n['version'] as int) > since)
              .toList()
            ..sort((a, b) => (a['version'] as int).compareTo(b['version'] as int));
          final latestVer = matching.fold<int>(
            since,
            (maxV, n) => (n['version'] as int) > maxV ? (n['version'] as int) : maxV,
          );
          return http.Response(
            jsonEncode({
              'sku': reqSku,
              'latestVersion': latestVer,
              'changes': matching,
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final dbB = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      addTearDown(dbB.close);

      await db.updateEventShareState(sku, isShared: true, shareId: 'JDG123', shareRole: 'admin');
      await dbB.updateEventShareState(sku, isShared: true, shareId: 'JDG123', shareRole: 'member');

      final containerA = createContainer(customDb: db, syncHttpClient: mockSyncClient);
      final containerB = createContainer(customDb: dbB, syncHttpClient: mockSyncClient);
      addTearDown(containerA.dispose);
      addTearDown(containerB.dispose);

      final controllerA = containerA.read(incidentControllerProvider.notifier);
      final controllerB = containerB.read(incidentControllerProvider.notifier);

      await controllerA.addNote(
        teamNumber: '1114A',
        matchId: 'Q3',
        ruleCodes: ['<G1>'],
        severity: 'general',
        notes: 'Sportsmanship note for judges',
        forJudges: true,
      );
      await controllerA.triggerSync();

      await controllerB.triggerSync();
      final notesOnB = await dbB.watchNotesForSku(sku).first;
      expect(notesOnB.length, 1);
      expect(notesOnB.first.forJudges, isTrue);

      // Now simulate legacy server omitting `forJudges` on pull while local note has forJudges == true
      final noteId = notesOnB.first.id;
      serverVersionCounter += 1;
      final stripped = Map<String, dynamic>.from(serverNotesById[noteId]!)
        ..remove('forJudges')
        ..['version'] = serverVersionCounter
        ..['updatedAt'] = notesOnB.first.updatedAt + 1000
        ..['notes'] = 'Updated text from legacy server';
      serverNotesById[noteId] = stripped;

      await controllerB.triggerSync();
      final notesOnBAfterLegacyPull = await dbB.watchNotesForSku(sku).first;
      expect(notesOnBAfterLegacyPull.single.notes, 'Updated text from legacy server');
      expect(
        notesOnBAfterLegacyPull.single.forJudges,
        isTrue,
        reason: 'Legacy server omitting forJudges must preserve local forJudges flag',
      );
    });
  });

  group('activeTournamentNotesProvider stream resilience', () {
    test('does not reload or enter loading when syncSettingsProvider.isSyncing changes', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final states = <AsyncValue<List<IncidentNote>>>[];
      final sub = container.listen(
        activeTournamentNotesProvider,
        (prev, next) => states.add(next),
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await container.read(activeTournamentNotesProvider.future);
      expect(container.read(activeTournamentNotesProvider).hasValue, isTrue);

      states.clear();
      container.read(syncSettingsProvider.notifier).setSyncing(true);
      await Future<void>.delayed(Duration.zero);
      container.read(syncSettingsProvider.notifier).setSyncing(false);
      await Future<void>.delayed(Duration.zero);

      expect(states.any((s) => s.isLoading), isFalse);
      expect(container.read(activeTournamentNotesProvider).hasValue, isTrue);
    });

    test('surfaces stream errors as AsyncError instead of hanging in AsyncLoading', () async {
      final failingDb = _ThrowingNotesAppDatabase(
        DatabaseConnection(NativeDatabase.memory()),
        error: StateError('no such column: reports_json'),
      );
      addTearDown(failingDb.close);

      final container = createContainer(customDb: failingDb);
      addTearDown(container.dispose);

      final sub = container.listen(
        activeTournamentNotesProvider,
        (_, __) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await expectLater(
        container.read(activeTournamentNotesProvider.future),
        throwsA(isA<StateError>()),
      );

      final state = container.read(activeTournamentNotesProvider);
      expect(state.isLoading, isFalse);
      expect(state.hasError, isTrue);
      expect(state.error.toString(), contains('reports_json'));
    });
  });

  group('Full resync, reconciliation, and error surfacing', () {
    test('fullResync pulls with since=0 and backfills reports, forJudges, and photos for high-version local notes', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'BF001', shareRole: 'member');

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'note-backfill',
          sku: sku,
          teamNumber: '1114A',
          ruleCodesJson: jsonEncode(['<G1>']),
          severity: 'minor',
          notes: 'Existing note missing new fields',
          refereeName: 'Ref Alice',
          deviceId: 'device-alice',
          createdAt: 1000,
          updatedAt: 2000,
          forJudges: const Value(false),
          photoIdsJson: Value(jsonEncode([])),
          reportsJson: Value(jsonEncode([])),
          version: const Value(15),
          isSynced: const Value(true),
        ),
      );

      final pullSinceValues = <String?>[];
      final downloadedPhotoIds = <String>[];
      final fakeBytes = Uint8List.fromList([1, 2, 3, 4]);

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/pull') {
          pullSinceValues.add(request.url.queryParameters['since']);
          return http.Response(
            jsonEncode({
              'sku': sku,
              'latestVersion': 15,
              'changes': [
                {
                  'id': 'note-backfill',
                  'sku': sku,
                  'teamNumber': '1114A',
                  'ruleCodes': ['<G1>'],
                  'severity': 'minor',
                  'notes': 'Existing note missing new fields',
                  'refereeName': 'Ref Alice',
                  'deviceId': 'device-alice',
                  'createdAt': 1000,
                  'updatedAt': 2000,
                  'forJudges': true,
                  'photoIds': ['photo-bf-1'],
                  'reports': [
                    {
                      'reportedBy': 'Ref Bob',
                      'reportedByDeviceId': 'device-bob',
                      'reportedAt': 2001,
                    }
                  ],
                  'isDeleted': false,
                  'version': 15,
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/photos/photo-bf-1' && request.method == 'GET') {
          downloadedPhotoIds.add('photo-bf-1');
          return http.Response.bytes(
            fakeBytes,
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      await controller.triggerSync(fullResync: true);

      expect(pullSinceValues.first, '0');
      final note = (await db.getNotesByIds(['note-backfill'])).single;
      expect(note.forJudges, isTrue);
      expect(jsonDecode(note.photoIdsJson), ['photo-bf-1']);
      expect((jsonDecode(note.reportsJson) as List).length, 1);
      expect(downloadedPhotoIds, ['photo-bf-1']);
      final photos = await db.getPhotosForNote('note-backfill');
      expect(photos.length, 1);
      expect(photos.first.bytes, fakeBytes);
    });

    test('fullResync re-pushes local synced note and cached photo missing from server without deleting local notes', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'REUP1', shareRole: 'admin');

      final photoBytes = Uint8List.fromList([9, 8, 7, 6]);
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'stranded-note',
          sku: sku,
          teamNumber: '2056A',
          ruleCodesJson: jsonEncode(['<SG1>']),
          severity: 'general',
          notes: 'Only exists locally',
          refereeName: 'Ref Alice',
          deviceId: 'device-test-123',
          createdAt: 1000,
          updatedAt: 2000,
          photoIdsJson: Value(jsonEncode(['cached-photo-1'])),
          version: const Value(10),
          isSynced: const Value(true),
        ),
      );
      await db.insertLocalPhotos([
        NotePhotosCompanion.insert(
          id: 'cached-photo-1',
          noteId: 'stranded-note',
          sku: sku,
          bytes: Value(photoBytes),
          sizeBytes: Value(photoBytes.length),
          createdAt: 1000,
          isSynced: const Value(true),
          isDeleted: const Value(false),
        ),
      ]);

      final serverNotesById = <String, Map<String, dynamic>>{};
      final uploadedPhotoIds = <String>[];
      final pushedNoteIds = <String>[];
      var serverVersion = 0;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/photos/upload' && request.method == 'POST') {
          uploadedPhotoIds.add(request.url.queryParameters['id'] ?? '');
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.url.path == '/api/sync/push' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (body['changes'] as List).cast<Map<String, dynamic>>();
          for (final c in changes) {
            serverVersion++;
            final id = c['id'] as String;
            pushedNoteIds.add(id);
            serverNotesById[id] = {...c, 'version': serverVersion};
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'latestVersion': serverVersion,
              'appliedCount': changes.length,
              'appliedIds': changes.map((c) => c['id']).toList(),
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull' && request.method == 'GET') {
          final since = int.tryParse(request.url.queryParameters['since'] ?? '0') ?? 0;
          final matching = serverNotesById.values
              .where((n) => (n['version'] as int) > since)
              .toList();
          return http.Response(
            jsonEncode({
              'sku': sku,
              'latestVersion': serverVersion,
              'changes': matching,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);

      await container.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);

      expect(uploadedPhotoIds, ['cached-photo-1']);
      expect(pushedNoteIds, ['stranded-note']);
      final note = (await db.getNotesByIds(['stranded-note'])).single;
      expect(note.notes, 'Only exists locally');
      expect(note.isSynced, isTrue);
      expect(serverNotesById.containsKey('stranded-note'), isTrue);
    });

    test('stale remote soft-delete does not delete newer local note or wipe its cached photos', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'SAFE1', shareRole: 'admin');

      final photoBytes = Uint8List.fromList([5, 4, 3, 2]);
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'newer-local-note',
          sku: sku,
          teamNumber: '9999A',
          ruleCodesJson: jsonEncode(['<G1>']),
          severity: 'major',
          notes: 'Newer local note with photo',
          refereeName: 'Ref Alice',
          deviceId: 'device-test-123',
          createdAt: 1000,
          updatedAt: 5000,
          photoIdsJson: Value(jsonEncode(['keep-photo-1'])),
          isDeleted: const Value(false),
          version: const Value(2),
          isSynced: const Value(true),
        ),
      );
      await db.insertLocalPhotos([
        NotePhotosCompanion.insert(
          id: 'keep-photo-1',
          noteId: 'newer-local-note',
          sku: sku,
          bytes: Value(photoBytes),
          sizeBytes: Value(photoBytes.length),
          createdAt: 1000,
          isSynced: const Value(true),
          isDeleted: const Value(false),
        ),
      ]);

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': sku,
              'latestVersion': 3,
              'changes': [
                {
                  'id': 'newer-local-note',
                  'sku': sku,
                  'teamNumber': '9999A',
                  'ruleCodes': ['<G1>'],
                  'severity': 'major',
                  'notes': 'Older deleted copy',
                  'refereeName': 'Ref Alice',
                  'deviceId': 'device-test-123',
                  'createdAt': 1000,
                  'updatedAt': 3000,
                  'photoIds': ['keep-photo-1'],
                  'isDeleted': true,
                  'version': 3,
                }
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);

      await container.read(incidentControllerProvider.notifier).triggerSync();

      final note = (await db.getNotesByIds(['newer-local-note'])).single;
      expect(note.isDeleted, isFalse);
      expect(note.notes, 'Newer local note with photo');
      expect(note.isSynced, isFalse);

      final photos = await db.getPhotosForNote('newer-local-note');
      expect(photos.length, 1);
      expect(photos.first.id, 'keep-photo-1');
      expect(photos.first.isDeleted, isFalse);
      expect(photos.first.bytes, photoBytes);
    });

    test('surfaces push and pull HTTP 500 errors in syncSettingsProvider.lastError and leaves failed pushes unsynced', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'ERR01', shareRole: 'admin');

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'unsynced-err-note',
          sku: sku,
          teamNumber: '1234A',
          ruleCodesJson: jsonEncode([]),
          severity: 'general',
          notes: 'Should stay unsynced on 500',
          refereeName: 'Ref Alice',
          deviceId: 'device-test-123',
          createdAt: 1000,
          updatedAt: 1000,
          isSynced: const Value(false),
        ),
      );

      var pushStatus = 500;
      var pullStatus = 200;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push') {
          if (pushStatus != 200) {
            return http.Response('Internal Server Error', pushStatus);
          }
          return http.Response(
            jsonEncode({'success': true, 'latestVersion': 1, 'appliedCount': 1}),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          if (pullStatus != 200) {
            return http.Response('Pull Error', pullStatus);
          }
          return http.Response(jsonEncode({'sku': sku, 'latestVersion': 0, 'changes': []}), 200);
        }
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);

      // Push failure
      await container.read(incidentControllerProvider.notifier).triggerSync();
      expect(container.read(syncSettingsProvider).lastError, contains('500'));
      final afterPushFail = (await db.getNotesByIds(['unsynced-err-note'])).single;
      expect(afterPushFail.isSynced, isFalse);

      // Pull failure (even after push succeeds)
      pushStatus = 200;
      pullStatus = 500;
      await container.read(incidentControllerProvider.notifier).triggerSync();
      expect(container.read(syncSettingsProvider).lastError, contains('500'));
    });

    test('partial appliedCount without appliedIds does not blindly mark all pushed notes synced', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(sku, isShared: true, shareId: 'PART1', shareRole: 'admin');

      for (final id in ['part-note-1', 'part-note-2']) {
        await db.into(db.incidentNotes).insert(
          IncidentNotesCompanion.insert(
            id: id,
            sku: sku,
            teamNumber: '1234A',
            ruleCodesJson: jsonEncode([]),
            severity: 'general',
            notes: 'Note $id',
            refereeName: 'Ref Alice',
            deviceId: 'device-test-123',
            createdAt: 1000,
            updatedAt: 1000,
            isSynced: const Value(false),
          ),
        );
      }

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/push') {
          return http.Response(
            jsonEncode({'success': true, 'latestVersion': 1, 'appliedCount': 1}),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(jsonEncode({'sku': sku, 'latestVersion': 1, 'changes': []}), 200);
        }
        return http.Response('{}', 200);
      });

      final container = createContainer(syncHttpClient: mockClient);
      addTearDown(container.dispose);

      await container.read(incidentControllerProvider.notifier).triggerSync();

      final unsynced = await db.getUnsyncedNotes();
      expect(unsynced.map((n) => n.id).toSet(), {'part-note-1', 'part-note-2'});
    });
  });

  group('IncidentController - rule violation required for Minor/Major', () {
    test('severityRequiresRuleViolation matches minor and major case-insensitively', () {
      expect(severityRequiresRuleViolation('minor'), isTrue);
      expect(severityRequiresRuleViolation('MINOR'), isTrue);
      expect(severityRequiresRuleViolation('  Major  '), isTrue);
      expect(severityRequiresRuleViolation('general'), isFalse);
      expect(severityRequiresRuleViolation('inspection'), isFalse);
      expect(severityRequiresRuleViolation('disabled'), isFalse);
      expect(severityRequiresRuleViolation(''), isFalse);
    });

    test('addNote throws ArgumentError for minor/major without valid rules and allows other severities', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      for (final severity in ['minor', 'MAJOR', '  Minor ']) {
        await expectLater(
          controller.addNote(
            teamNumber: '1114A',
            ruleCodes: const [],
            severity: severity,
            notes: 'Missing rule',
          ),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          controller.addNote(
            teamNumber: '1114A',
            ruleCodes: const ['   ', ''],
            severity: severity,
            notes: 'Whitespace-only rule',
          ),
          throwsA(isA<ArgumentError>()),
        );
      }

      expect(await db.select(db.incidentNotes).get(), isEmpty);

      for (final severity in ['general', 'inspection', 'disabled']) {
        await controller.addNote(
          teamNumber: '1114A',
          ruleCodes: const [],
          severity: severity,
          notes: 'Allowed without rule',
        );
      }

      final notes = await db.select(db.incidentNotes).get();
      expect(notes.length, 3);
      expect(notes.map((n) => n.severity).toSet(), {'general', 'inspection', 'disabled'});
    });

    test('updateNote throws ArgumentError for minor/major without valid rules and preserves existing row', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final controller = container.read(incidentControllerProvider.notifier);

      const noteId = 'existing-valid-minor';
      const sku = 'RE-V5RC-24-1234';
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: noteId,
          sku: sku,
          teamNumber: '2056A',
          ruleCodesJson: jsonEncode(['<SG1>']),
          severity: 'minor',
          notes: 'Initial minor note',
          refereeName: 'Ref Alice',
          deviceId: 'device-test-123',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );

      await expectLater(
        controller.updateNote(
          id: noteId,
          teamNumber: '2056A',
          ruleCodes: const [],
          severity: 'minor',
          notes: 'Removed all rules',
        ),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        controller.updateNote(
          id: noteId,
          teamNumber: '2056A',
          ruleCodes: const ['  '],
          severity: 'major',
          notes: 'Upgraded to major without rule',
        ),
        throwsA(isA<ArgumentError>()),
      );

      final unchanged = await (db.select(db.incidentNotes)..where((t) => t.id.equals(noteId))).getSingle();
      expect(unchanged.severity, 'minor');
      expect(jsonDecode(unchanged.ruleCodesJson), ['<SG1>']);
      expect(unchanged.notes, 'Initial minor note');
      expect(unchanged.updatedAt, 1000);
    });

    test('SyncClient sends Bearer sessionToken on pull, push, and photo requests and omits it when null', () async {
      final capturedAuth = <String, String?>{};
      final mockClient = MockClient((request) async {
        capturedAuth['${request.method} ${request.url.path}'] = request.headers['authorization'];
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({'sku': 'SKU1', 'latestVersion': 0, 'changes': []}),
            200,
          );
        }
        if (request.url.path == '/api/sync/push') {
          return http.Response(
            jsonEncode({'success': true, 'latestVersion': 1, 'appliedCount': 1}),
            200,
          );
        }
        if (request.method == 'GET' && request.url.path.startsWith('/api/photos/')) {
          return http.Response.bytes(Uint8List.fromList([1, 2, 3]), 200, headers: {'content-type': 'image/jpeg'});
        }
        return http.Response('{}', 200);
      });

      final sampleNote = IncidentNote(
        id: 'n1',
        sku: 'SKU1',
        teamNumber: '111A',
        matchId: null,
        ruleCodesJson: jsonEncode(['<G1>']),
        severity: 'minor',
        notes: 'test',
        refereeName: 'Alice',
        deviceId: 'dev-1',
        createdAt: 1,
        updatedAt: 1,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 0,
        isSynced: false,
      );

      final tokenClient = SyncClient(
        baseUrl: 'https://test.roboref.app',
        deviceId: 'dev-1',
        sessionToken: 'sync-secret-tok',
        httpClient: mockClient,
      );
      await tokenClient.pullChangesResult(sku: 'SKU1', sinceVersion: 0, shareId: 'S1');
      await tokenClient.pushChanges(sku: 'SKU1', localNotes: [sampleNote], shareId: 'S1');
      await tokenClient.uploadPhoto(
        id: 'p1',
        noteId: 'n1',
        sku: 'SKU1',
        shareId: 'S1',
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      await tokenClient.downloadPhoto(id: 'p1', sku: 'SKU1', shareId: 'S1');
      await tokenClient.deletePhoto(id: 'p1', sku: 'SKU1', shareId: 'S1');

      expect(capturedAuth['GET /api/sync/pull'], 'Bearer sync-secret-tok');
      expect(capturedAuth['POST /api/sync/push'], 'Bearer sync-secret-tok');
      expect(capturedAuth['POST /api/photos/upload'], 'Bearer sync-secret-tok');
      expect(capturedAuth['GET /api/photos/p1'], 'Bearer sync-secret-tok');
      expect(capturedAuth['DELETE /api/photos/p1'], 'Bearer sync-secret-tok');

      capturedAuth.clear();
      final legacyClient = SyncClient(
        baseUrl: 'https://test.roboref.app',
        deviceId: 'dev-1',
        httpClient: mockClient,
      );
      await legacyClient.pullChangesResult(sku: 'SKU1', sinceVersion: 0, shareId: 'S1');
      await legacyClient.pushChanges(sku: 'SKU1', localNotes: [sampleNote], shareId: 'S1');
      expect(capturedAuth['GET /api/sync/pull'], isNull);
      expect(capturedAuth['POST /api/sync/push'], isNull);
    });

    test('IncidentController sends persisted shareSessionToken and disconnects cleanly on 403 pull', () async {
      const sku = 'RE-V5RC-24-1234';
      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'TOK99',
        shareRole: 'member',
        shareSessionToken: const Value('persisted-sync-tok'),
      );

      String? pullAuth;
      var statusCalled = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/sync/pull') {
          pullAuth = request.headers['authorization'];
          return http.Response(jsonEncode({'error': 'Not a member'}), 403);
        }
        if (request.url.path == '/api/share/status') {
          statusCalled = true;
          expect(request.headers['authorization'], 'Bearer persisted-sync-tok');
          return http.Response(jsonEncode({'isParticipant': false}), 403);
        }
        return http.Response('{}', 200);
      });

      // Override settings http client too so ShareController uses the same mock
      final combinedContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncClientHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(combinedContainer.dispose);

      await combinedContainer.read(incidentControllerProvider.notifier).triggerSync();

      expect(pullAuth, 'Bearer persisted-sync-tok');
      expect(statusCalled, isTrue);
      final event = await db.getEventBySku(sku);
      expect(event!.isShared, isFalse);
      expect(event.shareSessionToken, isNull);
      expect(combinedContainer.read(syncSettingsProvider).lastError, isNull);
    });
  });
}

class _ThrowingNotesAppDatabase extends AppDatabase {
  final Object error;

  _ThrowingNotesAppDatabase(super.connection, {required this.error}) : super.forTesting();

  @override
  Stream<List<IncidentNote>> watchNotesForSku(String sku) {
    return Stream<List<IncidentNote>>.error(error);
  }
}
