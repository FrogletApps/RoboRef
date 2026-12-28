import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/csv_import_service.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('can insert, query, and mark notes as synced', () async {
    const noteId = 'test-uuid-1';
    const sku = 'RE-V5RC-24-1234';

    await db.into(db.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value(noteId),
        sku: const Value(sku),
        teamNumber: const Value('1234A'),
        matchId: const Value('Q1'),
        ruleCodesJson: Value(jsonEncode(['G12', 'S1'])),
        severity: const Value('general'),
        notes: const Value('Entanglement near mobile goal'),
        refereeName: const Value('Ref Alice'),
        deviceId: const Value('device-1'),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        isDeleted: const Value(false),
        version: const Value(0),
        isSynced: const Value(false),
      ),
    );

    // Verify unsynced notes query
    final unsynced = await db.getUnsyncedNotes();
    expect(unsynced.length, 1);
    expect(unsynced.first.id, noteId);
    expect(unsynced.first.teamNumber, '1234A');
    expect(unsynced.first.isSynced, false);

    // Mark as synced
    await db.markNotesAsSynced([noteId]);
    final updatedUnsynced = await db.getUnsyncedNotes();
    expect(updatedUnsynced.isEmpty, true);

    // Test stream query
    final notes = await db.watchNotesForSku(sku).first;
    expect(notes.length, 1);
    expect(notes.first.severity, 'general');
  });

  test('can import Tournament Manager teams CSV and query teams', () async {
    const sku = 'RE-V5RC-24-9999';
    const teamsCsv = '''
Number,Name,City,State,Country
1111A,Alpha Bot,Austin,TX,USA
2222B,Beta Bot,London,,UK
3333C,Gamma Bot,Toronto,ON,Canada
''';

    final result = await CsvImportService.importTeamsCsv(
      csvContent: teamsCsv,
      sku: sku,
      db: db,
    );

    expect(result.success, true);
    expect(result.teamsImported, 3);

    final teams = await db.watchTeamsForSku(sku).first;
    expect(teams.length, 3);
    expect(teams[0].teamNumber, '1111A');
    expect(teams[0].teamName, 'Alpha Bot');
    expect(teams[1].teamNumber, '2222B');
    expect(teams[2].teamNumber, '3333C');
  });

  test('watchTeamsForSku and getTeamsForSku order smaller team numbers first (e.g. 96F before 1016X)', () async {
    const sku = 'RE-V5RC-24-SORT';
    const teamsCsv = '''
Number,Name,City,State,Country
1016X,Ten Sixteen,Toronto,ON,Canada
96F,Ninety Six,Austin,TX,USA
224A,Two Twenty Four,London,,UK
1B,One B,San Jose,CA,USA
''';

    await CsvImportService.importTeamsCsv(
      csvContent: teamsCsv,
      sku: sku,
      db: db,
    );

    final streamTeams = await db.watchTeamsForSku(sku).first;
    expect(streamTeams.map((t) => t.teamNumber).toList(), ['1B', '96F', '224A', '1016X']);

    final getTeams = await db.getTeamsForSku(sku);
    expect(getTeams.map((t) => t.teamNumber).toList(), ['1B', '96F', '224A', '1016X']);
  });

  test('can import Tournament Manager match schedule CSV and query matches', () async {
    const sku = 'RE-V5RC-24-9999';
    const matchesCsv = '''
Match,Field,Time,Red 1,Red 2,Blue 1,Blue 2
Q1,Field 1,09:00 AM,1111A,2222B,3333C,4444D
Q2,Field 2,09:10 AM,5555E,6666F,7777G,8888H
''';

    final result = await CsvImportService.importMatchesCsv(
      csvContent: matchesCsv,
      sku: sku,
      db: db,
    );

    expect(result.success, true);
    expect(result.matchesImported, 2);

    final matches = await db.watchMatchesForSku(sku).first;
    expect(matches.length, 2);
    expect(matches[0].name, 'Qualification 1');
    expect(matches[0].field, 'Field 1');
    expect(matches[0].scheduledTime, '09:00 AM');
    expect(jsonDecode(matches[0].redTeamsJson), ['1111A', '2222B']);
    expect(jsonDecode(matches[0].blueTeamsJson), ['3333C', '4444D']);
  });

  test('watchMatchesForSku and getMatchesForSku order matches chronologically (Practice, Q1-Q9, Q10-Q99, Finals)', () async {
    const sku = 'RE-V5RC-24-MATCH-SORT';
    const matchesCsv = '''
Match,Field,Time,Red 1,Red 2,Blue 1,Blue 2
Finals 1-1,Field 1,03:00 PM,1111A,2222B,3333C,4444D
Q10,Field 2,10:30 AM,1111A,2222B,3333C,4444D
Practice 1,Field 1,08:30 AM,1111A,2222B,3333C,4444D
QF 1-1,Field 1,01:30 PM,1111A,2222B,3333C,4444D
Q1,Field 1,09:00 AM,1111A,2222B,3333C,4444D
SF 1-1,Field 1,02:15 PM,1111A,2222B,3333C,4444D
Q2,Field 2,09:10 AM,1111A,2222B,3333C,4444D
Practice 2,Field 2,08:40 AM,1111A,2222B,3333C,4444D
R16 1-1,Field 1,01:00 PM,1111A,2222B,3333C,4444D
''';

    await CsvImportService.importMatchesCsv(
      csvContent: matchesCsv,
      sku: sku,
      db: db,
    );

    final streamMatches = await db.watchMatchesForSku(sku).first;
    expect(streamMatches.map((m) => m.name).toList(), [
      'Practice 1',
      'Practice 2',
      'Qualification 1',
      'Qualification 2',
      'Qualification 10',
      'R16 1-1',
      'QF 1-1',
      'SF 1-1',
      'Finals 1-1',
    ]);

    final getMatches = await db.getMatchesForSku(sku);
    expect(getMatches.map((m) => m.name).toList(), [
      'Practice 1',
      'Practice 2',
      'Qualification 1',
      'Qualification 2',
      'Qualification 10',
      'R16 1-1',
      'QF 1-1',
      'SF 1-1',
      'Finals 1-1',
    ]);
  });

  test('can import VEX IQ match schedule CSV with Team 1 & Team 2 and orders chronologically (Q1..Q10 then Finals 1-1 onwards)', () async {
    const sku = 'RE-VIQRC-24-IQ-SORT';
    const matchesCsv = '''
Match,Field,Time,Team 1,Team 2
Finals 1-5,Field 1,03:20 PM,1001A,1002B
Q10,Field 1,11:00 AM,1003C,1004D
Finals 1-1,Field 1,03:00 PM,1005E,1006F
Q1,Field 1,09:00 AM,1001A,1003C
Finals 1-2,Field 1,03:05 PM,1007G,1008H
Q2,Field 1,09:10 AM,1002B,1004D
''';

    final result = await CsvImportService.importMatchesCsv(
      csvContent: matchesCsv,
      sku: sku,
      db: db,
    );

    expect(result.success, true);
    expect(result.matchesImported, 6);

    final matches = await db.getMatchesForSku(sku);
    expect(matches.map((m) => m.name).toList(), [
      'Qualification 1',
      'Qualification 2',
      'Qualification 10',
      'Finals 1-1',
      'Finals 1-2',
      'Finals 1-5',
    ]);

    expect(jsonDecode(matches.first.redTeamsJson), ['1001A']);
    expect(jsonDecode(matches.first.blueTeamsJson), ['1003C']);
  });

  test('updateAdminRefereeName updates adminRefereeName and updatedAt timestamp', () async {
    const sku = 'RE-V5RC-24-TEST1';
    final initialTime = DateTime.now().millisecondsSinceEpoch - 10000;

    await db.upsertEvent(
      EventsCompanion(
        sku: const Value(sku),
        name: const Value('Test Tournament 1'),
        program: const Value('V5RC'),
        season: const Value('2024-2025'),
        startDate: const Value('2024-11-01'),
        endDate: const Value('2024-11-02'),
        updatedAt: Value(initialTime),
      ),
    );

    var event = await db.getEventBySku(sku);
    expect(event, isNotNull);
    expect(event!.adminRefereeName, isNull);
    expect(event.updatedAt, initialTime);

    // Call updateAdminRefereeName
    await db.updateAdminRefereeName(sku, 'Head Ref Alice');

    event = await db.getEventBySku(sku);
    expect(event, isNotNull);
    expect(event!.adminRefereeName, 'Head Ref Alice');
    expect(event.updatedAt, greaterThanOrEqualTo(initialTime + 10000));

    // Overwrite with a new name
    await db.updateAdminRefereeName(sku, 'Head Ref Bob');

    event = await db.getEventBySku(sku);
    expect(event, isNotNull);
    expect(event!.adminRefereeName, 'Head Ref Bob');
  });

  test('updateAdminRefereeName does nothing and does not throw for non-existent SKU', () async {
    const sku = 'RE-V5RC-24-EXISTING';
    const nonExistentSku = 'RE-V5RC-24-NONEXISTENT';

    await db.upsertEvent(
      EventsCompanion(
        sku: const Value(sku),
        name: const Value('Existing Tournament'),
        program: const Value('V5RC'),
        season: const Value('2024-2025'),
        startDate: const Value('2024-11-01'),
        endDate: const Value('2024-11-02'),
        adminRefereeName: const Value('Original Ref'),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );

    // Update non-existent SKU
    await db.updateAdminRefereeName(nonExistentSku, 'New Ref');

    // Verify existing event was unchanged
    final existingEvent = await db.getEventBySku(sku);
    expect(existingEvent, isNotNull);
    expect(existingEvent!.adminRefereeName, 'Original Ref');

    // Verify non-existent event is still null
    final nonExistentEvent = await db.getEventBySku(nonExistentSku);
    expect(nonExistentEvent, isNull);
  });

  test('clearTournamentData deletes matches and teams for specified sku, preserving other skus and tables', () async {
    const targetSku = 'RE-V5RC-24-TARGET';
    const otherSku = 'RE-V5RC-24-OTHER';

    // Insert teams and matches for target SKU
    await db.upsertTeams([
      const TeamsCompanion(
        teamNumber: Value('1001A'),
        sku: Value(targetSku),
        teamName: Value('Target Team A'),
      ),
    ]);
    await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('M1'),
        sku: Value(targetSku),
        divisionId: Value(1),
        name: Value('Qual 1'),
        redTeamsJson: Value('["1001A"]'),
        blueTeamsJson: Value('["1001B"]'),
      ),
    ]);

    // Insert teams and matches for other SKU
    await db.upsertTeams([
      const TeamsCompanion(
        teamNumber: Value('2002B'),
        sku: Value(otherSku),
        teamName: Value('Other Team B'),
      ),
    ]);
    await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('M2'),
        sku: Value(otherSku),
        divisionId: Value(1),
        name: Value('Qual 2'),
        redTeamsJson: Value('["2002B"]'),
        blueTeamsJson: Value('["2002C"]'),
      ),
    ]);

    // Insert incident note and event for target SKU
    await db.into(db.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-target-1'),
        sku: const Value(targetSku),
        teamNumber: const Value('1001A'),
        matchId: const Value('M1'),
        ruleCodesJson: const Value('["G12"]'),
        severity: const Value('warning'),
        notes: const Value('Target note'),
        refereeName: const Value('Ref Bob'),
        deviceId: const Value('device-1'),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
    await db.upsertEvent(
      EventsCompanion(
        sku: const Value(targetSku),
        name: const Value('Target Event'),
        program: const Value('V5RC'),
        season: const Value('2024-2025'),
        startDate: const Value('2024-11-01'),
        endDate: const Value('2024-11-02'),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );

    // Perform clearTournamentData for targetSku
    await db.clearTournamentData(targetSku);

    // Verify targetSku matches and teams are deleted
    final targetTeams = await db.getTeamsForSku(targetSku);
    final targetMatches = await db.getMatchesForSku(targetSku);
    expect(targetTeams.isEmpty, true);
    expect(targetMatches.isEmpty, true);

    // Verify otherSku matches and teams are intact
    final otherTeams = await db.getTeamsForSku(otherSku);
    final otherMatches = await db.getMatchesForSku(otherSku);
    expect(otherTeams.length, 1);
    expect(otherTeams.first.teamNumber, '2002B');
    expect(otherMatches.length, 1);
    expect(otherMatches.first.matchId, 'M2');

    // Verify incidentNotes and events for targetSku are untouched
    final notes = await db.watchNotesForSku(targetSku).first;
    expect(notes.length, 1);
    expect(notes.first.id, 'note-target-1');

    final event = await db.getEventBySku(targetSku);
    expect(event, isNotNull);
    expect(event!.name, 'Target Event');
  });

  test('clearTournamentData executes cleanly when called on a non-existent or empty sku', () async {
    const nonExistentSku = 'RE-V5RC-24-EMPTY';

    await db.clearTournamentData(nonExistentSku);

    final teams = await db.getTeamsForSku(nonExistentSku);
    final matches = await db.getMatchesForSku(nonExistentSku);
    expect(teams.isEmpty, true);
    expect(matches.isEmpty, true);
  });

  test('upsertMatches does not duplicate matches when refreshed with identical data even if matchId changes', () async {
    const sku = 'RE-V5RC-26-REFRESH-SAME';

    final count1 = await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('101'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","2222B"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
      const MatchesCompanion(
        matchId: Value('102'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 2'),
        field: Value('Field 2'),
        scheduledTime: Value('09:05 AM'),
        redTeamsJson: Value('["5555E","6666F"]'),
        blueTeamsJson: Value('["7777G","8888H"]'),
      ),
    ]);
    expect(count1, 2);

    // Refresh with identical match data (even with reordered teams within an alliance and new API matchIds)
    final count2 = await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('201'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["2222B","1111A"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
      const MatchesCompanion(
        matchId: Value('202'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 2'),
        field: Value('Field 2'),
        scheduledTime: Value('09:05 AM'),
        redTeamsJson: Value('["5555E","6666F"]'),
        blueTeamsJson: Value('["7777G","8888H"]'),
      ),
    ]);
    expect(count2, 0);

    final matches = await db.getMatchesForSku(sku);
    expect(matches.length, 2);
    expect(matches[0].name, 'Qualification 1');
    expect(matches[1].name, 'Qualification 2');
  });

  test('upsertMatches replaces match with most recent version when teams change and no notes are attached', () async {
    const sku = 'RE-V5RC-26-REFRESH-UPDATE';

    await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('101'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","2222B"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
    ]);

    // Refresh with updated teams and new API matchId
    final updatedCount = await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('501'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","9999Z"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
    ]);

    expect(updatedCount, 1);
    final matches = await db.getMatchesForSku(sku);
    expect(matches.length, 1);
    expect(matches.single.matchId, '501');
    expect(matches.single.name, 'Qualification 1');
    expect(jsonDecode(matches.single.redTeamsJson), ['1111A', '9999Z']);
  });

  test('upsertMatches preserves old match as (Old schedule) when match has notes attached and teams change', () async {
    const sku = 'RE-V5RC-26-REFRESH-NOTES';

    await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('101'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","2222B"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
      const MatchesCompanion(
        matchId: Value('102'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 2'),
        field: Value('Field 2'),
        scheduledTime: Value('09:05 AM'),
        redTeamsJson: Value('["5555E","6666F"]'),
        blueTeamsJson: Value('["7777G","8888H"]'),
      ),
    ]);

    // Attach a note to Q1 (Qualification 1)
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-q1'),
        sku: const Value(sku),
        teamNumber: const Value('1111A'),
        matchId: const Value('Q 1'),
        ruleCodesJson: const Value('["<SG1>"]'),
        severity: const Value('minor'),
        notes: const Value('Early expansion'),
        refereeName: const Value('Ref Jane'),
        deviceId: const Value('dev-1'),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    // Refresh schedule where both Q1 and Q2 teams changed
    final changedCount = await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('201'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","9999X"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
      const MatchesCompanion(
        matchId: Value('202'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 2'),
        field: Value('Field 2'),
        scheduledTime: Value('09:05 AM'),
        redTeamsJson: Value('["5555E","0000Y"]'),
        blueTeamsJson: Value('["7777G","8888H"]'),
      ),
    ]);

    expect(changedCount, 2);

    final matches = await db.getMatchesForSku(sku);
    // Q1 (Old schedule), Q1 (new), and Q2 (updated in place) -> 3 total matches
    expect(matches.length, 3);
    expect(matches[0].name, 'Qualification 1 (Old schedule)');
    expect(jsonDecode(matches[0].redTeamsJson), ['1111A', '2222B']);

    expect(matches[1].name, 'Qualification 1');
    expect(jsonDecode(matches[1].redTeamsJson), ['1111A', '9999X']);

    expect(matches[2].name, 'Qualification 2');
    expect(jsonDecode(matches[2].redTeamsJson), ['5555E', '0000Y']);

    // Refresh again with the same new schedule -> no changes and no extra duplicates
    final secondRefreshCount = await db.upsertMatches([
      const MatchesCompanion(
        matchId: Value('301'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 1'),
        field: Value('Field 1'),
        scheduledTime: Value('09:00 AM'),
        redTeamsJson: Value('["1111A","9999X"]'),
        blueTeamsJson: Value('["3333C","4444D"]'),
      ),
      const MatchesCompanion(
        matchId: Value('302'),
        sku: Value(sku),
        divisionId: Value(1),
        name: Value('Qualification 2'),
        field: Value('Field 2'),
        scheduledTime: Value('09:05 AM'),
        redTeamsJson: Value('["5555E","0000Y"]'),
        blueTeamsJson: Value('["7777G","8888H"]'),
      ),
    ]);
    expect(secondRefreshCount, 0);
    final matchesAfterSecondRefresh = await db.getMatchesForSku(sku);
    expect(matchesAfterSecondRefresh.length, 3);
  });

  test('migrates schema v3 incident_notes table cleanly to v4 with edit_history_json default', () async {
    final v3Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 3');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at)
              VALUES ('legacy-note-1', 'RE-V5RC-26-1000', '1114A', 'Q1', '["<SG1>"]', 'minor', 'Legacy note', 'Ref Alice', 'dev-1', 1000, 1000)
            ''');
          },
        ),
      ),
    );
    addTearDown(v3Db.close);

    final migratedNotes = await v3Db.watchNotesForSku('RE-V5RC-26-1000').first;
    expect(migratedNotes.length, 1);
    expect(migratedNotes.first.id, 'legacy-note-1');
    expect(migratedNotes.first.refereeName, 'Ref Alice');
    expect(migratedNotes.first.editHistoryJson, '[]');

    final migratedNames = await v3Db.getRefereeNameMap();
    expect(migratedNames['dev-1'], 'Ref Alice');
  });

  test('migrates schema v4 database cleanly to v5 and backfills referee_names from notes and edits', () async {
    final v4Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 4');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            final historyJson = jsonEncode([
              {
                'editedBy': 'Ref Alice New',
                'editedByDeviceId': 'dev-alice',
                'editedAt': 2000,
                'changes': {
                  'notes': {'from': 'Old', 'to': 'New'},
                },
              },
              {
                'editedBy': 'Ref Bob',
                'editedByDeviceId': 'dev-bob',
                'editedAt': 3000,
                'changes': {
                  'severity': {'from': 'minor', 'to': 'major'},
                },
              },
            ]);
            rawDb.execute(
              '''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at, edit_history_json)
              VALUES ('v4-note-1', 'RE-V5RC-26-1000', '1114A', 'Q1', '["<SG1>"]', 'major', 'New', 'Ref Alice Old', 'dev-alice', 1000, 3000, ?)
              ''',
              [historyJson],
            );
          },
        ),
      ),
    );
    addTearDown(v4Db.close);

    final names = await v4Db.getRefereeNameMap();
    expect(names['dev-alice'], 'Ref Alice New');
    expect(names['dev-bob'], 'Ref Bob');
  });

  test('migrates schema v5 referee_names table cleanly to v6 with nullable joined_at column', () async {
    final v5Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 5');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              CREATE TABLE referee_names (
                device_id TEXT NOT NULL PRIMARY KEY,
                referee_name TEXT NOT NULL,
                updated_at INTEGER NOT NULL,
                is_authoritative INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO referee_names (device_id, referee_name, updated_at, is_authoritative)
              VALUES ('dev-alice', 'Head Referee', 1000, 1)
            ''');
          },
        ),
      ),
    );
    addTearDown(v5Db.close);

    final initialEntries = await v5Db.watchRefereeEntries().first;
    expect(initialEntries.length, 1);
    expect(initialEntries.first.refereeName, 'Head Referee');
    expect(initialEntries.first.joinedAt, isNull);

    await v5Db.upsertRefereeName(
      deviceId: 'dev-alice',
      refereeName: 'Head Referee',
      isAuthoritative: true,
      joinedAt: 5000,
    );

    final updatedEntries = await v5Db.watchRefereeEntries().first;
    expect(updatedEntries.single.joinedAt, 5000);
  });

  test('migrates schema v7 incident_notes table cleanly to v8 with for_judges defaulting to false', () async {
    final v7Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 7');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                photo_ids_json TEXT NOT NULL DEFAULT '[]',
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at)
              VALUES ('v7-note-1', 'RE-V5RC-26-1000', '1114A', 'Q1', '["<SG1>"]', 'minor', 'Legacy v7 note', 'Ref Alice', 'dev-1', 1000, 1000)
            ''');
          },
        ),
      ),
    );
    addTearDown(v7Db.close);

    final migratedNotes = await v7Db.watchNotesForSku('RE-V5RC-26-1000').first;
    expect(migratedNotes.length, 1);
    expect(migratedNotes.first.id, 'v7-note-1');
    expect(migratedNotes.first.forJudges, isFalse);

    await v7Db.into(v7Db.incidentNotes).insert(
      IncidentNotesCompanion.insert(
        id: 'v8-note-1',
        sku: 'RE-V5RC-26-1000',
        teamNumber: '2056A',
        ruleCodesJson: '[]',
        severity: 'general',
        notes: 'Great sportsmanship',
        refereeName: 'Ref Alice',
        deviceId: 'dev-1',
        createdAt: 2000,
        updatedAt: 2000,
        forJudges: const Value(true),
      ),
    );

    final allNotes = await v7Db.watchNotesForSku('RE-V5RC-26-1000').first;
    expect(allNotes.length, 2);
    expect(allNotes.firstWhere((n) => n.id == 'v8-note-1').forJudges, isTrue);
  });

  test('migrates schema v8 incident_notes table cleanly to v10 with reports_json defaulting to empty list', () async {
    final v8Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 8');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                photo_ids_json TEXT NOT NULL DEFAULT '[]',
                for_judges INTEGER NOT NULL DEFAULT 0,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at, for_judges)
              VALUES ('v8-note-1', 'RE-V5RC-26-2000', '1234A', 'Q1', '["<SG1>"]', 'minor', 'Legacy v8 note', 'Ref Alice', 'dev-1', 1000, 1000, 1)
            ''');
          },
        ),
      ),
    );
    addTearDown(v8Db.close);

    final migratedNotes = await v8Db.watchNotesForSku('RE-V5RC-26-2000').first;
    expect(migratedNotes.length, 1);
    expect(migratedNotes.first.id, 'v8-note-1');
    expect(migratedNotes.first.forJudges, isTrue);
    expect(migratedNotes.first.reportsJson, '[]');

    await v8Db.into(v8Db.incidentNotes).insert(
      IncidentNotesCompanion.insert(
        id: 'v10-note-1',
        sku: 'RE-V5RC-26-2000',
        teamNumber: '2056A',
        ruleCodesJson: '[]',
        severity: 'general',
        notes: 'Note with report',
        refereeName: 'Ref Alice',
        deviceId: 'dev-1',
        createdAt: 2000,
        updatedAt: 2000,
        reportsJson: const Value('[{"reportedBy":"Ref Bob","reportedByDeviceId":"dev-2","reportedAt":2000}]'),
      ),
    );

    final allNotes = await v8Db.watchNotesForSku('RE-V5RC-26-2000').first;
    expect(allNotes.length, 2);
    expect(
      allNotes.firstWhere((n) => n.id == 'v10-note-1').reportsJson,
      contains('Ref Bob'),
    );
  });

  test('repairs broken schema v9 incident_notes table missing reports_json on upgrade to v10', () async {
    final brokenV9Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 9');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                photo_ids_json TEXT NOT NULL DEFAULT '[]',
                for_judges INTEGER NOT NULL DEFAULT 0,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at)
              VALUES ('broken-v9-note-1', 'RE-V5RC-26-3000', '9999Z', 'Q2', '["<G1>"]', 'general', 'Broken v9 note', 'Ref Alice', 'dev-1', 1000, 1000)
            ''');
          },
        ),
      ),
    );
    addTearDown(brokenV9Db.close);

    final repairedNotes = await brokenV9Db.watchNotesForSku('RE-V5RC-26-3000').first;
    expect(repairedNotes.length, 1);
    expect(repairedNotes.first.id, 'broken-v9-note-1');
    expect(repairedNotes.first.reportsJson, '[]');
    expect(repairedNotes.first.version, 0);
  });

  test('migrates schema v10 to v11 and resets incident_notes.version to 0 while preserving data', () async {
    final v10Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 10');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                photo_ids_json TEXT NOT NULL DEFAULT '[]',
                reports_json TEXT NOT NULL DEFAULT '[]',
                for_judges INTEGER NOT NULL DEFAULT 0,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO incident_notes (id, sku, team_number, match_id, rule_codes_json, severity, notes, referee_name, device_id, created_at, updated_at, for_judges, version, is_synced)
              VALUES ('v10-note-a', 'RE-V5RC-26-4000', '1114A', 'Q1', '["<G1>"]', 'minor', 'Keep me', 'Ref Alice', 'dev-1', 1000, 1500, 1, 42, 1)
            ''');
          },
        ),
      ),
    );
    addTearDown(v10Db.close);

    final migratedNotes = await v10Db.watchNotesForSku('RE-V5RC-26-4000').first;
    expect(migratedNotes.length, 1);
    expect(migratedNotes.first.id, 'v10-note-a');
    expect(migratedNotes.first.notes, 'Keep me');
    expect(migratedNotes.first.forJudges, isTrue);
    expect(migratedNotes.first.isSynced, isTrue);
    expect(migratedNotes.first.version, 0);
    expect(await v10Db.getLatestNoteVersion('RE-V5RC-26-4000'), 0);
  });

  test('upsertRemoteNotes does not overwrite strictly newer local note, merges history/reports, and marks unsynced', () async {
    const sku = 'RE-V5RC-26-SAFE';
    const noteId = 'safe-note-1';
    final localHistory = jsonEncode([
      {
        'editedBy': 'Ref Alice',
        'editedByDeviceId': 'dev-a',
        'editedAt': 2000,
        'changes': {
          'notes': {'from': 'Original', 'to': 'Local newer text'},
        },
      }
    ]);
    final localReports = jsonEncode([
      {'reportedBy': 'Ref Alice', 'reportedByDeviceId': 'dev-a', 'reportedAt': 2100},
    ]);

    await db.into(db.incidentNotes).insert(
      IncidentNotesCompanion.insert(
        id: noteId,
        sku: sku,
        teamNumber: '1114A',
        ruleCodesJson: jsonEncode(['<SG1>']),
        severity: 'major',
        notes: 'Local newer text',
        refereeName: 'Ref Alice',
        deviceId: 'dev-a',
        createdAt: 1000,
        updatedAt: 2500,
        editHistoryJson: Value(localHistory),
        reportsJson: Value(localReports),
        photoIdsJson: Value(jsonEncode(['photo-local-1'])),
        forJudges: const Value(true),
        isDeleted: const Value(false),
        version: const Value(5),
        isSynced: const Value(true),
      ),
    );

    final remoteHistory = jsonEncode([
      {
        'editedBy': 'Ref Bob',
        'editedByDeviceId': 'dev-b',
        'editedAt': 1500,
        'changes': {
          'severity': {'from': 'minor', 'to': 'major'},
        },
      }
    ]);
    final remoteReports = jsonEncode([
      {'reportedBy': 'Ref Bob', 'reportedByDeviceId': 'dev-b', 'reportedAt': 1600},
    ]);

    await db.upsertRemoteNotes([
      IncidentNotesCompanion(
        id: const Value(noteId),
        sku: const Value(sku),
        teamNumber: const Value('1114A'),
        ruleCodesJson: Value(jsonEncode(['<G1>'])),
        severity: const Value('minor'),
        notes: const Value('Stale server text'),
        refereeName: const Value('Ref Alice'),
        deviceId: const Value('dev-a'),
        createdAt: const Value(1000),
        updatedAt: const Value(1800),
        editHistoryJson: Value(remoteHistory),
        reportsJson: Value(remoteReports),
        photoIdsJson: Value(jsonEncode([])),
        forJudges: const Value(false),
        isDeleted: const Value(true),
        version: const Value(99),
        isSynced: const Value(true),
      ),
    ]);

    final saved = (await db.getNotesByIds([noteId])).single;
    expect(saved.notes, 'Local newer text');
    expect(saved.severity, 'major');
    expect(saved.forJudges, isTrue);
    expect(saved.isDeleted, isFalse);
    expect(saved.updatedAt, 2500);
    expect(saved.version, 5);
    expect(jsonDecode(saved.photoIdsJson), ['photo-local-1']);
    expect(saved.isSynced, isFalse);
    expect((jsonDecode(saved.editHistoryJson) as List).length, 2);
    expect((jsonDecode(saved.reportsJson) as List).length, 2);
  });

  test('upsertRemoteNotes merges additive fields non-destructively at equal updatedAt', () async {
    const sku = 'RE-V5RC-26-EQUAL';
    const noteId = 'equal-note-1';
    await db.into(db.incidentNotes).insert(
      IncidentNotesCompanion.insert(
        id: noteId,
        sku: sku,
        teamNumber: '2056A',
        ruleCodesJson: jsonEncode(['<G1>']),
        severity: 'minor',
        notes: 'Same timestamp note',
        refereeName: 'Ref Alice',
        deviceId: 'dev-a',
        createdAt: 1000,
        updatedAt: 2000,
        editHistoryJson: Value(jsonEncode([
          {
            'editedBy': 'Ref Alice',
            'editedByDeviceId': 'dev-a',
            'editedAt': 1500,
            'changes': {
              'notes': {'from': 'Init', 'to': 'Same timestamp note'},
            },
          }
        ])),
        reportsJson: Value(jsonEncode([
          {'reportedBy': 'Ref Alice', 'reportedByDeviceId': 'dev-a', 'reportedAt': 1800},
        ])),
        photoIdsJson: Value(jsonEncode(['photo-a'])),
        forJudges: const Value(true),
        isDeleted: const Value(false),
        version: const Value(2),
        isSynced: const Value(false),
      ),
    );

    await db.upsertRemoteNotes([
      IncidentNotesCompanion(
        id: const Value(noteId),
        sku: const Value(sku),
        teamNumber: const Value('2056A'),
        ruleCodesJson: Value(jsonEncode(['<G1>'])),
        severity: const Value('general'),
        notes: const Value('Older default copy'),
        refereeName: const Value('Ref Alice'),
        deviceId: const Value('dev-a'),
        createdAt: const Value(1000),
        updatedAt: const Value(2000),
        editHistoryJson: Value(jsonEncode([
          {
            'editedBy': 'Ref Bob',
            'editedByDeviceId': 'dev-b',
            'editedAt': 1600,
            'changes': {
              'severity': {'from': 'general', 'to': 'minor'},
            },
          }
        ])),
        reportsJson: Value(jsonEncode([
          {'reportedBy': 'Ref Bob', 'reportedByDeviceId': 'dev-b', 'reportedAt': 1900},
        ])),
        photoIdsJson: Value(jsonEncode(['photo-b', 'photo-a'])),
        forJudges: const Value(false),
        isDeleted: const Value(false),
        version: const Value(8),
        isSynced: const Value(true),
      ),
    ]);

    final saved = (await db.getNotesByIds([noteId])).single;
    expect(saved.notes, 'Same timestamp note');
    expect(saved.severity, 'minor');
    expect(saved.forJudges, isTrue);
    expect(jsonDecode(saved.photoIdsJson), ['photo-a', 'photo-b']);
    expect((jsonDecode(saved.editHistoryJson) as List).length, 2);
    expect((jsonDecode(saved.reportsJson) as List).length, 2);
    expect(saved.version, 8);
    expect(saved.isSynced, isFalse);
  });

  test('migrates schema v11 to v12 and adds nullable escalate_to_dq_threshold column while preserving events', () async {
    final v11Db = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 11');
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              )
            ''');
            rawDb.execute('''
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                sku TEXT NOT NULL,
                team_name TEXT,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL DEFAULT 1,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              )
            ''');
            rawDb.execute('''
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                edit_history_json TEXT NOT NULL DEFAULT '[]',
                photo_ids_json TEXT NOT NULL DEFAULT '[]',
                reports_json TEXT NOT NULL DEFAULT '[]',
                for_judges INTEGER NOT NULL DEFAULT 0,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              )
            ''');
            rawDb.execute('''
              INSERT INTO events (sku, name, program, season, start_date, end_date, is_shared, share_id, share_role, updated_at)
              VALUES ('RE-V5RC-26-5000', 'V11 Regional', 'V5RC', '2026-2027', '2026-11-10', '2026-11-11', 1, 'SHR123', 'admin', 5000)
            ''');
          },
        ),
      ),
    );
    addTearDown(v11Db.close);

    final event = await v11Db.getEventBySku('RE-V5RC-26-5000');
    expect(event, isNotNull);
    expect(event!.name, 'V11 Regional');
    expect(event.isShared, isTrue);
    expect(event.escalateToDqThreshold, isNull);

    await v11Db.updateEventEscalateToDqThreshold('RE-V5RC-26-5000', 4);
    final updated = await v11Db.getEventBySku('RE-V5RC-26-5000');
    expect(updated!.escalateToDqThreshold, 4);
  });

  test('updateEventEscalateToDqThreshold updates existing events, creates fallback rows, and supports Off (0) and null', () async {
    const existingSku = 'RE-V5RC-26-DQ1';
    const missingSku = 'RE-V5RC-26-DQ2';

    await db.upsertEvent(
      EventsCompanion.insert(
        sku: existingSku,
        name: 'DQ Test Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-01',
        endDate: '2026-12-02',
        updatedAt: 1000,
      ),
    );

    expect((await db.getEventBySku(existingSku))!.escalateToDqThreshold, isNull);

    await db.updateEventEscalateToDqThreshold(existingSku, 5);
    expect((await db.getEventBySku(existingSku))!.escalateToDqThreshold, 5);

    await db.updateEventEscalateToDqThreshold(existingSku, 0);
    expect((await db.getEventBySku(existingSku))!.escalateToDqThreshold, 0);

    await db.updateEventEscalateToDqThreshold(existingSku, null);
    expect((await db.getEventBySku(existingSku))!.escalateToDqThreshold, isNull);

    await db.updateEventEscalateToDqThreshold(missingSku.toLowerCase(), 4);
    final created = await db.getEventBySku(missingSku);
    expect(created, isNotNull);
    expect(created!.sku, missingSku);
    expect(created.escalateToDqThreshold, 4);
  });

  test('updateEventShareState persists share tokens when shared and clears them when disconnected', () async {
    const sku = 'RE-V5RC-26-TOK1';
    await db.upsertEvent(
      EventsCompanion.insert(
        sku: sku,
        name: 'Token Test Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-01',
        endDate: '2026-12-02',
        updatedAt: 1000,
      ),
    );

    await db.updateEventShareState(
      sku,
      isShared: true,
      shareId: 'TOK123',
      shareRole: 'admin',
      shareSessionToken: const Value('sess-tok-1'),
      shareAdminToken: const Value('admin-tok-1'),
      adminRefereeName: 'Alice',
      adminDeviceId: 'dev-alice',
    );

    var event = await db.getEventBySku(sku);
    expect(event!.isShared, isTrue);
    expect(event.shareSessionToken, 'sess-tok-1');
    expect(event.shareAdminToken, 'admin-tok-1');

    // Disconnecting without passing token overrides clears both tokens automatically.
    await db.updateEventShareState(
      sku,
      isShared: false,
      shareId: null,
      shareRole: null,
      adminRefereeName: null,
      adminDeviceId: null,
    );

    event = await db.getEventBySku(sku);
    expect(event!.isShared, isFalse);
    expect(event.shareSessionToken, isNull);
    expect(event.shareAdminToken, isNull);
  });
}
