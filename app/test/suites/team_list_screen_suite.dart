import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/utils/team_utils.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/features/teams/state/team_controller.dart';
import 'package:roboref/features/matches/state/match_controller.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

List<String?> _extractVisibleTeamNumbers(WidgetTester tester) {
  final textFinder = find.byWidgetPredicate(
    (w) =>
        w is Text &&
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('team_card_number_'),
  );
  final entries = textFinder.evaluate().map((element) {
    final widget = element.widget as Text;
    final top = tester.getTopLeft(find.byWidget(widget)).dy;
    return (top: top, data: widget.data);
  }).toList()
    ..sort((a, b) => a.top.compareTo(b.top));
  return entries.map((e) => e.data).toList();
}

IncidentNote _buildTestNote({
  required String id,
  required String teamNumber,
  required String severity,
  List<String> ruleCodes = const [],
}) {
  return IncidentNote(
    id: id,
    sku: 'RE-V5RC-26-4487',
    teamNumber: teamNumber,
    ruleCodesJson: jsonEncode(ruleCodes),
    severity: severity,
    notes: 'Test note $id',
    refereeName: 'Ref',
    deviceId: 'dev',
    createdAt: 1000,
    updatedAt: 1000,
    editHistoryJson: '[]',
    photoIdsJson: '[]',
    reportsJson: '[]',
    forJudges: false,
    isDeleted: false,
    version: 0,
    isSynced: true,
  );
}

void main() {
  testWidgets('TeamListScreen displays smaller team numbers first (e.g. 96F before 1016X)', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1016X', teamName: 'Ten Sixteen'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '96F', teamName: 'Ninety Six'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '224A', teamName: 'Two Twenty Four'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'One A'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify all 4 teams appear on screen
    expect(find.text('1A'), findsWidgets);
    expect(find.text('96F'), findsWidgets);
    expect(find.text('224A'), findsWidgets);
    expect(find.text('1016X'), findsWidgets);

    // Verify ordering in list
    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards.length, 4);

    final titleTexts = _extractVisibleTeamNumbers(tester);
    expect(titleTexts, equals(['1A', '96F', '224A', '1016X']));
  });

  testWidgets('TeamListScreen includes teams from incident notes sorted naturally', (tester) async {
    final note = IncidentNote(
      id: 'note-1',
      sku: 'RE-V5RC-26-4487',
      teamNumber: '12B',
      ruleCodesJson: '[]',
      severity: 'general',
      notes: 'Test note',
      refereeName: 'Ref',
      deviceId: 'dev',
      createdAt: 1000,
      updatedAt: 1000,
      editHistoryJson: '[]',
      photoIdsJson: '[]',
      reportsJson: '[]',
      forJudges: false,
      isDeleted: false,
      version: 0,
      isSynced: true,
    );

    const registeredTeams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1016X', teamName: 'Ten Sixteen'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '96F', teamName: 'Ninety Six'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(registeredTeams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([note])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards.length, 3);

    final titleTexts = _extractVisibleTeamNumbers(tester);

    // 12B < 96F < 1016X
    expect(titleTexts, equals(['12B', '96F', '1016X']));
  });

  testWidgets('TeamListScreen displays floating rank badge over top-left with right chevron and no CircleAvatar', (tester) async {
    const teamsWithRanks = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'One A', rank: 1),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '96F', teamName: 'Ninety Six', rank: 14),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '224A', teamName: 'Two Twenty Four', rank: 105),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1016X', teamName: 'Ten Sixteen', rank: null),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teamsWithRanks)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(4));

    // 1A (1st), 96F (14th), 224A (105th), 1016X (-)
    expect(find.text('1st'), findsOneWidget);
    expect(find.text('14th'), findsOneWidget);
    expect(find.text('105th'), findsOneWidget);
    expect(find.text('-'), findsOneWidget);

    // Verify floating badge sits overlapping above the top-left of each team card
    for (final teamNum in ['1A', '96F', '224A', '1016X']) {
      final cardRect = tester.getRect(find.byKey(ValueKey('team_card_$teamNum')));
      final badgeRect = tester.getRect(find.byKey(ValueKey('team_rank_badge_$teamNum')));
      expect(badgeRect.top, lessThan(cardRect.top));
      expect(badgeRect.bottom, greaterThan(cardRect.top));
      expect(badgeRect.left, lessThan(cardRect.left));
    }
  });

  testWidgets('TeamListScreen shows No notes logged only when a team has no notes and pills without summary text when notes exist', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'One A'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '2A', teamName: 'Two A'),
    ];

    final notes = [
      _buildTestNote(id: 'n1', teamNumber: '2A', severity: 'major', ruleCodes: ['<SG1>']),
      _buildTestNote(id: 'n2', teamNumber: '2A', severity: 'major', ruleCodes: ['<SG1>']),
      _buildTestNote(id: 'n3', teamNumber: '2A', severity: 'major', ruleCodes: ['<SG1>']),
      _buildTestNote(id: 'n4', teamNumber: '2A', severity: 'minor', ruleCodes: ['<GG2>']),
      _buildTestNote(id: 'n5', teamNumber: '2A', severity: 'minor', ruleCodes: ['<GG2>']),
      _buildTestNote(id: 'n6', teamNumber: '2A', severity: 'inspection'),
      _buildTestNote(id: 'n7', teamNumber: '2A', severity: 'disabled'),
      _buildTestNote(id: 'n8', teamNumber: '2A', severity: 'general'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value(notes)),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final card1A = find.byKey(const ValueKey('team_card_1A'));
    final card2A = find.byKey(const ValueKey('team_card_2A'));

    expect(find.descendant(of: card1A, matching: find.text('No notes logged')), findsOneWidget);
    expect(find.descendant(of: card2A, matching: find.text('No notes logged')), findsNothing);
    expect(find.descendant(of: card2A, matching: find.text('3 Major, 2 Minor, 3 Other')), findsNothing);
    expect(find.descendant(of: card2A, matching: find.text('3x Major SG1')), findsOneWidget);
    expect(find.descendant(of: card2A, matching: find.text('2x Minor GG2')), findsOneWidget);
    expect(find.textContaining('MAJOR'), findsNothing);
  });

  testWidgets('TeamListScreen displays prioritized individual issue pills with expected colors', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1114A', teamName: 'Simbotics', rank: 1),
    ];

    final notes = [
      _buildTestNote(id: 'g1', teamNumber: '1114A', severity: 'general'),
      _buildTestNote(id: 'd1', teamNumber: '1114A', severity: 'disabled', ruleCodes: ['<S1>']),
      _buildTestNote(id: 'i1', teamNumber: '1114A', severity: 'inspection', ruleCodes: ['<R5>']),
      _buildTestNote(id: 'm1', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<GG2>']),
      _buildTestNote(id: 'm2', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<GG2>']),
      _buildTestNote(id: 'M1', teamNumber: '1114A', severity: 'major', ruleCodes: ['<SG1>']),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value(notes)),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final pillLabels = [
      '1x Major SG1',
      '2x Minor GG2',
      '1x Inspection R5',
      '1x Disabled S1',
      '1x General',
    ];

    for (final label in pillLabels) {
      expect(find.text(label), findsOneWidget);
    }

    // Verify priority order visually (left-to-right / top-to-bottom):
    // Major -> Minor -> Inspection -> Disabled -> General
    final positions = pillLabels.map((label) => tester.getTopLeft(find.text(label))).toList();
    for (int i = 0; i < positions.length - 1; i++) {
      final curr = positions[i];
      final next = positions[i + 1];
      final inReadingOrder = curr.dy < next.dy || (curr.dy == next.dy && curr.dx < next.dx);
      expect(inReadingOrder, isTrue, reason: '${pillLabels[i]} should appear before ${pillLabels[i + 1]}');
    }

    Color? pillColor(String text) {
      final container = tester.widget<Container>(
        find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
      );
      return (container.decoration as BoxDecoration).color;
    }

    expect(pillColor('1x Major SG1'), equals(Colors.red.shade900));
    expect(pillColor('2x Minor GG2'), equals(Colors.yellow.shade600));
    expect(pillColor('1x Inspection R5'), equals(Colors.teal.shade700));
    expect(pillColor('1x Disabled S1'), equals(Colors.purple.shade700));
    expect(pillColor('1x General'), equals(Colors.blueGrey.shade100));
  });

  testWidgets('TeamListScreen search field shows clear button when typed and clears search query on tap', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'One A'),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '96F', teamName: 'Ninety Six'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Initially clear button should not be present
    expect(find.byTooltip('Clear search'), findsNothing);

    // Enter search query
    await tester.enterText(find.byType(TextField), '96');
    await tester.pumpAndSettle();

    // Verify clear button appears and search filters list
    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(find.text('96F'), findsWidgets);
    expect(find.text('1A'), findsNothing);

    // Tap clear button
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    // Verify search is cleared and all items return
    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.text('1A'), findsWidgets);
    expect(find.text('96F'), findsWidgets);
  });

  testWidgets('TeamListScreen displays school on team cards and in Team History sheet', (tester) async {
    const teams = [
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1A',
        teamName: 'Alpha Robotics',
        organization: 'Northside High School',
        rank: 2,
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '96F',
        teamName: 'Ninety Six',
        organization: null,
        rank: 1,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Northside High School'), findsOneWidget);
    expect(find.byIcon(Icons.group_outlined), findsOneWidget);

    // Open team details bottom sheet and verify school and segment tabs are displayed
    await tester.tap(find.text('1A'));
    await tester.pumpAndSettle();

    expect(find.text('Team 1A'), findsOneWidget);
    expect(find.text('Alpha Robotics • Northside High School'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
  });

  testWidgets('TeamDetailsSheet Schedule tab shows only selected team matches chronologically with highlight and opens MatchDetailsSheet', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'Alpha Robotics', rank: 1),
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '11A', teamName: 'Eleven A', rank: 2),
    ];

    final matches = [
      Matche(
        matchId: 'm_finals',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Finals 1-1',
        field: 'Field 3',
        scheduledTime: '2026-10-24T15:00:00Z',
        redTeamsJson: jsonEncode(['1A', '2056A']),
        blueTeamsJson: jsonEncode(['1114A', '148A']),
      ),
      Matche(
        matchId: 'm_trap',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Qualification 5',
        field: 'Field 2',
        scheduledTime: '2026-10-24T10:30:00Z',
        redTeamsJson: jsonEncode(['11A', '21A']),
        blueTeamsJson: jsonEncode(['101A', '99A']),
      ),
      Matche(
        matchId: 'm_q2_old',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Qualification 2 (Old schedule)',
        field: 'Field 1',
        scheduledTime: '2026-10-24T09:30:00Z',
        redTeamsJson: jsonEncode(['1A', '224A']),
        blueTeamsJson: jsonEncode(['96F', '217A']),
      ),
      Matche(
        matchId: 'm_single',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Practice 1',
        field: 'IQ Field 1',
        scheduledTime: '08:15 AM',
        redTeamsJson: jsonEncode(['1A', '555A']),
        blueTeamsJson: jsonEncode([]),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(matches)),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1A'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();

    // Exact match filtering: P 1, Q 2 (Old schedule), F 1-1 shown; Q 5 (only 11A) excluded
    final p1 = find.text('P 1');
    final q2Old = find.text('Q 2 (Old schedule)');
    final f1 = find.text('F 1-1');
    expect(p1, findsOneWidget);
    expect(q2Old, findsOneWidget);
    expect(f1, findsOneWidget);
    expect(find.text('Q 5'), findsNothing);

    // Chronological order: P 1 < Q 2 (Old schedule) < F 1-1
    expect(tester.getTopLeft(p1).dy, lessThan(tester.getTopLeft(q2Old).dy));
    expect(tester.getTopLeft(q2Old).dy, lessThan(tester.getTopLeft(f1).dy));

    // Field and time shown (intl may emit a narrow no-break space before AM/PM)
    expect(find.text('IQ Field 1'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.data != null && RegExp(r'^8:15\s+AM$').hasMatch(w.data!),
      ),
      findsOneWidget,
    );
    expect(find.text('Field 1'), findsOneWidget);

    // Highlighted team pill shown for 1A on each match card
    expect(find.byKey(const ValueKey('highlighted_team_pill_1A')), findsNWidgets(3));

    // Tapping a match card opens MatchDetailsSheet with teams and Add Note buttons
    await tester.tap(q2Old);
    await tester.pumpAndSettle();

    expect(find.text('Qualification 2 (Old schedule)'), findsOneWidget);
    expect(find.byKey(const ValueKey('add_note_1A')), findsOneWidget);
    expect(find.byKey(const ValueKey('add_note_224A')), findsOneWidget);
    expect(find.byKey(const ValueKey('add_note_96F')), findsOneWidget);
    expect(find.byKey(const ValueKey('add_note_217A')), findsOneWidget);
  });

  testWidgets('TeamDetailsSheet Schedule tab shows appropriate empty states', (tester) async {
    const teams = [
      Team(sku: 'RE-V5RC-26-4487', teamNumber: '1A', teamName: 'Alpha Robotics'),
    ];

    // Case 1: No matches loaded for event
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();

    expect(find.text('No match schedule has been loaded yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('team_schedule_check_button')), findsOneWidget);

    // Case 2: Matches loaded for event, none include team 1A
    final otherMatches = [
      Matche(
        matchId: 'm_other',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Qualification 1',
        field: 'Field 1',
        redTeamsJson: jsonEncode(['11A', '21A']),
        blueTeamsJson: jsonEncode(['31A', '41A']),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(otherMatches)),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();

    expect(find.text('No matches scheduled for this team yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('team_schedule_check_button')), findsNothing);
  });

  testWidgets('TeamListScreen supports searching by school and team name', (tester) async {
    const teams = [
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1A',
        teamName: 'Cyber Wolves',
        organization: 'Central Academy',
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '96F',
        teamName: 'Iron Eagles',
        organization: 'Oak Ridge High',
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '224A',
        teamName: 'Solar Sparks',
        organization: 'Central Academy',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Search by school (case-insensitive)
    await tester.enterText(find.byType(TextField), 'central');
    await tester.pumpAndSettle();

    expect(_extractVisibleTeamNumbers(tester), equals(['1A', '224A']));
    expect(find.text('96F'), findsNothing);

    // Search by team name
    await tester.enterText(find.byType(TextField), 'eagles');
    await tester.pumpAndSettle();

    expect(_extractVisibleTeamNumbers(tester), equals(['96F']));
    expect(find.text('1A'), findsNothing);
    expect(find.text('224A'), findsNothing);
  });

  testWidgets('TeamListScreen sorts by team number, rank, team name, and school with direction toggle', (tester) async {
    const teams = [
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1016X',
        teamName: 'Ten Sixteen',
        organization: 'West High',
        rank: 2,
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '96F',
        teamName: 'Alpha Bots',
        organization: 'Central High',
        rank: 1,
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '224A',
        teamName: 'Zeta Bots',
        organization: 'Central High',
        rank: null,
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1A',
        teamName: 'Team 1A',
        organization: null,
        rank: 5,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: TeamListScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final colorScheme = Theme.of(tester.element(find.byType(TeamListScreen))).colorScheme;
    final numberChip = tester.widget<ChoiceChip>(find.byKey(const ValueKey('team_sort_chip_number')));
    expect(numberChip.selectedColor, colorScheme.primaryContainer);
    expect(numberChip.backgroundColor, colorScheme.surfaceContainerHighest.withValues(alpha: 0.6));
    expect(numberChip.labelStyle?.fontSize, 12);

    // Default: Team # ascending
    expect(_extractVisibleTeamNumbers(tester), equals(['1A', '96F', '224A', '1016X']));

    // Tap Team # again -> Team # descending
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_number')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['1016X', '224A', '96F', '1A']));

    // Sort by Rank ascending (unranked 224A at bottom)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_rank')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['96F', '1016X', '1A', '224A']));

    // Tap Rank again -> Rank descending (unranked 224A stays at bottom)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_rank')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['1A', '1016X', '96F', '224A']));

    // Sort by Name ascending (fallback Team 1A at bottom)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_name')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['96F', '1016X', '224A', '1A']));

    // Tap Name again -> Name descending (fallback Team 1A stays at bottom)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_name')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['224A', '1016X', '96F', '1A']));

    // Sort by School ascending (Central High tie-broken by team number: 96F < 224A; null school 1A last)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_school')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['96F', '224A', '1016X', '1A']));

    // Tap School again -> School descending (null school 1A stays last)
    await tester.tap(find.byKey(const ValueKey('team_sort_chip_school')));
    await tester.pumpAndSettle();
    expect(_extractVisibleTeamNumbers(tester), equals(['1016X', '96F', '224A', '1A']));
  });

  test('TeamSortController persists and restores sort preference in SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container1 = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container1.dispose);

    expect(container1.read(teamSortProvider), const TeamSortState(field: TeamSortField.number, ascending: true));

    container1.read(teamSortProvider.notifier).selectSortField(TeamSortField.school);
    expect(container1.read(teamSortProvider), const TeamSortState(field: TeamSortField.school, ascending: true));

    container1.read(teamSortProvider.notifier).selectSortField(TeamSortField.school);
    expect(container1.read(teamSortProvider), const TeamSortState(field: TeamSortField.school, ascending: false));

    // Re-read in a fresh container with the same SharedPreferences
    final container2 = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container2.dispose);

    expect(container2.read(teamSortProvider), const TeamSortState(field: TeamSortField.school, ascending: false));
  });

  testWidgets('TeamListScreen meets accessibility guidelines and 200% text scaling in light & dark themes', (tester) async {
    const teams = [
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '1114A',
        teamName: 'Simbotics',
        organization: 'Governor Simcoe Secondary School',
        rank: 1,
      ),
      Team(
        sku: 'RE-V5RC-26-4487',
        teamNumber: '2056A',
        teamName: 'OP Robotics',
        organization: 'Orchard Park Secondary School',
        rank: 14,
      ),
    ];

    final notes = [
      _buildTestNote(id: 'n1', teamNumber: '1114A', severity: 'major', ruleCodes: ['<SG1>']),
      _buildTestNote(id: 'n2', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<GG2>']),
      _buildTestNote(id: 'n3', teamNumber: '1114A', severity: 'inspection', ruleCodes: ['<R5>']),
      _buildTestNote(id: 'n4', teamNumber: '1114A', severity: 'disabled', ruleCodes: ['<S1>']),
      _buildTestNote(id: 'n5', teamNumber: '1114A', severity: 'general'),
    ];

    final matches = [
      Matche(
        matchId: 'm1',
        sku: 'RE-V5RC-26-4487',
        divisionId: 1,
        name: 'Qualification 12',
        field: 'Field 1',
        scheduledTime: '2026-10-24T09:30:00Z',
        redTeamsJson: jsonEncode(['1114A', '2056A']),
        blueTeamsJson: jsonEncode(['217A', '148A']),
      ),
    ];

    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(testDb.close);

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              databaseProvider.overrideWithValue(testDb),
              activeEventProvider.overrideWith((ref) => Stream.value(null)),
              activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
              activeTournamentNotesProvider.overrideWith((ref) => Stream.value(notes)),
              activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(matches)),
            ],
            child: MaterialApp(
              theme: theme,
              home: const TeamListScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        // Open TeamDetailsSheet and verify both Notes and Schedule tabs
        await tester.tap(find.byKey(const ValueKey('team_card_number_1114A')));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        await tester.tap(find.text('Schedule'));
        await tester.pumpAndSettle();

        expect(find.text('Q 12'), findsOneWidget);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        handle.dispose();
      }
    }

    // Check 200% text scaling on mobile viewport (390x844) without overflow
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          activeTournamentTeamsProvider.overrideWith((ref) => Stream.value(teams)),
          activeTournamentNotesProvider.overrideWith((ref) => Stream.value(notes)),
          activeTournamentMatchesProvider.overrideWith((ref) => Stream.value(matches)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: const TeamListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // Also verify TeamDetailsSheet Notes and Schedule tabs at 200% text scale
    await tester.tap(find.byKey(const ValueKey('team_card_number_1114A')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Q 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
