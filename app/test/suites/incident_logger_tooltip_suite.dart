import 'dart:convert';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/matches/state/match_controller.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/widgets/note_edit_history_sheet.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';

void main() {
  testWidgets('IncidentLoggerScreen edit and delete IconButtons have tooltips "Edit Note" and "Delete Note"', (WidgetTester tester) async {
    final note = IncidentNote(
      id: 'note-1',
      sku: 'RE-VRC-24-0001',
      teamNumber: '1234A',
      matchId: 'Q1',
      ruleCodesJson: '["G1"]',
      severity: 'minor',
      notes: 'Minor rule warning',
      refereeName: 'Ref 1',
      deviceId: 'dev1',
      isDeleted: false,
      isSynced: true,
      version: 1,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(AsyncValue.data([note])),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final editButtonFinder = find.byTooltip('Edit Note');
    expect(editButtonFinder, findsOneWidget);

    final deleteButtonFinder = find.byTooltip('Delete Note');
    expect(deleteButtonFinder, findsOneWidget);

    final iconButtonFinder = find.ancestor(
      of: find.byIcon(Icons.delete_outline),
      matching: find.byType(IconButton),
    );
    expect(iconButtonFinder, findsOneWidget);

    final iconButton = tester.widget<IconButton>(iconButtonFinder);
    expect(iconButton.tooltip, equals('Delete Note'));
  });

  testWidgets('IncidentLoggerScreen can edit a saved note with pre-filled values and overwrite it on save', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Head Referee Jane',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(testDb.close);

    final initialTime = DateTime.now().millisecondsSinceEpoch - 5000;
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('edit-note-1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q12'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        severity: const Value('minor'),
        notes: const Value('Initial entanglement warning'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        createdAt: Value(initialTime),
        updatedAt: Value(initialTime),
        isDeleted: const Value(false),
        version: const Value(1),
        isSynced: const Value(true),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('Q 12'), findsOneWidget);
    expect(find.text('Initial entanglement warning'), findsOneWidget);

    // Tap the Edit Note button
    await tester.tap(find.byTooltip('Edit Note'));
    await tester.pumpAndSettle();

    // Window should say "Edit Note" at the top
    expect(find.text('Edit Note'), findsOneWidget);
    expect(find.text('New Note'), findsNothing);

    // Pre-existing information should be pre-filled
    expect(find.widgetWithText(TextField, '1114A'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Q12'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Initial entanglement warning'), findsOneWidget);

    final segmentedBtn = tester.widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>));
    expect(segmentedBtn.selected, equals({'minor'}));

    final sg1Chip = tester.widget<FilterChip>(find.widgetWithText(FilterChip, '<SG1> Starting a Match'));
    expect(sg1Chip.selected, isTrue);

    // Modify fields: change team to 2056A, match to Q15, severity to Major, add <SG9>, update notes
    await tester.enterText(find.widgetWithText(TextField, '1114A'), '2056A');
    await tester.enterText(find.widgetWithText(TextField, 'Q12'), 'Q15');
    await tester.enterText(
      find.widgetWithText(TextField, 'Initial entanglement warning'),
      'Upgraded to major violation after replay check',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Major'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Major'));
    await tester.pumpAndSettle();

    final sg9ChipFinder = find.widgetWithText(FilterChip, '<SG9> Alliance Goals are protected');
    await tester.ensureVisible(sg9ChipFinder);
    await tester.tap(sg9ChipFinder);
    await tester.pumpAndSettle();

    // Save edited note
    final saveButton = find.text('Save Changes');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    // Verify note was overwritten in database (still 1 note with the same id)
    final savedNotes = await testDb.select(testDb.incidentNotes).get();
    expect(savedNotes.length, 1);
    expect(savedNotes.first.id, 'edit-note-1');
    expect(savedNotes.first.teamNumber, '2056A');
    expect(savedNotes.first.matchId, 'Q15');
    expect(savedNotes.first.severity, 'major');
    expect(savedNotes.first.notes, 'Upgraded to major violation after replay check');
    expect(jsonDecode(savedNotes.first.ruleCodesJson), containsAll(['<SG1>', '<SG9>']));

    // Verify UI updated with overwritten note
    expect(find.text('2056A'), findsOneWidget);
    expect(find.text('Q 15'), findsOneWidget);
    expect(find.text('Upgraded to major violation after replay check'), findsOneWidget);
    expect(find.text('Initial entanglement warning'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('TeamListScreen Team History sheet allows editing a saved note', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Head Referee Jane',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(testDb.close);

    final initialTime = DateTime.now().millisecondsSinceEpoch - 5000;
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('team-hist-note-1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q3'),
        ruleCodesJson: Value(jsonEncode(['<S1>'])),
        severity: const Value('general'),
        notes: const Value('Original team history note'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        createdAt: Value(initialTime),
        updatedAt: Value(initialTime),
        isDeleted: const Value(false),
        version: const Value(1),
        isSynced: const Value(true),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: TeamListScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tap on team 1114A to open Team History sheet
    await tester.tap(find.text('1114A'));
    await tester.pumpAndSettle();

    expect(find.text('Team 1114A History'), findsOneWidget);
    expect(find.text('Original team history note'), findsOneWidget);
    expect(find.byTooltip('Edit Note'), findsOneWidget);

    // Tap Edit Note inside Team History sheet
    await tester.tap(find.byTooltip('Edit Note'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Note'), findsOneWidget);
    expect(find.widgetWithText(TextField, '1114A'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Q3'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Original team history note'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Original team history note'),
      'Edited from team history sheet',
    );
    final saveButton = find.text('Save Changes');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    final savedNotes = await testDb.select(testDb.incidentNotes).get();
    expect(savedNotes.length, 1);
    expect(savedNotes.first.id, 'team-hist-note-1');
    expect(savedNotes.first.notes, 'Edited from team history sheet');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('Edit Note sheet Cancel button discards edits', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Head Referee Jane',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(testDb.close);

    final initialTime = DateTime.now().millisecondsSinceEpoch - 5000;
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('cancel-note-1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q12'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        severity: const Value('minor'),
        notes: const Value('Original note text'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        createdAt: Value(initialTime),
        updatedAt: Value(initialTime),
        isDeleted: const Value(false),
        version: const Value(1),
        isSynced: const Value(true),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit Note'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cancel_note_button')), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Save Note'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Original note text'),
      'This edit should be discarded',
    );
    await tester.pumpAndSettle();

    final cancelButton = find.widgetWithText(OutlinedButton, 'Cancel');
    await tester.ensureVisible(cancelButton);
    await tester.pumpAndSettle();
    await tester.tap(cancelButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(find.text('Edit Note'), findsNothing);
    final savedNotes = await testDb.select(testDb.incidentNotes).get();
    expect(savedNotes.length, 1);
    expect(savedNotes.first.notes, 'Original note text');
    expect(savedNotes.first.version, 1);
    expect(find.text('Original note text'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('IncidentLoggerScreen search field shows clear button when typed and clears search query on tap', (WidgetTester tester) async {
    final notes = [
      IncidentNote(
        id: 'note-1',
        sku: 'RE-VRC-24-0001',
        teamNumber: '1234A',
        matchId: 'Q1',
        ruleCodesJson: '["G1"]',
        severity: 'minor',
        notes: 'Minor rule warning',
        refereeName: 'Ref 1',
        deviceId: 'dev1',
        isDeleted: false,
        isSynced: true,
        version: 1,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
      ),
      IncidentNote(
        id: 'note-2',
        sku: 'RE-VRC-24-0001',
        teamNumber: '5678B',
        matchId: 'Q2',
        ruleCodesJson: '["SG1"]',
        severity: 'major',
        notes: 'Major violation',
        refereeName: 'Ref 1',
        deviceId: 'dev1',
        isDeleted: false,
        isSynced: true,
        version: 1,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(AsyncValue.data(notes)),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.text('MINOR'), findsOneWidget);
    expect(find.text('MAJOR'), findsOneWidget);
    expect(find.text('MAJOR VIOLATION'), findsNothing);

    await tester.enterText(find.byType(TextField), '5678');
    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(find.text('5678B'), findsOneWidget);
    expect(find.text('1234A'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.text('1234A'), findsOneWidget);
    expect(find.text('5678B'), findsOneWidget);
  });

  testWidgets('MatchScheduleScreen search field shows clear button when typed and clears search query on tap', (WidgetTester tester) async {
    const matches = [
      Matche(
        matchId: 'm1',
        divisionId: 1,
        sku: 'RE-V5RC-26-4487',
        name: 'Qualifier #1',
        field: 'Field 1',
        scheduledTime: '09:00 AM',
        redTeamsJson: '["1114A", "2056A"]',
        blueTeamsJson: '["217A", "148A"]',
      ),
      Matche(
        matchId: 'm2',
        divisionId: 1,
        sku: 'RE-V5RC-26-4487',
        name: 'Qualifier #12',
        field: 'Field 2',
        scheduledTime: '09:30 AM',
        redTeamsJson: '["9999X", "8888Y"]',
        blueTeamsJson: '["7777Z", "6666W"]',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(matches)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Q12');
    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(find.text('9999X'), findsOneWidget);
    expect(find.text('1114A'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('9999X'), findsOneWidget);
  });

  testWidgets('IncidentLoggerScreen shows Created by, Last edited by, and opens Edit History sheet for edited notes', (WidgetTester tester) async {
    final createdAt = DateTime(2026, 11, 28, 10, 0, 0).millisecondsSinceEpoch;
    final edit1At = DateTime(2026, 11, 28, 10, 5, 0).millisecondsSinceEpoch;
    final edit2At = DateTime(2026, 11, 28, 10, 12, 30).millisecondsSinceEpoch;

    final uneditedNote = IncidentNote(
      id: 'note-unedited',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q1',
      ruleCodesJson: '["<SG1>"]',
      severity: 'general',
      notes: 'Fresh note without edits',
      refereeName: 'Creator Alice',
      deviceId: 'dev-alice',
      createdAt: createdAt,
      updatedAt: createdAt,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 1,
      isSynced: true,
    );

    final editedNote = IncidentNote(
      id: 'note-edited',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '2056A',
      matchId: 'Q15',
      ruleCodesJson: '["<SG1>","<GG2>"]',
      severity: 'major',
      notes: 'Upgraded to major after review',
      refereeName: 'Creator Alice',
      deviceId: 'dev-alice',
      createdAt: createdAt,
      updatedAt: edit2At,
      editHistoryJson: encodeNoteEditHistory([
        NoteEditEntry(
          editedBy: 'Editor Bob',
          editedByDeviceId: 'dev-bob',
          editedAt: edit1At,
          changes: const NoteEditChanges(
            severity: NoteValueChange(from: 'minor', to: 'major'),
            notes: NoteValueChange(
              from: 'Initial warning',
              to: 'Reviewing replay',
            ),
          ),
        ),
        NoteEditEntry(
          editedBy: 'Editor Charlie',
          editedByDeviceId: 'dev-charlie',
          editedAt: edit2At,
          changes: const NoteEditChanges(
            matchId: NoteValueChange(from: 'Q12', to: 'Q15'),
            ruleCodes: NoteValueChange(from: ['<SG1>'], to: ['<SG1>', '<GG2>']),
            notes: NoteValueChange(
              from: 'Reviewing replay',
              to: 'Upgraded to major after review',
            ),
          ),
        ),
      ]),
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 3,
      isSynced: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(
            AsyncValue.data([editedNote, uneditedNote]),
          ),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Both notes should show Creator Alice as creation user
    expect(find.text('Created by Creator Alice at 10:00:00'), findsNWidgets(2));
    // Only the edited note shows Last edited by Editor Charlie
    expect(find.text('Last edited by Editor Charlie at 10:12:30'), findsOneWidget);
    // Only the edited note has the View Edit History icon button
    expect(find.byTooltip('View Edit History'), findsOneWidget);

    // Tap View Edit History button
    await tester.tap(find.byTooltip('View Edit History'));
    await tester.pumpAndSettle();

    // Verify Edit History sheet content
    expect(find.text('Edit History'), findsOneWidget);
    expect(find.text('2056A • Q 15 • 2 edits'), findsOneWidget);
    expect(find.text('Edit #2'), findsOneWidget);
    expect(find.text('Edit #1'), findsOneWidget);
    expect(find.textContaining('Edited by Editor Charlie'), findsOneWidget);
    expect(find.textContaining('Edited by Editor Bob'), findsOneWidget);
    expect(find.text('Q 12'), findsOneWidget);
    expect(find.text('Q 15'), findsWidgets);
    expect(find.text('Minor'), findsOneWidget);
    expect(find.text('Major'), findsOneWidget);
    expect(find.text('Initial warning'), findsOneWidget);
    expect(find.text('Reviewing replay'), findsWidgets);

    // Scroll to the bottom of the Edit History sheet to verify the Created entry
    final historyList = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Created'),
      200.0,
      scrollable: historyList,
    );
    await tester.pumpAndSettle();

    final createdEntry = find.byKey(const ValueKey('note_edit_created_entry'));
    expect(createdEntry, findsOneWidget);
    expect(find.descendant(of: createdEntry, matching: find.text('Created')), findsOneWidget);
    expect(
      find.descendant(
        of: createdEntry,
        matching: find.textContaining('Created by Creator Alice'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('TeamListScreen Team History sheet shows creator, last editor, and Edit History button', (WidgetTester tester) async {
    final createdAt = DateTime(2026, 11, 28, 9, 15, 0).millisecondsSinceEpoch;
    final editedAt = DateTime(2026, 11, 28, 9, 25, 0).millisecondsSinceEpoch;

    final editedNote = IncidentNote(
      id: 'team-note-edited',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q3',
      ruleCodesJson: '["<S1>"]',
      severity: 'major',
      notes: 'Updated safety report',
      refereeName: 'Creator Alice',
      deviceId: 'dev-alice',
      createdAt: createdAt,
      updatedAt: editedAt,
      editHistoryJson: encodeNoteEditHistory([
        NoteEditEntry(
          editedBy: 'Editor Bob',
          editedByDeviceId: 'dev-bob',
          editedAt: editedAt,
          changes: const NoteEditChanges(
            severity: NoteValueChange(from: 'minor', to: 'major'),
            notes: NoteValueChange(from: 'Original safety note', to: 'Updated safety report'),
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(AsyncValue.data([editedNote])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(showAppBar: false),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('1114A'));
    await tester.pumpAndSettle();

    expect(find.text('Team 1114A History'), findsOneWidget);
    expect(find.text('Created by Creator Alice at 09:15:00'), findsOneWidget);
    expect(find.text('Last edited by Editor Bob at 09:25:00'), findsOneWidget);
    expect(find.byTooltip('View Edit History'), findsOneWidget);

    await tester.tap(find.byTooltip('View Edit History'));
    await tester.pumpAndSettle();

    expect(find.text('Edit History'), findsOneWidget);
    expect(find.text('Edit #1'), findsOneWidget);
    expect(find.text('Original safety note'), findsOneWidget);
    expect(find.text('Updated safety report'), findsWidgets);
  });

  testWidgets('IncidentLoggerScreen with edited notes and NoteEditHistorySheet render cleanly at 200% text scale', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final createdAt = DateTime(2026, 11, 28, 10, 0, 0).millisecondsSinceEpoch;
    final editedAt = DateTime(2026, 11, 28, 10, 15, 0).millisecondsSinceEpoch;
    final editedNote = IncidentNote(
      id: 'scale-edited-note',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q12',
      ruleCodesJson: jsonEncode(['<SG1>', '<GG2>']),
      severity: 'major',
      notes: 'Upgraded after replay review with additional head referee notes',
      refereeName: 'Head Referee Alice',
      deviceId: 'dev-alice',
      createdAt: createdAt,
      updatedAt: editedAt,
      editHistoryJson: encodeNoteEditHistory([
        NoteEditEntry(
          editedBy: 'Head Referee Bob',
          editedByDeviceId: 'dev-bob',
          editedAt: editedAt,
          changes: const NoteEditChanges(
            teamNumber: NoteValueChange(from: '2056A', to: '1114A'),
            matchId: NoteValueChange(from: 'Q10', to: 'Q12'),
            severity: NoteValueChange(from: 'minor', to: 'major'),
            ruleCodes: NoteValueChange(from: ['<SG1>'], to: ['<SG1>', '<GG2>']),
            notes: NoteValueChange(
              from: 'Initial warning',
              to: 'Upgraded after replay review with additional head referee notes',
            ),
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(AsyncValue.data([editedNote])),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: const IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final historyBtn = find.byTooltip('View Edit History');
    await tester.ensureVisible(historyBtn);
    await tester.pumpAndSettle();
    await tester.tap(historyBtn);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Edit History'), findsOneWidget);
  });

  testWidgets('Creating and editing a note with For Judges toggle saves flag, displays badge, and logs edit history', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Head Referee Jane',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(testDb.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open New Note sheet and create a note flagged for judges
    await tester.tap(find.text('Add Note'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '1114A');
    await tester.enterText(
      find.widgetWithText(TextField, 'Referee Notes'),
      'Helped opponent fix robot',
    );
    final toggleFinder = find.byKey(const ValueKey('for_judges_toggle'));
    await tester.ensureVisible(toggleFinder);
    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();

    final saveNoteBtn = find.byKey(const ValueKey('save_note_button'));
    await tester.ensureVisible(saveNoteBtn);
    await tester.tap(saveNoteBtn);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    var savedNotes = await testDb.select(testDb.incidentNotes).get();
    expect(savedNotes.length, 1);
    expect(savedNotes.single.forJudges, isTrue);
    expect(find.text('FOR JUDGES'), findsOneWidget);

    // Edit note: verify toggle is pre-filled, toggle it off, save, and verify edit history
    await tester.tap(find.byTooltip('Edit Note'));
    await tester.pumpAndSettle();

    final switchInEdit = tester.widget<Switch>(
      find.descendant(
        of: find.byKey(const ValueKey('for_judges_toggle')),
        matching: find.byType(Switch),
      ),
    );
    expect(switchInEdit.value, isTrue);

    await tester.ensureVisible(toggleFinder);
    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();

    await tester.ensureVisible(saveNoteBtn);
    await tester.tap(saveNoteBtn);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    savedNotes = await testDb.select(testDb.incidentNotes).get();
    expect(savedNotes.single.forJudges, isFalse);
    expect(find.text('FOR JUDGES'), findsNothing);

    await tester.tap(find.byTooltip('View Edit History'));
    await tester.pumpAndSettle();
    final historySheet = find.byType(NoteEditHistorySheet);
    expect(historySheet, findsOneWidget);
    expect(find.descendant(of: historySheet, matching: find.text('For Judges')), findsOneWidget);
    expect(find.descendant(of: historySheet, matching: find.text('Yes')), findsOneWidget);
    expect(find.descendant(of: historySheet, matching: find.text('No')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('IncidentLoggerScreen For Judges filter chip filters notes and shows empty state when none match', (WidgetTester tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final judgeNote = IncidentNote(
      id: 'judge-note-1',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q1',
      ruleCodesJson: '[]',
      severity: 'general',
      notes: 'Outstanding sportsmanship',
      refereeName: 'Ref 1',
      deviceId: 'dev1',
      createdAt: now,
      updatedAt: now,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: true,
      isDeleted: false,
      version: 1,
      isSynced: true,
    );
    final regularNote = IncidentNote(
      id: 'regular-note-1',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '2056A',
      matchId: 'Q2',
      ruleCodesJson: '["<SG1>"]',
      severity: 'minor',
      notes: 'Starting line warning',
      refereeName: 'Ref 1',
      deviceId: 'dev1',
      createdAt: now - 1000,
      updatedAt: now - 1000,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 1,
      isSynced: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(
            AsyncValue.data([judgeNote, regularNote]),
          ),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('2056A'), findsOneWidget);
    expect(find.text('FOR JUDGES'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('notes_filter_for_judges')));
    await tester.pumpAndSettle();

    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('2056A'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('notes_filter_all')));
    await tester.pumpAndSettle();

    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('2056A'), findsOneWidget);

    // Empty state when filtering For Judges and no notes are flagged
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(
            AsyncValue.data([regularNote]),
          ),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notes_filter_for_judges')));
    await tester.pumpAndSettle();

    expect(find.text('No notes flagged for judges yet.'), findsOneWidget);
  });

  testWidgets('TeamListScreen Team History sheet displays FOR JUDGES badge on flagged notes', (WidgetTester tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final judgeNote = IncidentNote(
      id: 'team-judge-note',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q5',
      ruleCodesJson: '[]',
      severity: 'general',
      notes: 'Clean pit organization and sportsmanship',
      refereeName: 'Ref Jane',
      deviceId: 'dev-jane',
      createdAt: now,
      updatedAt: now,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: true,
      isDeleted: false,
      version: 1,
      isSynced: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeTournamentNotesProvider.overrideWithValue(
            AsyncValue.data([judgeNote]),
          ),
        ],
        child: const MaterialApp(
          home: TeamListScreen(showAppBar: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1114A'));
    await tester.pumpAndSettle();

    expect(find.text('Team 1114A History'), findsOneWidget);
    expect(find.text('FOR JUDGES'), findsOneWidget);
  });

  testWidgets('IncidentLoggerScreen AppBar uses Icons.refresh for Sync Notes', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          activeTournamentNotesProvider.overrideWithValue(const AsyncValue.data([])),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const MaterialApp(
          home: IncidentLoggerScreen(showAppBar: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final appBarFinder = find.byType(AppBar);
    expect(appBarFinder, findsOneWidget);

    final syncButtonFinder = find.descendant(
      of: appBarFinder,
      matching: find.byTooltip('Sync Notes'),
    );
    expect(syncButtonFinder, findsOneWidget);
    expect(
      find.descendant(of: syncButtonFinder, matching: find.byIcon(Icons.refresh)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: appBarFinder, matching: find.byIcon(Icons.sync)),
      findsNothing,
    );
  });
}
