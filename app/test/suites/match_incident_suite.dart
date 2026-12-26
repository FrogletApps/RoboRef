import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/widgets/rule_selection_sheet.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/rules/data/default_rules.dart';
import 'package:roboref/features/rules/models/rule_model.dart';
import 'package:roboref/core/utils/match_utils.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase testDb;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-26-4487',
      'referee_name': 'Head Referee Jane',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });
    prefs = await SharedPreferences.getInstance();
    testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );

    // Seed test teams
    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('1114A'),
        teamName: Value('Simbotics'),
      ),
    );
    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('2056A'),
        teamName: Value('OP Robotics'),
      ),
    );

    // Seed test match
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m1'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Q12'),
        field: const Value('Field 1'),
        scheduledTime: const Value('09:30 AM'),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
    );
  });

  tearDown(() async {
    await testDb.close();
  });

  testWidgets('AddIncidentSheet pre-fills initialMatch and displays match teams', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(
              initialMatch: 'Q12',
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Match field has initial value 'Q12'
    final matchField = find.widgetWithText(TextField, 'Q12');
    expect(matchField, findsOneWidget);

    // Verify match teams chips are shown for 1114A, 2056A, 217A, 148A
    expect(find.text('Teams in match:'), findsOneWidget);
    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('2056A'), findsOneWidget);
    expect(find.text('217A'), findsOneWidget);
    expect(find.text('148A'), findsOneWidget);

    // Tap on team chip 1114A
    await tester.tap(find.text('1114A'));
    await tester.pumpAndSettle();

    // Verify Team Number field now contains 1114A
    final teamField = find.widgetWithText(TextField, '1114A');
    expect(teamField, findsOneWidget);

    // Enter note and submit
    await tester.enterText(
      find.widgetWithText(TextField, 'Describe details, warnings given, or match conditions...'),
      'Entanglement warning',
    );
    await tester.pumpAndSettle();

    final saveButton = find.text('Save Note');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();

    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    // Verify saved note in database
    final notes = await (testDb.select(testDb.incidentNotes)).get();
    expect(notes.length, equals(1));
    expect(notes.first.matchId, equals('Q12'));
    expect(notes.first.teamNumber, equals('1114A'));
    expect(notes.first.notes, equals('Entanglement warning'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen opens match details with full match name and opens AddIncidentSheet for a specific team', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Match card for Q 12 should be visible
    expect(find.text('Q 12'), findsOneWidget);
    expect(find.text('Field 1'), findsOneWidget);

    // Tap on match Q 12
    await tester.tap(find.text('Q 12'));
    await tester.pumpAndSettle();

    // Match details modal should show full match name and no general "Add Note for Q 12" button
    expect(find.text('Qualification 12'), findsOneWidget);
    expect(find.text('Actions for Q 12'), findsNothing);
    expect(find.text('Add Note for Q 12'), findsNothing);
    expect(find.text('Pre-fills match number into note'), findsNothing);

    // Tap on Add Note button for team 2056A
    final addNote2056 = find.byKey(const ValueKey('add_note_2056A'));
    expect(addNote2056, findsOneWidget);
    await tester.ensureVisible(addNote2056);
    await tester.tap(addNote2056);
    await tester.pumpAndSettle();

    // AddIncidentSheet should open with both Q 12 and 2056A pre-filled
    expect(find.text('New Note'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Q 12'), findsOneWidget);
    expect(find.widgetWithText(TextField, '2056A'), findsOneWidget);

    // Save incident
    final saveButton = find.text('Save Note');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();

    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    final notes = await (testDb.select(testDb.incidentNotes)).get();
    expect(notes.length, equals(1));
    expect(notes.first.matchId, equals('Q 12'));
    expect(notes.first.teamNumber, equals('2056A'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen match details sheet displays full name (e.g. Practice 2) and violation counts per team', (WidgetTester tester) async {
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m_p2'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('P2'),
        field: const Value('Field 2'),
        scheduledTime: const Value('08:45 AM'),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    // Log P 2 notes for 1114A using format variants ('P 2', 'P2', 'Practice 2')
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('P 2'),
        severity: const Value('minor'),
        notes: const Value('Early start'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v2'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('P2'),
        severity: const Value('major'),
        notes: const Value('Repeated SG1 and GG2'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['SG1', '<GG2>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v3'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Practice 2'),
        severity: const Value('minor'),
        notes: const Value('Minor warning'),
        refereeName: const Value('Ref B'),
        deviceId: const Value('d2'),
        ruleCodesJson: Value(jsonEncode([])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    // Notes for 1114A on OTHER matches and unattached (should NOT appear in P 2 details)
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v_other_p1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('P 1'),
        severity: const Value('minor'),
        notes: const Value('Other match P1'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<G4>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v_other_q1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 1'),
        severity: const Value('major'),
        notes: const Value('Other match Q1'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<SG5>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v_other_unattached'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value(null),
        severity: const Value('minor'),
        notes: const Value('Unattached note'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<G1>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    // Log 1 Disabled for 217A on P 2 and another note on Q 2 (should NOT appear in P 2 details)
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v4'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('217A'),
        matchId: const Value('P 2'),
        severity: const Value('disabled'),
        notes: const Value('Safety disablement'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<S1>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v4_other_q2'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('217A'),
        matchId: const Value('Q 2'),
        severity: const Value('minor'),
        notes: const Value('Other match Q2'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<SG5>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    // Log a note for 2056A on Q 1 only (should NOT appear as a pill on P 2, only in Team Details)
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('v5_other_q1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('2056A'),
        matchId: const Value('Q 1'),
        severity: const Value('minor'),
        notes: const Value('Prior match Q1 warning for 2056A'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<G4>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Practice 2 card is displayed as P 2
    expect(find.text('P 2'), findsOneWidget);
    await tester.tap(find.text('P 2'));
    await tester.pumpAndSettle();

    // Title should be full name "Practice 2"
    expect(find.text('Practice 2'), findsOneWidget);
    expect(find.text('Actions for P 2'), findsNothing);
    expect(find.text('Add Note for P 2'), findsNothing);

    // Verify 1114A combined violation pills ONLY reflect P 2 notes
    final team1114Card = find.byKey(const ValueKey('match_team_1114A'));
    expect(team1114Card, findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('RED')), findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('Major <SG1> ×1')), findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('Major <GG2> ×1')), findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('Minor <SG1> ×1')), findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('Minor ×1')), findsOneWidget);
    expect(find.descendant(of: team1114Card, matching: find.text('Minor <G4> ×1')), findsNothing);
    expect(find.descendant(of: team1114Card, matching: find.text('Major <SG5> ×1')), findsNothing);
    expect(find.descendant(of: team1114Card, matching: find.text('Minor <G1> ×1')), findsNothing);

    // Ensure rule type and rule reference are NOT in separate pills
    expect(find.descendant(of: team1114Card, matching: find.text('1 Major')), findsNothing);
    expect(find.descendant(of: team1114Card, matching: find.text('2 Minor')), findsNothing);
    expect(find.descendant(of: team1114Card, matching: find.text('<SG1> ×2')), findsNothing);

    // Verify Minor pill is yellow and Major pill is a shade of red distinct from the Red team pill
    final team1114PillContainer = tester.widget<Container>(
      find.ancestor(
        of: find.descendant(of: team1114Card, matching: find.text('1114A')),
        matching: find.byType(Container),
      ).first,
    );
    final majorPillContainer = tester.widget<Container>(
      find.ancestor(
        of: find.descendant(of: team1114Card, matching: find.text('Major <SG1> ×1')),
        matching: find.byType(Container),
      ).first,
    );
    final minorPillContainer = tester.widget<Container>(
      find.ancestor(
        of: find.descendant(of: team1114Card, matching: find.text('Minor <SG1> ×1')),
        matching: find.byType(Container),
      ).first,
    );

    final teamRedColor = (team1114PillContainer.decoration as BoxDecoration).color;
    final majorColor = (majorPillContainer.decoration as BoxDecoration).color;
    final minorColor = (minorPillContainer.decoration as BoxDecoration).color;

    expect(teamRedColor, equals(Colors.red.shade700));
    expect(majorColor, equals(Colors.red.shade900));
    expect(majorColor, isNot(equals(teamRedColor)));
    expect(minorColor, equals(Colors.yellow.shade600));

    // Verify 217A combined violation pill ONLY reflects P 2 (Disabled <S1> ×1) and not Q 2
    final team217Card = find.byKey(const ValueKey('match_team_217A'));
    expect(team217Card, findsOneWidget);
    expect(find.descendant(of: team217Card, matching: find.text('BLUE')), findsOneWidget);
    expect(find.descendant(of: team217Card, matching: find.text('Disabled <S1> ×1')), findsOneWidget);
    expect(find.descendant(of: team217Card, matching: find.text('Minor <SG5> ×1')), findsNothing);

    // Verify 2056A (notes only on Q 1) shows 'No notes for this match' and no violation pills
    final team2056Card = find.byKey(const ValueKey('match_team_2056A'));
    expect(team2056Card, findsOneWidget);
    expect(find.descendant(of: team2056Card, matching: find.text('No notes for this match')), findsOneWidget);
    expect(find.descendant(of: team2056Card, matching: find.text('Minor <G4> ×1')), findsNothing);

    // Tapping 2056A still opens TeamDetailsSheet with its full event history (including Q 1 note)
    await tester.tap(find.descendant(of: team2056Card, matching: find.text('2056A')));
    await tester.pumpAndSettle();
    expect(find.text('Team 2056A'), findsOneWidget);
    expect(find.text('Prior match Q1 warning for 2056A'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchDetailsSheet opens TeamDetailsSheet on team tap and returns to match sheet on pop', (WidgetTester tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('team-detail-note-1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 12'),
        severity: const Value('minor'),
        notes: const Value('Crossing line warning'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m_single_alliance'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('P1'),
        field: const Value('IQ Field 1'),
        scheduledTime: const Value('08:15 AM'),
        redTeamsJson: Value(jsonEncode(['1114A', '999Z'])),
        blueTeamsJson: Value(jsonEncode([])),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Qualification 12 match details sheet
    await tester.tap(find.text('Q 12'));
    await tester.pumpAndSettle();
    expect(find.text('Qualification 12'), findsOneWidget);

    // 1. Tap registered team card 1114A -> opens TeamDetailsSheet with notes and schedule
    final card1114 = find.byKey(const ValueKey('match_team_1114A'));
    await tester.tap(find.descendant(of: card1114, matching: find.text('1114A')));
    await tester.pumpAndSettle();

    expect(find.text('Team 1114A'), findsOneWidget);
    expect(find.text('Simbotics'), findsOneWidget);
    expect(find.text('Crossing line warning'), findsOneWidget);

    // Switch to Schedule tab and verify team's matches appear
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Q 12'), findsWidgets);
    expect(find.text('P 1'), findsWidgets);

    // 2. Dismiss TeamDetailsSheet -> returns cleanly to MatchDetailsSheet
    Navigator.of(tester.element(find.text('Team 1114A'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Team 1114A'), findsNothing);
    expect(find.text('Qualification 12'), findsOneWidget);

    // 3. Tap unregistered team without notes (148A) -> opens TeamDetailsSheet without error
    final card148 = find.byKey(const ValueKey('match_team_148A'));
    await tester.ensureVisible(card148);
    await tester.tap(find.descendant(of: card148, matching: find.text('148A')));
    await tester.pumpAndSettle();

    expect(find.text('Team 148A'), findsOneWidget);
    expect(find.text('No notes logged for this team yet.'), findsOneWidget);

    // Dismiss TeamDetailsSheet and MatchDetailsSheet
    Navigator.of(tester.element(find.text('Team 148A'))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Qualification 12'))).pop();
    await tester.pumpAndSettle();

    // 4. Open single-alliance match (P 1) and tap team 999Z -> opens TeamDetailsSheet
    await tester.tap(find.text('P 1'));
    await tester.pumpAndSettle();
    expect(find.text('Practice 1'), findsOneWidget);

    final card999 = find.byKey(const ValueKey('match_team_999Z'));
    await tester.tap(find.descendant(of: card999, matching: find.text('999Z')));
    await tester.pumpAndSettle();

    expect(find.text('Team 999Z'), findsOneWidget);
    expect(find.text('No notes logged for this team yet.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AddIncidentSheet allows selecting multiple rules with Quick Reference Guide summaries', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Select team
    await tester.enterText(
      find.widgetWithText(TextField, 'Team Number *'),
      '1114A',
    );
    await tester.pumpAndSettle();

    // Click "Show More Rules" button to open RuleSelectionSheet
    final selectRulesBtn = find.widgetWithText(OutlinedButton, 'Show More Rules');
    expect(selectRulesBtn, findsOneWidget);
    await tester.tap(selectRulesBtn);
    await tester.pumpAndSettle();

    // In RuleSelectionSheet modal, verify title and search for GG2
    expect(find.text('Select Rule Violations'), findsOneWidget);
    expect(find.text('V5RC Override (137 rules)'), findsOneWidget);

    // Search GG2
    final searchInput = find.widgetWithText(TextField, 'Search by rule code (SG1, GG2...) or summary...');
    expect(searchInput, findsOneWidget);
    await tester.enterText(searchInput, 'GG2');
    await tester.pumpAndSettle();

    expect(find.text('<GG2>'), findsOneWidget);
    expect(find.text("A Team's Robot should attend every Match"), findsOneWidget);

    // Tap to select GG2
    await tester.tap(find.text("A Team's Robot should attend every Match"));
    await tester.pumpAndSettle();

    // Clear search and search for SG1
    await tester.enterText(searchInput, 'SG1');
    await tester.pumpAndSettle();

    expect(find.text('<SG1>'), findsOneWidget);
    expect(find.text('Starting a Match'), findsOneWidget);

    // Tap to select SG1
    await tester.tap(find.text('Starting a Match'));
    await tester.pumpAndSettle();

    // Tap Done button
    await tester.tap(find.widgetWithText(ElevatedButton, 'Done (2)'));
    await tester.pumpAndSettle();

    // Verify section heading says "Most Common Rule Violations"
    expect(find.text('Most Common Rule Violations'), findsOneWidget);
    expect(find.text('Rule Violations'), findsNothing);

    // Verify selected rule chips are shown consistently as selected FilterChips
    expect(find.widgetWithText(FilterChip, "<SG1> Starting a Match"), findsOneWidget);
    expect(find.widgetWithText(FilterChip, "<GG2> A Team's Robot should attend every Match"), findsOneWidget);

    // On default 800x600 viewport (which requires scrolling), rule chips are reduced to min 2 (the 2 selected rules)
    expect(find.byType(FilterChip), findsNWidgets(2));

    // Save note
    final saveButton = find.text('Save Note');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    // Verify database record has both rule codes
    final notes = await (testDb.select(testDb.incidentNotes)).get();
    expect(notes.length, equals(1));
    final decodedRules = (jsonDecode(notes.first.ruleCodesJson) as List).cast<String>();
    expect(decodedRules.contains('<SG1>') || decodedRules.contains('SG1'), isTrue);
    expect(decodedRules.contains('<GG2>') || decodedRules.contains('GG2'), isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AddIncidentSheet allows submitting note with zero rules', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // On default 800x600 viewport (which requires scrolling), minimum 2 unselected candidate chips are shown
    expect(find.byType(FilterChip), findsNWidgets(2));

    // Enter team number only
    await tester.enterText(
      find.widgetWithText(TextField, 'Team Number *'),
      '2056A',
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Describe details, warnings given, or match conditions...'),
      'General sportsmanship note without specific rule infraction',
    );
    await tester.pumpAndSettle();

    // Save note with no rules selected
    final saveButton = find.text('Save Note');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    final notes = await (testDb.select(testDb.incidentNotes)).get();
    expect(notes.length, equals(1));
    final decodedRules = (jsonDecode(notes.first.ruleCodesJson) as List);
    expect(decodedRules.isEmpty, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AddIncidentSheet displays consistent chips with max 6 on tall screens and unlimited selected chips', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // Seed existing notes at this event with GG16 (3 times), S5 (2 times), and SC1 (1 time)
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('n1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        severity: const Value('general'),
        notes: const Value('Note 1'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<GG16>'])),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('n2'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('2056A'),
        severity: const Value('general'),
        notes: const Value('Note 2'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<GG16>', '<S5>'])),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('n3'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('217A'),
        severity: const Value('general'),
        notes: const Value('Note 3'),
        refereeName: const Value('Ref A'),
        deviceId: const Value('d1'),
        ruleCodesJson: Value(jsonEncode(['<GG16>', '<S5>'])),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Title should be "Most Common Rule Violations"
    expect(find.text('Most Common Rule Violations'), findsOneWidget);
    expect(find.text('Rule Violations'), findsNothing);

    // 0 selected on tall screen -> maximum 6 unselected chips total, no scrolling needed
    expect(find.byType(FilterChip), findsNWidgets(6));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.descendant(
          of: find.byType(AddIncidentSheet),
          matching: find.byType(SingleChildScrollView),
        ),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(scrollable.position.maxScrollExtent, equals(0.0));
    expect(find.widgetWithText(FilterChip, "<GG16> You can't force an opponent into a penalty"), findsOneWidget);
    expect(find.widgetWithText(FilterChip, "<S5> Wear safety glasses"), findsOneWidget);

    // Verify "Show More Rules" button is present below the chips
    expect(find.widgetWithText(OutlinedButton, 'Show More Rules'), findsOneWidget);

    // Tap on GG16 filter chip directly (1 selected)
    await tester.tap(find.widgetWithText(FilterChip, "<GG16> You can't force an opponent into a penalty"));
    await tester.pumpAndSettle();

    // Now 1 selected + 5 unselected = 6 chips total
    expect(find.byType(FilterChip), findsNWidgets(6));

    // Tap on S5 filter chip directly (2 selected)
    await tester.tap(find.widgetWithText(FilterChip, "<S5> Wear safety glasses"));
    await tester.pumpAndSettle();

    // Now 2 selected + 4 unselected = 6 chips total
    expect(find.byType(FilterChip), findsNWidgets(6));

    // Open "Show More Rules" and select 5 more rules (total 7 selected, > max 6)
    await tester.tap(find.widgetWithText(OutlinedButton, 'Show More Rules'));
    await tester.pumpAndSettle();

    final searchInput = find.widgetWithText(TextField, 'Search by rule code (SG1, GG2...) or summary...');
    for (final code in ['SG1', 'SG2', 'SG3', 'GG1', 'GG2']) {
      await tester.enterText(searchInput, code);
      await tester.pumpAndSettle();
      await tester.tap(find.text('<$code>'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.widgetWithText(ElevatedButton, 'Done (7)'));
    await tester.pumpAndSettle();

    // When 7 are selected (which is > 6), all 7 selected chips are visible (no limit), and 0 unselected chips
    expect(find.byType(FilterChip), findsNWidgets(7));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  test('computeOptimalRuleChipCount respects max, min, and wrap height bounds', () {
    // 10 uniform chips: 2 per row at width 320 (150 + 6 + 150 = 306 <= 320), each 40px tall
    // Row heights with runSpacing=6:
    // 1-2 chips -> 1 row = 40
    // 3-4 chips -> 2 rows = 86
    // 5-6 chips -> 3 rows = 132
    // 7-8 chips -> 4 rows = 178
    // 9-10 chips -> 5 rows = 224
    final chips = List.generate(10, (_) => const Size(150, 40));

    expect(computeRuleChipsWrapHeight(chips, 2, maxWidth: 320), equals(40.0));
    expect(computeRuleChipsWrapHeight(chips, 4, maxWidth: 320), equals(86.0));
    expect(computeRuleChipsWrapHeight(chips, 10, maxWidth: 320), equals(224.0));

    // Plenty of space -> max 10
    expect(
      computeOptimalRuleChipCount(
        chipSizes: chips,
        maxWidth: 320,
        availableWrapHeight: 300,
        minCount: 2,
        maxCount: 10,
      ),
      equals(10),
    );

    // Space for 3 rows (132px) -> 6 chips
    expect(
      computeOptimalRuleChipCount(
        chipSizes: chips,
        maxWidth: 320,
        availableWrapHeight: 140,
        minCount: 2,
        maxCount: 10,
      ),
      equals(6),
    );

    // Space for 2 rows (86px) -> 4 chips
    expect(
      computeOptimalRuleChipCount(
        chipSizes: chips,
        maxWidth: 320,
        availableWrapHeight: 90,
        minCount: 2,
        maxCount: 10,
      ),
      equals(4),
    );

    // Zero or negative space -> still clamps to min 2
    expect(
      computeOptimalRuleChipCount(
        chipSizes: chips,
        maxWidth: 320,
        availableWrapHeight: -50,
        minCount: 2,
        maxCount: 10,
      ),
      equals(2),
    );
  });

  testWidgets('AddIncidentSheet adapts Most Common Rule Violations count between 2 and 6 to avoid scrolling', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Tall screen: shows max 6 chips without needing to scroll
    tester.view.physicalSize = const Size(420, 1500);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Most Common Rule Violations'), findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(6));
    ScrollableState sheetScrollable() => tester.state<ScrollableState>(
          find.descendant(
            of: find.descendant(
              of: find.byType(AddIncidentSheet),
              matching: find.byType(SingleChildScrollView),
            ),
            matching: find.byType(Scrollable),
          ).first,
        );
    expect(sheetScrollable().position.maxScrollExtent, equals(0.0));

    // Measure exact sheet height with all 6 chips vs a shorter height where only some chips fit
    final tallHeightWithMax =
        tester.getBottomLeft(find.byKey(const ValueKey('save_note_button'))).dy + 16.0;

    // 2. Medium screen: 80px shorter than needed for 6 chips -> reduces count strictly between 2 and 6 with no scroll!
    final mediumHeight = (tallHeightWithMax - 80).clamp(720.0, 1400.0);
    tester.view.physicalSize = Size(420, mediumHeight);
    await tester.pumpAndSettle();

    final mediumChipCount = tester.widgetList<FilterChip>(find.byType(FilterChip)).length;
    expect(mediumChipCount, greaterThan(2));
    expect(mediumChipCount, lessThan(6));
    expect(sheetScrollable().position.maxScrollExtent, equals(0.0));

    // 3. Very short screen: even 2 chips require scrolling -> clamps to minimum of 2 chips
    tester.view.physicalSize = const Size(420, 500);
    await tester.pumpAndSettle();

    expect(find.byType(FilterChip), findsNWidgets(2));
    expect(sheetScrollable().position.maxScrollExtent, greaterThan(0.0));

    // 4. Resize back to tall screen: grows back to max 6 chips without scrolling
    tester.view.physicalSize = const Size(420, 1500);
    await tester.pumpAndSettle();

    expect(find.byType(FilterChip), findsNWidgets(6));
    expect(sheetScrollable().position.maxScrollExtent, equals(0.0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Edit Note sheet shows Most Common Rule Violations and adapts count while preserving selected rules', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now().millisecondsSinceEpoch;
    final existingNote = IncidentNote(
      id: 'edit-note-rules',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q 12',
      ruleCodesJson: jsonEncode(['<SG1>', '<GG2>', '<S1>']),
      severity: 'minor',
      notes: 'Existing note',
      refereeName: 'Ref A',
      deviceId: 'd1',
      createdAt: now,
      updatedAt: now,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 1,
      isSynced: false,
    );

    // Tall screen: 3 selected + 3 unselected = 6 chips
    tester.view.physicalSize = const Size(800, 1400);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AddIncidentSheet(existingNote: existingNote),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Note'), findsOneWidget);
    expect(find.text('Most Common Rule Violations'), findsOneWidget);
    expect(find.text('Rule Violations'), findsNothing);
    expect(find.byType(FilterChip), findsNWidgets(6));

    // Short screen: reduces unselected chips to 0, but preserves all 3 existing selected rules
    tester.view.physicalSize = const Size(800, 500);
    await tester.pumpAndSettle();

    expect(find.byType(FilterChip), findsNWidgets(3));
    expect(find.widgetWithText(FilterChip, '<SG1> Starting a Match'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, "<GG2> A Team's Robot should attend every Match"), findsOneWidget);
    expect(find.widgetWithText(FilterChip, '<S1> Be safe out there'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  test('computeRuleChipVerticalSpacing compensates for mobile tap-target padding while keeping desktop and 200% scale spacing', () {
    final mobileSpacing = computeRuleChipVerticalSpacing(
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textScaler: TextScaler.noScaling,
    );
    expect(mobileSpacing.runSpacing, equals(0.0));
    expect(mobileSpacing.headerToChipsSpacing, lessThan(8.0));
    expect(mobileSpacing.chipsToButtonSpacing, equals(0.0));

    final desktopSpacing = computeRuleChipVerticalSpacing(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textScaler: TextScaler.noScaling,
    );
    expect(desktopSpacing.runSpacing, equals(6.0));
    expect(desktopSpacing.headerToChipsSpacing, equals(8.0));
    expect(desktopSpacing.chipsToButtonSpacing, equals(10.0));

    final largeTextMobileSpacing = computeRuleChipVerticalSpacing(
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textScaler: const TextScaler.linear(2.0),
    );
    expect(largeTextMobileSpacing.runSpacing, equals(6.0));
    expect(largeTextMobileSpacing.headerToChipsSpacing, equals(8.0));
    expect(largeTextMobileSpacing.chipsToButtonSpacing, equals(10.0));
  });

  testWidgets('AddIncidentSheet reduces rule pill vertical spacing on mobile while preserving tap targets, desktop, and 200% scale spacing', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Widget buildSheet({
      required TargetPlatform platform,
      double textScale = 1.0,
      IncidentNote? existingNote,
    }) {
      return ProviderScope(
        key: ValueKey('rule_spacing_${platform.name}_${textScale}_${existingNote?.id ?? 'new'}'),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true, platform: platform),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: AddIncidentSheet(existingNote: existingNote),
          ),
        ),
      );
    }

    Wrap findRuleChipsWrap() {
      final firstChip = find.byType(FilterChip).first;
      return tester.widget<Wrap>(
        find.ancestor(of: firstChip, matching: find.byType(Wrap)).first,
      );
    }

    // 1. Android (padded tap targets) at 1.0x text scale - New Note
    await tester.pumpWidget(buildSheet(platform: TargetPlatform.android));
    await tester.pumpAndSettle();

    expect(findRuleChipsWrap().runSpacing, equals(0.0));

    final chipRects = tester
        .widgetList<FilterChip>(find.byType(FilterChip))
        .map((chip) => tester.getRect(find.byWidget(chip)))
        .toList();
    expect(chipRects.length, greaterThanOrEqualTo(2));

    // Group chip rects by row and verify consecutive rows do not overlap vertically.
    final rows = <List<Rect>>[];
    for (final rect in chipRects) {
      final existingRow = rows.where((r) => (r.first.top - rect.top).abs() < 1.0);
      if (existingRow.isNotEmpty) {
        existingRow.first.add(rect);
      } else {
        rows.add([rect]);
      }
    }
    rows.sort((a, b) => a.first.top.compareTo(b.first.top));
    expect(rows.length, greaterThanOrEqualTo(2));
    for (int i = 0; i < rows.length - 1; i++) {
      final prevBottom = rows[i].map((r) => r.bottom).reduce((a, b) => a > b ? a : b);
      final nextTop = rows[i + 1].map((r) => r.top).reduce((a, b) => a < b ? a : b);
      expect(nextTop, greaterThanOrEqualTo(prevBottom - 0.01));
    }

    final semanticsHandle = tester.ensureSemantics();
    try {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    } finally {
      semanticsHandle.dispose();
    }

    // 2. Android (padded tap targets) at 1.0x text scale - Edit Note
    final now = DateTime.now().millisecondsSinceEpoch;
    final existingNote = IncidentNote(
      id: 'edit-note-spacing',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '1114A',
      matchId: 'Q 12',
      ruleCodesJson: jsonEncode(['<SG1>']),
      severity: 'minor',
      notes: 'Existing note',
      refereeName: 'Ref A',
      deviceId: 'd1',
      createdAt: now,
      updatedAt: now,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 1,
      isSynced: false,
    );
    await tester.pumpWidget(
      buildSheet(platform: TargetPlatform.android, existingNote: existingNote),
    );
    await tester.pumpAndSettle();

    expect(findRuleChipsWrap().runSpacing, equals(0.0));

    // 3. Windows (shrinkWrap tap targets) at 1.0x text scale retains full spacing
    await tester.pumpWidget(buildSheet(platform: TargetPlatform.windows));
    await tester.pumpAndSettle();

    expect(findRuleChipsWrap().runSpacing, equals(6.0));

    // 4. Android at 2.0x text scale restores full spacing without overflow
    await tester.pumpWidget(
      buildSheet(platform: TargetPlatform.android, textScale: 2.0),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(findRuleChipsWrap().runSpacing, equals(6.0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen renders alliance labels and team pills', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify RED and BLUE labels are rendered
    expect(find.text('RED'), findsOneWidget);
    expect(find.text('BLUE'), findsOneWidget);

    // Verify team pills
    expect(find.text('1114A'), findsOneWidget);
    expect(find.text('2056A'), findsOneWidget);
    expect(find.text('217A'), findsOneWidget);
    expect(find.text('148A'), findsOneWidget);

    // Verify no edit note icon in match schedule
    expect(find.byIcon(Icons.edit_note), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen renders field name at top right and date/time at bottom right', (WidgetTester tester) async {
    const isoScheduled = '2026-11-21T14:30:00Z';
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m_datetime'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Q15'),
        field: const Value('Technology Field'),
        scheduledTime: const Value(isoScheduled),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final expectedSchedule = formatMatchScheduleDateTime(isoScheduled);
    final matchCard = find.ancestor(
      of: find.text('Q 15'),
      matching: find.byType(Card),
    );
    expect(matchCard, findsOneWidget);

    final fieldFinder = find.descendant(of: matchCard, matching: find.text('Technology Field'));
    final dateFinder = find.descendant(of: matchCard, matching: find.text(expectedSchedule.date!));
    final pipeFinder = find.descendant(of: matchCard, matching: find.text('|'));
    final timeFinder = find.descendant(of: matchCard, matching: find.text(expectedSchedule.time!));

    expect(fieldFinder, findsOneWidget);
    expect(dateFinder, findsOneWidget);
    expect(pipeFinder, findsOneWidget);
    expect(timeFinder, findsOneWidget);

    // Verify vertical order: field (top right) above inline "date | time" (bottom right)
    final fieldRect = tester.getRect(fieldFinder);
    final dateRect = tester.getRect(dateFinder);
    final pipeRect = tester.getRect(pipeFinder);
    final timeRect = tester.getRect(timeFinder);

    expect(fieldRect.bottom < dateRect.top, isTrue, reason: 'Field name should be at the top right above date/time');
    expect((dateRect.center.dy - timeRect.center.dy).abs(), lessThanOrEqualTo(2.0), reason: 'Date and time should be on the same horizontal line');
    expect(dateRect.right < pipeRect.left, isTrue, reason: 'Date should appear left of the separator');
    expect(pipeRect.right < timeRect.left, isTrue, reason: 'Time should appear right of the separator');

    // Verify compact gap between match number and alliances
    final matchBottom = tester.getBottomLeft(find.text('Q 15')).dy;
    final redTop = tester.getTopLeft(find.text('RED').last).dy;
    expect(redTop - matchBottom, lessThanOrEqualTo(12.0), reason: 'Gap between match number and alliances should be compact');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen renders chevron between field name and inline date/time aligned right', (WidgetTester tester) async {
    const isoScheduled = '2026-11-21T14:30:00Z';
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m_chevron'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Q16'),
        field: const Value('Technology Field'),
        scheduledTime: const Value(isoScheduled),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final expectedSchedule = formatMatchScheduleDateTime(isoScheduled);
    final colorScheme = Theme.of(tester.element(find.byType(MatchScheduleScreen))).colorScheme;
    final matchCard = find.ancestor(
      of: find.text('Q 16'),
      matching: find.byType(Card),
    );
    expect(matchCard, findsOneWidget);

    final chevronFinder = find.descendant(
      of: matchCard,
      matching: find.byIcon(Icons.chevron_right),
    );
    expect(chevronFinder, findsOneWidget);

    final chevronIcon = tester.widget<Icon>(chevronFinder);
    expect(chevronIcon.size, isNull);
    expect(chevronIcon.color, equals(colorScheme.onSurfaceVariant));

    final excludeSemanticsFinder = find.ancestor(
      of: chevronFinder,
      matching: find.byType(ExcludeSemantics),
    );
    expect(excludeSemanticsFinder, findsWidgets);

    final fieldTextFinder = find.descendant(of: matchCard, matching: find.text('Technology Field'));
    final fieldBadgeFinder = find.ancestor(of: fieldTextFinder, matching: find.byType(Container)).first;
    final dateFinder = find.descendant(of: matchCard, matching: find.text(expectedSchedule.date!));
    final timeFinder = find.descendant(of: matchCard, matching: find.text(expectedSchedule.time!));

    final fieldBadgeRect = tester.getRect(fieldBadgeFinder);
    final chevronRect = tester.getRect(chevronFinder);
    final dateRect = tester.getRect(dateFinder);
    final timeRect = tester.getRect(timeFinder);

    expect(fieldBadgeRect.bottom, lessThanOrEqualTo(chevronRect.top));
    expect(chevronRect.bottom, lessThanOrEqualTo(dateRect.top));

    expect((fieldBadgeRect.right - chevronRect.right).abs(), lessThanOrEqualTo(1.0));
    expect((timeRect.right - chevronRect.right).abs(), lessThanOrEqualTo(1.0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen empty state Check for Schedule button fetches newly generated matches', (WidgetTester tester) async {
    await testDb.clearTournamentData('RE-V5RC-26-4487');

    final mockHttpClient = MockClient((request) async {
      if (request.url.path == '/api/vexevents/events') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 4487,
                'sku': 'RE-V5RC-26-4487',
                'name': 'Regional Championship',
                'program': {'code': 'V5RC'},
                'divisions': [
                  {'id': 1, 'name': 'Default Division'}
                ]
              }
            ]
          }),
          200,
        );
      } else if (request.url.path.contains('/matches')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 9001,
                'name': 'Q1',
                'field': 'Field 2',
                'alliances': [
                  {
                    'color': 'red',
                    'teams': [
                      {'team': {'name': '1114A'}}
                    ]
                  },
                  {
                    'color': 'blue',
                    'teams': [
                      {'team': {'name': '2056A'}}
                    ]
                  }
                ]
              }
            ],
            'meta': {'last_page': 1}
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
          vexEventsClientProvider.overrideWithValue(
            VexEventsClient(
              client: mockHttpClient,
              serverUrl: 'http://127.0.0.1:8080',
            ),
          ),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No match schedule has been loaded yet.'), findsOneWidget);
    expect(find.text('Check for Schedule'), findsOneWidget);

    await tester.tap(find.text('Check for Schedule'));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(find.text('Q 1'), findsOneWidget);
    expect(find.text('Field 2'), findsOneWidget);
    expect(find.text('No match schedule has been loaded yet.'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('EventWorkspaceScreen auto-fetches newly generated schedule when opening event with zero matches', (WidgetTester tester) async {
    await testDb.clearTournamentData('RE-V5RC-26-4487');
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: 'RE-V5RC-26-4487',
        name: 'Pre-Schedule Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-10-24T08:00:00Z',
        endDate: '2026-10-25T17:00:00Z',
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    final mockHttpClient = MockClient((request) async {
      if (request.url.path == '/api/vexevents/events') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 4487,
                'sku': 'RE-V5RC-26-4487',
                'name': 'Pre-Schedule Event',
                'program': {'code': 'V5RC'},
                'divisions': [
                  {'id': 1, 'name': 'Default Division'}
                ]
              }
            ]
          }),
          200,
        );
      } else if (request.url.path.contains('/teams')) {
        return http.Response(
          jsonEncode({
            'data': [
              {'number': '1114A', 'team_name': 'Simbotics'}
            ],
            'meta': {'last_page': 1}
          }),
          200,
        );
      } else if (request.url.path.contains('/matches')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 9002,
                'name': 'Q2',
                'field': 'Main Field',
                'alliances': [
                  {
                    'color': 'red',
                    'teams': [
                      {'team': {'name': '1114A'}}
                    ]
                  },
                  {
                    'color': 'blue',
                    'teams': [
                      {'team': {'name': '2056A'}}
                    ]
                  }
                ]
              }
            ],
            'meta': {'last_page': 1}
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'data': []}), 200);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
          vexEventsClientProvider.overrideWithValue(
            VexEventsClient(
              client: mockHttpClient,
              serverUrl: 'http://127.0.0.1:8080',
            ),
          ),
        ],
        child: const MaterialApp(
          home: EventWorkspaceScreen(),
        ),
      ),
    );

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(find.text('Q 2'), findsOneWidget);
    expect(find.text('Main Field'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('MatchScheduleScreen shows old schedule match with greyed out header "Q 1 (Old schedule)" when teams change after notes were attached', (WidgetTester tester) async {
    await testDb.clearTournamentData('RE-V5RC-26-4487');

    // Seed Q1 and Q2
    await testDb.upsertMatches([
      MatchesCompanion(
        matchId: const Value('101'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Qualification 1'),
        field: const Value('Field 1'),
        scheduledTime: const Value('09:00 AM'),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
      MatchesCompanion(
        matchId: const Value('102'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Qualification 2'),
        field: const Value('Field 2'),
        scheduledTime: const Value('09:05 AM'),
        redTeamsJson: Value(jsonEncode(['3333C', '4444D'])),
        blueTeamsJson: Value(jsonEncode(['5555E', '6666F'])),
      ),
    ]);

    // Add a note to Q1
    final now = DateTime.now().millisecondsSinceEpoch;
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-q1-old'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 1'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        severity: const Value('minor'),
        notes: const Value('Note on original Q1 schedule'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    final mockHttpClient = MockClient((request) async {
      if (request.url.path == '/api/vexevents/events') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 4487,
                'sku': 'RE-V5RC-26-4487',
                'name': 'Regional Championship',
                'program': {'code': 'V5RC'},
                'divisions': [
                  {'id': 1, 'name': 'Default Division'}
                ]
              }
            ]
          }),
          200,
        );
      } else if (request.url.path.contains('/matches')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 201,
                'name': 'Q1',
                'field': 'Field 1',
                'scheduled': '09:00 AM',
                'alliances': [
                  {
                    'color': 'red',
                    'teams': [
                      {'team': {'name': '1114A'}},
                      {'team': {'name': '9999Z'}},
                    ]
                  },
                  {
                    'color': 'blue',
                    'teams': [
                      {'team': {'name': '217A'}},
                      {'team': {'name': '148A'}},
                    ]
                  }
                ]
              },
              {
                'id': 202,
                'name': 'Q2',
                'field': 'Field 2',
                'scheduled': '09:05 AM',
                'alliances': [
                  {
                    'color': 'red',
                    'teams': [
                      {'team': {'name': '7777G'}},
                      {'team': {'name': '4444D'}},
                    ]
                  },
                  {
                    'color': 'blue',
                    'teams': [
                      {'team': {'name': '5555E'}},
                      {'team': {'name': '6666F'}},
                    ]
                  }
                ]
              }
            ],
            'meta': {'last_page': 1}
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
          vexEventsClientProvider.overrideWithValue(
            VexEventsClient(
              client: mockHttpClient,
              serverUrl: 'http://127.0.0.1:8080',
            ),
          ),
        ],
        child: const MaterialApp(
          home: MatchScheduleScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Q 1'), findsOneWidget);
    expect(find.text('Q 1 (Old schedule)'), findsNothing);
    expect(find.text('Q 2'), findsOneWidget);

    // Tap Refresh button in AppBar
    await tester.tap(find.byTooltip('Refresh Matches'));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    // Old Q1 with notes should remain as "Q 1 (Old schedule)" with greyed out header,
    // new Q1 should show as "Q 1", and Q2 (no notes) should be updated in-place without duplication.
    final oldQ1Finder = find.text('Q 1 (Old schedule)');
    final newQ1Finder = find.text('Q 1');
    final q2Finder = find.text('Q 2');

    expect(oldQ1Finder, findsOneWidget);
    expect(newQ1Finder, findsOneWidget);
    expect(q2Finder, findsOneWidget);
    expect(find.text('Q 2 (Old schedule)'), findsNothing);

    final oldQ1Text = tester.widget<Text>(oldQ1Finder);
    final newQ1Text = tester.widget<Text>(newQ1Finder);
    expect(
      oldQ1Text.style?.color,
      equals(Theme.of(tester.element(oldQ1Finder)).colorScheme.onSurfaceVariant),
    );
    expect(newQ1Text.style?.color, isNull);

    // Both old team (2056A) and new team (9999Z) for Q1 are visible, while Q2's old team (3333C) was replaced by 7777G
    expect(find.text('2056A'), findsOneWidget);
    expect(find.text('9999Z'), findsOneWidget);
    expect(find.text('3333C'), findsNothing);
    expect(find.text('7777G'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AddIncidentSheet shows inline team validation warning inside modal bottom sheet and clears on typing', (WidgetTester tester) async {
    final semanticsHandle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const AddIncidentSheet(),
                    );
                  },
                  child: const Text('Open Note Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Note Sheet'));
      await tester.pumpAndSettle();

      final saveButton = find.text('Save Note');
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      // Tap Save Note with empty team number
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // Warning renders inline inside the sheet (not as a SnackBar behind the modal)
      expect(find.byType(SnackBar), findsNothing);
      final errorBanner = find.descendant(
        of: find.byType(AddIncidentSheet),
        matching: find.byKey(const ValueKey('team_validation_error')),
      );
      expect(errorBanner, findsOneWidget);
      expect(find.text('Please enter a team number'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Please enter a team number')).getSemanticsData().flagsCollection.isLiveRegion,
        isTrue,
      );
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect(await (testDb.select(testDb.incidentNotes)).get(), isEmpty);

      // Typing a team number clears the warning immediately without losing focus/text
      final teamField = find.widgetWithText(TextField, 'Team Number *');
      await tester.ensureVisible(teamField);
      await tester.enterText(teamField, '1114A');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_validation_error')), findsNothing);
      expect(find.widgetWithText(TextField, '1114A'), findsOneWidget);

      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byType(AddIncidentSheet), findsNothing);
      final notes = await (testDb.select(testDb.incidentNotes)).get();
      expect(notes.length, equals(1));
      expect(notes.first.teamNumber, equals('1114A'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    } finally {
      semanticsHandle.dispose();
    }
  });

  testWidgets('AddIncidentSheet Cancel button closes new note sheet without saving', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => const AddIncidentSheet(),
                  );
                },
                child: const Text('Open Note Sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Note Sheet'));
    await tester.pumpAndSettle();

    expect(find.text('Save Note'), findsOneWidget);
    final teamField = find.widgetWithText(TextField, 'Team Number *');
    await tester.ensureVisible(teamField);
    await tester.enterText(teamField, '1114A');
    await tester.pumpAndSettle();

    final cancelButton = find.byKey(const ValueKey('cancel_note_button'));
    await tester.ensureVisible(cancelButton);
    await tester.pumpAndSettle();
    await tester.tap(cancelButton);
    await tester.pumpAndSettle();

    expect(find.byType(AddIncidentSheet), findsNothing);
    expect(await (testDb.select(testDb.incidentNotes)).get(), isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AddIncidentSheet clears inline team validation warning when selecting a match team chip', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => const AddIncidentSheet(initialMatch: 'Q12'),
                  );
                },
                child: const Text('Open Note Sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Note Sheet'));
    await tester.pumpAndSettle();

    final saveButton = find.text('Save Note');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('team_validation_error')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    final chip = find.widgetWithText(ChoiceChip, '1114A');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('team_validation_error')), findsNothing);
    expect(find.widgetWithText(TextField, '1114A'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  test('rankMostCommonRules uses season/program defaults and prioritizes event frequency without duplicates', () {
    final v5rc26 = getGameRuleset('V5RC', '2026-2027');
    final v5Ranked = rankMostCommonRules(ruleset: v5rc26);
    expect(
      v5Ranked.take(6).map((r) => r.cleanCode).toList(),
      equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']),
    );

    final viqrc26 = getGameRuleset('VIQRC', '2026-2027');
    final iqRanked = rankMostCommonRules(ruleset: viqrc26);
    expect(
      iqRanked.take(6).map((r) => r.cleanCode).toList(),
      equals(['GG11', 'SG6', 'SG7', 'GG4', 'GG12', 'SG4']),
    );

    final v5rc25 = getGameRuleset('V5RC', '2025-2026');
    final v5OldRanked = rankMostCommonRules(ruleset: v5rc25);
    expect(
      v5OldRanked.take(kFallbackDefaultCommonRuleCodes.length).map((r) => r.cleanCode).toList(),
      equals(kFallbackDefaultCommonRuleCodes),
    );

    // Event frequency overrides defaults and deduplicates rules present in both
    final eventRanked = rankMostCommonRules(
      ruleset: v5rc26,
      eventRuleCounts: {'R1': 5, 'SG11': 3, 'G1': 1},
    );
    expect(
      eventRanked.take(8).map((r) => r.cleanCode).toList(),
      equals(['R1', 'SG11', 'G1', 'SG10', 'SG9', 'SG13', 'GG17', 'GG16']),
    );
    expect(eventRanked.map((r) => r.cleanCode).toSet().length, equals(eventRanked.length));
  });

  testWidgets('AddIncidentSheet shows per-season and per-program default most common rule violations', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    List<String> chipLabels() {
      return tester
          .widgetList<FilterChip>(find.byType(FilterChip))
          .map((chip) => ((chip.label as Text).data ?? '').trim())
          .toList();
    }

    // 1. V5RC 2026-2027 (RE-V5RC-26-4487)
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AddIncidentSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final v5Labels = chipLabels();
    expect(v5Labels.length, equals(6));
    expect(
      v5Labels.map((l) => l.split(' ').first).toList(),
      equals(['<SG10>', '<SG9>', '<SG11>', '<SG13>', '<GG17>', '<GG16>']),
    );

    // 2. VIQRC 2026-2027 (RE-VIQRC-26-1234)
    await prefs.setString('current_sku', 'RE-VIQRC-26-1234');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AddIncidentSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final iqLabels = chipLabels();
    expect(iqLabels.length, equals(6));
    expect(
      iqLabels.map((l) => l.split(' ').first).toList(),
      equals(['<GG11>', '<SG6>', '<SG7>', '<GG4>', '<GG12>', '<SG4>']),
    );

    // 3. V5RC 2025-2026 (fallback defaults)
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: 'RE-V5RC-25-9999',
        name: '2025-2026 Test Event',
        program: 'V5RC',
        season: '2025-2026',
        startDate: '2025-10-01T08:00:00Z',
        endDate: '2025-10-02T17:00:00Z',
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await prefs.setString('current_sku', 'RE-V5RC-25-9999');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AddIncidentSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final v5OldLabels = chipLabels();
    expect(v5OldLabels.length, equals(6));
    expect(
      v5OldLabels.map((l) => l.split(' ').first).toList(),
      equals(['<SG1>', '<SG2>', '<GG2>', '<GG14>', '<G1>', '<S1>']),
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  group('Team/match mismatch warning dialog (Issue #271)', () {
    testWidgets('warns when saving a new note for a team not in the selected match and supports Go Back and Save Anyway', (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const AddIncidentSheet(),
                    );
                  },
                  child: const Text('Open Note Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Note Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '9999Z');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'Q 12');
      await tester.pumpAndSettle();

      // Match teams quick-pick chips should update live while typing the match
      expect(find.text('Teams in match:'), findsOneWidget);
      expect(find.text('1114A'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Describe details, warnings given, or match conditions...'),
        'Observed from adjacent field',
      );
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // Warning dialog appears with team, match, and assigned teams
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);
      expect(find.text('Team Not in Match'), findsOneWidget);
      expect(find.text('Team 9999Z is not listed in Q 12.'), findsOneWidget);
      expect(find.text('Teams in Q 12: 1114A, 2056A, 148A, 217A'), findsOneWidget);
      expect(find.text('Do you still want to save this note?'), findsOneWidget);

      // Go Back keeps the sheet open with entered values intact and saves nothing
      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_cancel_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect(find.widgetWithText(TextField, '9999Z'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Q 12'), findsOneWidget);
      expect(await testDb.select(testDb.incidentNotes).get(), isEmpty);

      // Tap Save again and choose Save Anyway
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_confirm_button')));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 1);
      expect(notes.first.teamNumber, '9999Z');
      expect(notes.first.matchId, 'Q 12');
      expect(notes.first.notes, 'Observed from adjacent field');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('saves immediately without warning for valid team/match, unscheduled match, or empty match', (WidgetTester tester) async {
      Future<void> openSheet() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseProvider.overrideWithValue(testDb),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => const AddIncidentSheet(),
                      );
                    },
                    child: const Text('Open Note Sheet'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Note Sheet'));
        await tester.pumpAndSettle();
      }

      // 1. Valid team/match using full name ("Qualification 12")
      await openSheet();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '1114A');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'Qualification 12');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('save_note_button')));
      await tester.tap(find.byKey(const ValueKey('save_note_button')));
      await tester.runAsync(() async => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      // 2. Unscheduled match ("F 1-1")
      await openSheet();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '9999Z');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'F 1-1');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('save_note_button')));
      await tester.tap(find.byKey(const ValueKey('save_note_button')));
      await tester.runAsync(() async => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      // 3. Empty match
      await openSheet();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '9999Z');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('save_note_button')));
      await tester.tap(find.byKey(const ValueKey('save_note_button')));
      await tester.runAsync(() async => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 3);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('warns when editing an existing note to an invalid team/match combo', (WidgetTester tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final existingNote = IncidentNote(
        id: 'edit-mismatch-1',
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1114A',
        matchId: 'Q 12',
        ruleCodesJson: jsonEncode(['<SG1>']),
        severity: 'minor',
        notes: 'Original note',
        refereeName: 'Head Referee Jane',
        deviceId: 'test-device-uuid',
        createdAt: now,
        updatedAt: now,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: true,
      );
      await testDb.into(testDb.incidentNotes).insert(existingNote);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => AddIncidentSheet(existingNote: existingNote),
                    );
                  },
                  child: const Text('Open Edit Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Edit Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, '1114A'), '9999Z');
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);

      // Go Back leaves DB unchanged
      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_cancel_button')));
      await tester.pumpAndSettle();

      var noteInDb = await (testDb.select(testDb.incidentNotes)..where((t) => t.id.equals('edit-mismatch-1'))).getSingle();
      expect(noteInDb.teamNumber, '1114A');

      // Save Anyway updates the note
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_confirm_button')));
      await tester.runAsync(() async => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      noteInDb = await (testDb.select(testDb.incidentNotes)..where((t) => t.id.equals('edit-mismatch-1'))).getSingle();
      expect(noteInDb.teamNumber, '9999Z');
      expect(noteInDb.matchId, 'Q 12');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('handles multi-division Q 12 by allowing Division 2 teams and omitting single-match teams line on mismatch', (WidgetTester tester) async {
      await testDb.into(testDb.matches).insert(
        MatchesCompanion(
          matchId: const Value('m_div2_q12'),
          divisionId: const Value(2),
          sku: const Value('RE-V5RC-26-4487'),
          name: const Value('Q12'),
          field: const Value('Field 2'),
          scheduledTime: const Value('09:30 AM'),
          redTeamsJson: Value(jsonEncode(['5000A', '6000B'])),
          blueTeamsJson: Value(jsonEncode(['7000C', '8000D'])),
        ),
      );

      Future<void> openSheet() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseProvider.overrideWithValue(testDb),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => const AddIncidentSheet(),
                      );
                    },
                    child: const Text('Open Note Sheet'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Note Sheet'));
        await tester.pumpAndSettle();
      }

      // Team in Division 2 Q 12 saves without warning
      await openSheet();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '6000B');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'Q 12');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('save_note_button')));
      await tester.tap(find.byKey(const ValueKey('save_note_button')));
      await tester.runAsync(() async => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsNothing);
      expect(find.byType(AddIncidentSheet), findsNothing);

      // Team in neither division shows warning without the single-match "Teams in Q 12:" line
      await openSheet();
      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '9999Z');
      await tester.enterText(find.widgetWithText(TextField, 'Match (Optional)'), 'Q 12');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('save_note_button')));
      await tester.tap(find.byKey(const ValueKey('save_note_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);
      expect(find.text('Team 9999Z is not listed in Q 12.'), findsOneWidget);
      expect(find.textContaining('Teams in Q 12:'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('team_match_mismatch_cancel_button')));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('AddIncidentSheet rule violation requirement for Minor/Major', () {
    Future<void> openSheet(WidgetTester tester, {IncidentNote? existingNote}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => AddIncidentSheet(existingNote: existingNote),
                    );
                  },
                  child: const Text('Open Note Sheet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Note Sheet'));
      await tester.pumpAndSettle();
    }

    testWidgets('Minor note without a rule shows Required badge and inline liveRegion error, clears on chip tap, and saves', (WidgetTester tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await openSheet(tester);

        // General does not require a rule
        expect(find.byKey(const ValueKey('rule_violations_required_badge')), findsNothing);

        await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '1114A');
        await tester.tap(find.text('Minor'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('rule_violations_required_badge')), findsOneWidget);
        expect(find.text('Required'), findsOneWidget);

        final saveButton = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        final errorBanner = find.descendant(
          of: find.byType(AddIncidentSheet),
          matching: find.byKey(const ValueKey('rule_validation_error')),
        );
        expect(errorBanner, findsOneWidget);
        expect(
          find.text('Please select at least one rule violation for a Minor or Major note'),
          findsOneWidget,
        );
        expect(
          tester
              .getSemantics(find.text('Please select at least one rule violation for a Minor or Major note'))
              .getSemanticsData()
              .flagsCollection
              .isLiveRegion,
          isTrue,
        );
        expect(find.byType(AddIncidentSheet), findsOneWidget);
        expect(await testDb.select(testDb.incidentNotes).get(), isEmpty);

        // Selecting a common rule chip clears the inline validation error
        final firstChip = find.byType(FilterChip).first;
        await tester.ensureVisible(firstChip);
        await tester.tap(firstChip);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('rule_validation_error')), findsNothing);

        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(find.byType(AddIncidentSheet), findsNothing);
        final notes = await testDb.select(testDb.incidentNotes).get();
        expect(notes.length, 1);
        expect(notes.first.severity, 'minor');
        expect((jsonDecode(notes.first.ruleCodesJson) as List), isNotEmpty);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('Major note without a rule is blocked until a rule is chosen via Show More Rules', (WidgetTester tester) async {
      await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '2056A');
      await tester.tap(find.text('Major'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('rule_violations_required_badge')), findsOneWidget);

      final saveButton = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
      expect(await testDb.select(testDb.incidentNotes).get(), isEmpty);

      final showMoreRules = find.widgetWithText(OutlinedButton, 'Show More Rules');
      await tester.ensureVisible(showMoreRules);
      await tester.tap(showMoreRules);
      await tester.pumpAndSettle();

      final firstRuleTile = find.descendant(
        of: find.byType(RuleSelectionSheet),
        matching: find.text('<SG1>'),
      );
      await tester.tap(firstRuleTile);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Done (1)'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('rule_validation_error')), findsNothing);

      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byType(AddIncidentSheet), findsNothing);
      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 1);
      expect(notes.first.severity, 'major');
      expect((jsonDecode(notes.first.ruleCodesJson) as List), isNotEmpty);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('switching from Minor/Major to General, Inspection, or Disabled clears error and allows saving without rules', (WidgetTester tester) async {
      for (final targetLabel in ['General', 'Inspection', 'Disabled']) {
        await testDb.delete(testDb.incidentNotes).go();
        await openSheet(tester);

        await tester.enterText(find.widgetWithText(TextField, 'Team Number *'), '148A');
        await tester.tap(find.text('Minor'));
        await tester.pumpAndSettle();

        final saveButton = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);

        final targetSegment = find.text(targetLabel);
        await tester.ensureVisible(targetSegment);
        await tester.tap(targetSegment);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('rule_validation_error')), findsNothing);
        expect(find.byKey(const ValueKey('rule_violations_required_badge')), findsNothing);

        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(find.byType(AddIncidentSheet), findsNothing);
        final notes = await testDb.select(testDb.incidentNotes).get();
        expect(notes.length, 1);
        expect(notes.first.severity, targetLabel.toLowerCase());
        expect(jsonDecode(notes.first.ruleCodesJson), isEmpty);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
    });

    testWidgets('editing a Minor/Major note with all rules removed or switching General to Major without a rule blocks saving', (WidgetTester tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final minorNote = IncidentNote(
        id: 'edit-minor-no-rules',
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1114A',
        matchId: 'Q 12',
        ruleCodesJson: jsonEncode(['<SG1>']),
        severity: 'minor',
        notes: 'Existing minor note',
        refereeName: 'Ref A',
        deviceId: 'd1',
        createdAt: now,
        updatedAt: now,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: false,
      );
      await testDb.into(testDb.incidentNotes).insert(minorNote.toCompanion(false));

      await openSheet(tester, existingNote: minorNote);

      // Deselect the only attached rule
      final sg1Chip = find.widgetWithText(FilterChip, '<SG1> Starting a Match');
      await tester.ensureVisible(sg1Chip);
      await tester.tap(sg1Chip);
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
      expect(find.byType(AddIncidentSheet), findsOneWidget);

      final unchanged = await (testDb.select(testDb.incidentNotes)..where((t) => t.id.equals(minorNote.id))).getSingle();
      expect(jsonDecode(unchanged.ruleCodesJson), ['<SG1>']);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));

      // Now edit a General note with no rules and switch it to Major without adding a rule
      final generalNote = IncidentNote(
        id: 'edit-general-to-major',
        sku: 'RE-V5RC-26-4487',
        teamNumber: '2056A',
        matchId: 'Q 13',
        ruleCodesJson: '[]',
        severity: 'general',
        notes: 'Existing general note',
        refereeName: 'Ref A',
        deviceId: 'd1',
        createdAt: now,
        updatedAt: now,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: false,
      );
      await testDb.into(testDb.incidentNotes).insert(generalNote.toCompanion(false));

      await openSheet(tester, existingNote: generalNote);

      await tester.tap(find.text('Major'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
      final stillGeneral = await (testDb.select(testDb.incidentNotes)..where((t) => t.id.equals(generalNote.id))).getSingle();
      expect(stillGeneral.severity, 'general');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('missing both team and rule on Minor note displays both inline validation errors', (WidgetTester tester) async {
      await openSheet(tester);

      await tester.tap(find.text('Minor'));
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_validation_error')), findsOneWidget);
      expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
      expect(await testDb.select(testDb.incidentNotes).get(), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
