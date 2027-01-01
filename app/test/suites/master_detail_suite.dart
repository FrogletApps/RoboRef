import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/layout/window_size_class.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/widgets/sheet_drag_handle.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/matches/widgets/match_details_sheet.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/rules/widgets/rule_details_sheet.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/features/teams/widgets/team_details_sheet.dart';
import 'package:roboref/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('WindowSizeClass.usesTwoPaneLayout', () {
    test('matches the 840dp expanded breakpoint exactly', () {
      expect(WindowSizeClass.fromWidth(390).usesTwoPaneLayout, isFalse);
      expect(WindowSizeClass.fromWidth(600).usesTwoPaneLayout, isFalse);
      expect(WindowSizeClass.fromWidth(839.9).usesTwoPaneLayout, isFalse);
      expect(WindowSizeClass.fromWidth(840.0).usesTwoPaneLayout, isTrue);
      expect(WindowSizeClass.fromWidth(1199.9).usesTwoPaneLayout, isTrue);
      expect(WindowSizeClass.fromWidth(1200.0).usesTwoPaneLayout, isTrue);
    });
  });

  group('Master-Detail (2-pane) layouts', () {
    late AppDatabase testDb;
    late SharedPreferences prefs;
    late MockClient mockHttpClient;
    final int nowMs = DateTime(2026, 10, 24, 10, 30).millisecondsSinceEpoch;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
        'referee_name': 'Head Referee Jane',
        'device_id': 'test-device-uuid',
        'server_url': 'https://test.roboref.app',
      });
      prefs = await SharedPreferences.getInstance();
      testDb = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );

      await testDb.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-4487',
          name: '2026 Signature V5RC Regional',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-10-24T08:00:00Z',
          endDate: '2026-10-25T17:00:00Z',
          venue: const Value('Convention Center'),
          city: const Value('Austin'),
          region: const Value('Texas'),
          updatedAt: nowMs,
        ),
      );

      for (var i = 1; i <= 20; i++) {
        await testDb.into(testDb.teams).insert(
          TeamsCompanion(
            sku: const Value('RE-V5RC-26-4487'),
            teamNumber: Value('${1000 + i}A'),
            teamName: Value('Robotics Team $i'),
            organization: Value('School $i'),
            rank: Value(i),
          ),
        );
      }

      for (var i = 1; i <= 20; i++) {
        final red1 = 1000 + i;
        final pool = [for (var k = 1; k <= 20; k++) 1000 + k]..remove(red1);
        final red2 = pool[0];
        final blue1 = pool[1];
        final blue2 = pool[2];
        await testDb.into(testDb.matches).insert(
          MatchesCompanion(
            matchId: Value('m$i'),
            divisionId: const Value(1),
            sku: const Value('RE-V5RC-26-4487'),
            name: Value('Qualification $i'),
            field: Value('Field ${(i % 2) + 1}'),
            scheduledTime: Value('2026-10-24T${(9 + (i ~/ 10)).toString().padLeft(2, '0')}:${((i % 10) * 5).toString().padLeft(2, '0')}:00Z'),
            redTeamsJson: Value(jsonEncode(['${red1}A', '${red2}A'])),
            blueTeamsJson: Value(jsonEncode(['${blue1}A', '${blue2}A'])),
          ),
        );
      }

      // Add notes for 1001A (2 minors -> approaching, 1 major) and 1002A
      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value('n-1'),
          sku: const Value('RE-V5RC-26-4487'),
          teamNumber: const Value('1001A'),
          matchId: const Value('Q 1'),
          severity: const Value('minor'),
          notes: const Value('Early start note'),
          refereeName: const Value('Head Referee Jane'),
          deviceId: const Value('test-device-uuid'),
          ruleCodesJson: Value(jsonEncode(['<SG1>'])),
          createdAt: Value(nowMs),
          updatedAt: Value(nowMs),
        ),
      );
      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value('n-2'),
          sku: const Value('RE-V5RC-26-4487'),
          teamNumber: const Value('1002A'),
          matchId: const Value('Q 2'),
          severity: const Value('major'),
          notes: const Value('Contact violation note'),
          refereeName: const Value('Head Referee Jane'),
          deviceId: const Value('test-device-uuid'),
          ruleCodesJson: Value(jsonEncode(['<GG2>'])),
          createdAt: Value(nowMs + 1000),
          updatedAt: Value(nowMs + 1000),
        ),
      );

      mockHttpClient = MockClient((request) async {
        return http.Response(jsonEncode({'data': []}), 200);
      });
    });

    tearDown(() async {
      await testDb.close();
    });

    void setViewport(WidgetTester tester, Size size) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
    }

    Widget buildApp({
      required Widget home,
      ThemeData? theme,
      TextScaler textScaler = TextScaler.noScaling,
    }) {
      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
          syncSettingsHttpClientProvider.overrideWithValue(mockHttpClient),
          vexEventsClientProvider.overrideWithValue(
            VexEventsClient(
              client: mockHttpClient,
              serverUrl: 'https://test.roboref.app',
            ),
          ),
          eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: home,
        ),
      );
    }

    Widget buildPersistentApp({
      required Widget home,
      ThemeData? theme,
    }) {
      return ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(testDb),
          syncSettingsHttpClientProvider.overrideWithValue(mockHttpClient),
          vexEventsClientProvider.overrideWithValue(
            VexEventsClient(
              client: mockHttpClient,
              serverUrl: 'https://test.roboref.app',
            ),
          ),
          eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );
    }

    testWidgets('below 840dp (390x844, 839x800), Matches, Teams, and Rules stay single-pane and open modal sheets', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in const [Size(390, 844), Size(839, 800)]) {
        setViewport(tester, size);

        // Matches
        await tester.pumpWidget(buildApp(home: const MatchScheduleScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsNothing);
        await tester.tap(find.text('Q 1'));
        await tester.pumpAndSettle();
        expect(find.byType(SheetDragHandle), findsOneWidget);
        expect(find.text('Qualification 1'), findsOneWidget);
        Navigator.of(tester.element(find.text('Qualification 1'))).pop();
        await tester.pumpAndSettle();

        // Teams
        await tester.pumpWidget(buildApp(home: const TeamListScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('team_card_1001A')));
        await tester.pumpAndSettle();
        expect(find.byType(SheetDragHandle), findsOneWidget);
        expect(find.text('Team 1001A'), findsOneWidget);
        Navigator.of(tester.element(find.text('Team 1001A'))).pop();
        await tester.pumpAndSettle();

        // Rules
        await tester.pumpWidget(buildApp(home: const RulesScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('rule_card_SG1')));
        await tester.pumpAndSettle();
        expect(find.byType(SheetDragHandle), findsOneWidget);
        expect(find.text('View in Manual'), findsOneWidget);
        Navigator.of(tester.element(find.text('View in Manual'))).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('at >= 840dp (840x800, 1280x800), Matches, Teams, and Rules render 2-pane without drag handle and update selection', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in const [Size(840, 800), Size(1280, 800)]) {
        setViewport(tester, size);

        // Matches
        await tester.pumpWidget(buildApp(home: const MatchScheduleScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_list_pane')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_divider')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_detail_pane')), findsOneWidget);
        expect(find.byType(SheetDragHandle), findsNothing);
        expect(find.text('Qualification 1'), findsOneWidget);

        await tester.tap(find.text('Q 2'));
        await tester.pumpAndSettle();
        expect(find.text('Qualification 2'), findsOneWidget);
        expect(find.text('Qualification 1'), findsNothing);

        // Teams
        await tester.pumpWidget(buildApp(home: const TeamListScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_list_pane')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_divider')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_detail_pane')), findsOneWidget);
        expect(find.byType(SheetDragHandle), findsNothing);
        expect(find.text('Team 1001A'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('team_card_1002A')));
        await tester.pumpAndSettle();
        expect(find.text('Team 1002A'), findsOneWidget);
        expect(find.text('Contact violation note'), findsOneWidget);

        // Rules
        await tester.pumpWidget(buildApp(home: const RulesScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_list_pane')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_divider')), findsOneWidget);
        expect(find.byKey(const ValueKey('master_detail_detail_pane')), findsOneWidget);
        expect(find.byType(SheetDragHandle), findsNothing);
        expect(find.byKey(const ValueKey('rule_detail_pane_SG1')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('rule_card_SG2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rule_detail_pane_SG2')), findsOneWidget);
        expect(find.byKey(const ValueKey('rule_detail_pane_SG1')), findsNothing);
      }
    });

    testWidgets('empty search results show clean empty-state detail prompts in 2-pane mode', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      setViewport(tester, const Size(1280, 800));

      // Matches empty search
      await tester.pumpWidget(buildApp(home: const MatchScheduleScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ZZZZ999');
      await tester.pumpAndSettle();
      expect(find.text('Select a match to view details'), findsOneWidget);

      // Teams empty search
      await tester.pumpWidget(buildApp(home: const TeamListScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ZZZZ999');
      await tester.pumpAndSettle();
      expect(find.text('Select a team to view details'), findsOneWidget);

      // Rules empty search
      await tester.pumpWidget(buildApp(home: const RulesScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ZZZZ999');
      await tester.pumpAndSettle();
      expect(find.text('Select a rule to view details'), findsOneWidget);
    });

    testWidgets('Matches 2-pane supports inline team drill-down with back header and keeps schedule scroll offset', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(buildPersistentApp(home: const MatchScheduleScreen()));
      await tester.pumpAndSettle();

      // Scroll match list down and select Q 6
      final listFinder = find.byKey(const PageStorageKey<String>('match_schedule_list'));
      await tester.drag(listFinder, const Offset(0, -300));
      await tester.pumpAndSettle();
      final scrollBefore = tester
          .state<ScrollableState>(
            find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;
      expect(scrollBefore, greaterThan(0));

      await tester.tap(find.text('Q 6'));
      await tester.pumpAndSettle();
      expect(find.text('Qualification 6'), findsOneWidget);

      // Drill down into team 1001A inside the detail pane
      final detailPane = find.byKey(const ValueKey('master_detail_detail_pane'));
      await tester.tap(
        find.descendant(of: detailPane, matching: find.byKey(const ValueKey('match_team_1001A'))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TeamDetailsSheet), findsOneWidget);
      expect(find.text('Back to Q 6'), findsOneWidget);
      expect(find.byType(SheetDragHandle), findsNothing);

      // Scroll position on left schedule list is untouched
      final scrollDuringDrillDown = tester
          .state<ScrollableState>(
            find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;
      expect(scrollDuringDrillDown, equals(scrollBefore));

      // Back returns to Qualification 6
      await tester.tap(find.byKey(const ValueKey('detail_pane_back_button')));
      await tester.pumpAndSettle();
      expect(find.byType(MatchDetailsSheet), findsOneWidget);
      expect(find.text('Qualification 6'), findsOneWidget);

      // Drill down again, then tapping another match exits drill-down
      await tester.tap(
        find.descendant(of: detailPane, matching: find.byKey(const ValueKey('match_team_1001A'))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TeamDetailsSheet), findsOneWidget);

      await tester.tap(find.text('Q 5'));
      await tester.pumpAndSettle();
      expect(find.byType(MatchDetailsSheet), findsOneWidget);
      expect(find.text('Qualification 5'), findsOneWidget);
    });

    testWidgets('Matches 2-pane Add Note opens AddIncidentSheet without popping host screen', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(buildPersistentApp(home: const MatchScheduleScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('add_note_1001A')));
      await tester.pumpAndSettle();
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect(find.byType(MatchScheduleScreen), findsOneWidget);

      Navigator.of(tester.element(find.byType(AddIncidentSheet))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(AddIncidentSheet), findsNothing);
      expect(find.byType(MatchScheduleScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
    });

    testWidgets('Teams 2-pane supports inline match drill-down, Add Note, and Edit Note without popping host screen', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(buildPersistentApp(home: const TeamListScreen()));
      await tester.pumpAndSettle();

      final detailPane = find.byKey(const ValueKey('master_detail_detail_pane'));
      expect(find.text('Team 1001A'), findsOneWidget);

      // Edit Note button in inline pane opens AddIncidentSheet without popping TeamListScreen
      await tester.tap(find.descendant(of: detailPane, matching: find.byTooltip('Edit Note')));
      await tester.pumpAndSettle();
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect(find.byType(TeamListScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(AddIncidentSheet))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(TeamListScreen), findsOneWidget);

      // Add Note button in inline pane opens AddIncidentSheet without popping TeamListScreen
      await tester.tap(find.descendant(of: detailPane, matching: find.text('Add Note')));
      await tester.pumpAndSettle();
      expect(find.byType(AddIncidentSheet), findsOneWidget);
      expect(find.byType(TeamListScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(AddIncidentSheet))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(TeamListScreen), findsOneWidget);

      // Switch to Schedule tab, tap a match card -> inline MatchDetailsSheet with Back to Team 1001A
      await tester.tap(find.descendant(of: detailPane, matching: find.text('Schedule')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: detailPane, matching: find.text('Q 1')));
      await tester.pumpAndSettle();
      expect(find.byType(MatchDetailsSheet), findsOneWidget);
      expect(find.text('Back to Team 1001A'), findsOneWidget);

      // Back returns to TeamDetailsSheet on the Schedule tab
      await tester.tap(find.byKey(const ValueKey('detail_pane_back_button')));
      await tester.pumpAndSettle();
      expect(find.byType(TeamDetailsSheet), findsOneWidget);
      expect(find.text('Team 1001A'), findsOneWidget);
    });

    testWidgets('Rules 2-pane preserves RulesScreen when tapping action buttons', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(buildPersistentApp(home: const RulesScreen()));
      await tester.pumpAndSettle();

      // Search filters rules and updates detail pane
      await tester.enterText(find.byType(TextField).first, 'GG2');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rule_detail_pane_GG2')), findsOneWidget);

      // Tapping Search Q&A / View in Manual does not pop RulesScreen
      await tester.tap(find.descendant(of: find.byType(RuleDetailsSheet), matching: find.text('Search Q&A')));
      await tester.pumpAndSettle();
      expect(find.byType(RulesScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);

      await tester.tap(find.descendant(of: find.byType(RuleDetailsSheet), matching: find.text('View in Manual')));
      await tester.pumpAndSettle();
      expect(find.byType(RulesScreen), findsOneWidget);
    });

    testWidgets('resizing across 840dp preserves search query, scroll offset, and selected item on Matches, Teams, and Rules', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Matches
      setViewport(tester, const Size(400, 800));
      await tester.pumpWidget(buildApp(home: const MatchScheduleScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Q');
      await tester.pumpAndSettle();
      final matchList = find.byKey(const PageStorageKey<String>('match_schedule_list'));
      await tester.drag(matchList, const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(find.descendant(of: matchList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );
      await tester.tap(find.text('Q 6'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsOneWidget);

      // Widen across 840dp while modal sheet is open -> dismisses sheet & shows Q 6 in detail pane
      setViewport(tester, const Size(1000, 800));
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsNothing);
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
      expect(find.text('Qualification 6'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'Q');
      expect(
        tester.state<ScrollableState>(find.descendant(of: matchList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );

      // Narrow below 840dp and widen back
      setViewport(tester, const Size(839, 800));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('master_detail_row')), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'Q');
      expect(
        tester.state<ScrollableState>(find.descendant(of: matchList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );

      setViewport(tester, const Size(840, 800));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
      expect(find.text('Qualification 6'), findsOneWidget);

      // 2. Teams
      setViewport(tester, const Size(400, 800));
      await tester.pumpWidget(buildApp(home: const TeamListScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.pumpAndSettle();
      final teamList = find.byKey(const PageStorageKey<String>('team_list_view'));
      await tester.drag(teamList, const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(find.descendant(of: teamList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );
      await tester.tap(find.byKey(const ValueKey('team_card_1006A')));
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsOneWidget);

      setViewport(tester, const Size(1000, 800));
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsNothing);
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
      expect(find.text('Team 1006A'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, '10');
      expect(
        tester.state<ScrollableState>(find.descendant(of: teamList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );

      // 3. Rules
      setViewport(tester, const Size(400, 800));
      await tester.pumpWidget(buildApp(home: const RulesScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'S');
      await tester.pumpAndSettle();
      final rulesList = find.byKey(const PageStorageKey<String>('rules_list_view'));
      await tester.drag(rulesList, const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(find.descendant(of: rulesList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );
      final targetRule = find.byKey(const ValueKey('rule_card_SG6'));
      await tester.tap(targetRule);
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsOneWidget);

      setViewport(tester, const Size(1000, 800));
      await tester.pumpAndSettle();
      expect(find.byType(SheetDragHandle), findsNothing);
      expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
      expect(find.byKey(const ValueKey('rule_detail_pane_SG6')), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'S');
      expect(
        tester.state<ScrollableState>(find.descendant(of: rulesList, matching: find.byType(Scrollable)).first).position.pixels,
        greaterThan(0),
      );
    });

    testWidgets('2-pane Matches, Teams, and Rules meet contrast & tap-target guidelines in Light & Dark themes and render at 2.0x text scale', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final handle = tester.ensureSemantics();
      try {
        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          for (final size in const [Size(840, 800), Size(1280, 800)]) {
            setViewport(tester, size);

            for (final tabIndex in const [0, 1, 3]) {
              await tester.pumpWidget(
                buildApp(
                  theme: theme,
                  home: EventWorkspaceScreen(initialTabIndex: tabIndex),
                ),
              );
              await tester.pumpAndSettle();

              expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
              await expectLater(tester, meetsGuideline(textContrastGuideline));
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
              await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            }
          }
        }
      } finally {
        handle.dispose();
      }

      // 2.0x text scale without overflow
      for (final size in const [Size(840, 800), Size(1280, 800)]) {
        setViewport(tester, size);
        for (final tabIndex in const [0, 1, 3]) {
          await tester.pumpWidget(
            buildApp(
              textScaler: const TextScaler.linear(2.0),
              home: EventWorkspaceScreen(initialTabIndex: tabIndex),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Tab $tabIndex overflowed at $size with 2.0x scale');
        }
      }
    });
  });
}
