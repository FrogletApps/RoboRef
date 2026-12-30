import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/layout/window_size_class.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('WindowSizeClass', () {
    test('classifies Material 3 width breakpoints accurately', () {
      expect(WindowSizeClass.fromWidth(0), WindowSizeClass.compact);
      expect(WindowSizeClass.fromWidth(599.9), WindowSizeClass.compact);
      expect(WindowSizeClass.fromWidth(600), WindowSizeClass.medium);
      expect(WindowSizeClass.fromWidth(839.9), WindowSizeClass.medium);
      expect(WindowSizeClass.fromWidth(840), WindowSizeClass.expanded);
      expect(WindowSizeClass.fromWidth(1199.9), WindowSizeClass.expanded);
      expect(WindowSizeClass.fromWidth(1200), WindowSizeClass.large);
      expect(WindowSizeClass.fromWidth(1600), WindowSizeClass.large);
    });

    test('helper getters match expected navigation behavior', () {
      expect(WindowSizeClass.compact.isCompact, isTrue);
      expect(WindowSizeClass.compact.usesNavigationRail, isFalse);
      expect(WindowSizeClass.compact.supportsExtendedNavigationRail, isFalse);

      expect(WindowSizeClass.medium.isMedium, isTrue);
      expect(WindowSizeClass.medium.usesNavigationRail, isTrue);
      expect(WindowSizeClass.medium.supportsExtendedNavigationRail, isFalse);

      expect(WindowSizeClass.expanded.isExpanded, isTrue);
      expect(WindowSizeClass.expanded.usesNavigationRail, isTrue);
      expect(WindowSizeClass.expanded.supportsExtendedNavigationRail, isFalse);

      expect(WindowSizeClass.large.isLarge, isTrue);
      expect(WindowSizeClass.large.usesNavigationRail, isTrue);
      expect(WindowSizeClass.large.supportsExtendedNavigationRail, isTrue);
    });
  });

  group('AppTheme navigationRailTheme', () {
    test('defines matching light and dark navigationRailTheme without labelType conflict', () {
      final lightRail = AppTheme.lightTheme.navigationRailTheme;
      expect(lightRail.backgroundColor, Colors.white);
      expect(lightRail.indicatorColor, AppTheme.brandGreen.withValues(alpha: 0.15));
      expect(lightRail.useIndicator, isTrue);
      expect(lightRail.minWidth, 80);
      expect(lightRail.minExtendedWidth, 196);
      expect(lightRail.labelType, isNull);
      expect(lightRail.selectedIconTheme?.color, AppTheme.brandGreen);
      expect(lightRail.selectedLabelTextStyle?.color, AppTheme.brandGreen);

      final darkRail = AppTheme.darkTheme.navigationRailTheme;
      expect(darkRail.backgroundColor, const Color(0xFF18181B));
      expect(darkRail.indicatorColor, AppTheme.brandGreenLight.withValues(alpha: 0.2));
      expect(darkRail.useIndicator, isTrue);
      expect(darkRail.minWidth, 80);
      expect(darkRail.minExtendedWidth, 196);
      expect(darkRail.labelType, isNull);
      expect(darkRail.selectedIconTheme?.color, AppTheme.brandGreenLight);
      expect(darkRail.selectedLabelTextStyle?.color, AppTheme.brandGreenLight);
    });
  });

  group('EventWorkspaceScreen adaptive navigation', () {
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

      await testDb.into(testDb.matches).insert(
        MatchesCompanion(
          matchId: const Value('m1'),
          divisionId: const Value(1),
          sku: const Value('RE-V5RC-26-4487'),
          name: const Value('Qualifier #1'),
          field: const Value('Field 1'),
          scheduledTime: const Value('2026-10-24T09:00:00Z'),
          redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
          blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
        ),
      );

      for (var i = 0; i < 20; i++) {
        await testDb.into(testDb.incidentNotes).insert(
          IncidentNotesCompanion(
            id: Value('note-$i'),
            sku: const Value('RE-V5RC-26-4487'),
            teamNumber: Value('${1000 + i}A'),
            matchId: Value('Q ${i + 1}'),
            severity: const Value('minor'),
            notes: Value('Sample referee note number $i for adaptive layout testing'),
            refereeName: const Value('Head Referee Jane'),
            deviceId: const Value('test-device-uuid'),
            ruleCodesJson: Value(jsonEncode(['<SG1>'])),
            createdAt: Value(nowMs + i * 1000),
            updatedAt: Value(nowMs + i * 1000),
          ),
        );
      }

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

    Widget buildWorkspace({
      int initialTabIndex = 0,
      ThemeData? theme,
      TextScaler textScaler = TextScaler.noScaling,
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: EventWorkspaceScreen(initialTabIndex: initialTabIndex),
        ),
      );
    }

    testWidgets('compact (< 600dp) uses NavigationBar and hides NavigationRail', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in const [Size(390, 844), Size(599, 800)]) {
        setViewport(tester, size);
        await tester.pumpWidget(buildWorkspace());
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.byKey(const ValueKey('workspace_rail_divider')), findsNothing);
        expect(find.byKey(const ValueKey('workspace_rail_toggle_button')), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('medium & expanded (600-1199dp) show collapsed NavigationRail with labels and divider', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in const [Size(600, 800), Size(900, 700), Size(1199, 800)]) {
        setViewport(tester, size);
        await tester.pumpWidget(buildWorkspace());
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byKey(const ValueKey('workspace_rail_divider')), findsOneWidget);
        expect(find.byKey(const ValueKey('workspace_rail_toggle_button')), findsNothing);

        final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(rail.extended, isFalse);
        expect(rail.labelType, NavigationRailLabelType.all);
        expect(rail.scrollable, isTrue);
        expect(rail.destinations.length, 5);
        expect(tester.takeException(), isNull);
      }

      // Tapping destinations switches active tab
      await tester.tap(
        find.descendant(of: find.byType(NavigationRail), matching: find.text('Notes')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 2);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Notes')),
        findsOneWidget,
      );
    });

    testWidgets('large (>= 1200dp) defaults to extended NavigationRail with toggle and restores state across resize', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      setViewport(tester, const Size(1200, 800));
      await tester.pumpWidget(buildWorkspace());
      await tester.pumpAndSettle();

      NavigationRail rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
      expect(rail.labelType, NavigationRailLabelType.none);
      expect(find.text('NAVIGATION'), findsOneWidget);
      expect(find.byTooltip('Collapse navigation'), findsOneWidget);

      // Toggle collapse
      await tester.tap(find.byKey(const ValueKey('workspace_rail_toggle_button')));
      await tester.pumpAndSettle();

      rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isFalse);
      expect(rail.labelType, NavigationRailLabelType.all);
      expect(find.text('NAVIGATION'), findsNothing);
      expect(find.byTooltip('Expand navigation'), findsOneWidget);

      // Toggle back to extended
      await tester.tap(find.byKey(const ValueKey('workspace_rail_toggle_button')));
      await tester.pumpAndSettle();

      rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
      expect(rail.labelType, NavigationRailLabelType.none);
      expect(find.text('NAVIGATION'), findsOneWidget);

      // Resize down to 800dp: hides toggle and forces collapsed
      setViewport(tester, const Size(800, 800));
      await tester.pumpAndSettle();

      rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isFalse);
      expect(rail.labelType, NavigationRailLabelType.all);
      expect(find.byKey(const ValueKey('workspace_rail_toggle_button')), findsNothing);

      // Resize back to 1440dp: restores extended state
      setViewport(tester, const Size(1440, 900));
      await tester.pumpAndSettle();

      rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
      expect(rail.labelType, NavigationRailLabelType.none);
      expect(find.byTooltip('Collapse navigation'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('crossing 600dp and 1200dp thresholds preserves active tab, search text, and scroll offset', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      setViewport(tester, const Size(400, 800));
      await tester.pumpWidget(buildWorkspace(initialTabIndex: 2));
      await tester.pumpAndSettle();

      // Enter search text on Notes tab
      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Sample referee');
      await tester.pumpAndSettle();

      // Scroll Notes ListView down
      final listFinder = find.byType(ListView).first;
      await tester.drag(listFinder, const Offset(0, -400));
      await tester.pumpAndSettle();
      final listScrollController = tester.widget<ListView>(listFinder).controller;
      final scrollableState = tester.state<ScrollableState>(
        find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
      );
      final initialOffset = scrollableState.position.pixels;
      expect(initialOffset, greaterThan(0));
      expect(listScrollController, isNull); // Sanity: ListView uses internal PrimaryScrollController/position

      // Compact -> Medium
      setViewport(tester, const Size(800, 800));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 2);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'Sample referee');
      final mediumOffset = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;
      expect(mediumOffset, greaterThan(0));

      // Medium -> Large
      setViewport(tester, const Size(1280, 800));
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).extended, isTrue);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 2);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'Sample referee');
      final largeOffset = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;
      expect(largeOffset, greaterThan(0));

      // Large -> Compact
      setViewport(tester, const Size(400, 800));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'Sample referee');
      final compactOffset = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;
      expect(compactOffset, greaterThan(0));
    });

    testWidgets('renders without overflow on short landscape (640x360) and 2.0x text scale', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      setViewport(tester, const Size(640, 360));
      await tester.pumpWidget(buildWorkspace());
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final size in const [Size(800, 800), Size(1280, 800)]) {
        setViewport(tester, size);
        await tester.pumpWidget(
          buildWorkspace(textScaler: const TextScaler.linear(2.0)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Add Note FAB stays unobstructed and to the right of NavigationRail on Notes tab', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in const [Size(400, 800), Size(800, 800), Size(1280, 800)]) {
        setViewport(tester, size);
        await tester.pumpWidget(buildWorkspace(initialTabIndex: 2));
        await tester.pumpAndSettle();

        final fabFinder = find.widgetWithText(FloatingActionButton, 'Add Note');
        expect(fabFinder, findsOneWidget);

        if (size.width >= WindowBreakpoints.medium) {
          final railRect = tester.getRect(find.byType(NavigationRail));
          final fabRect = tester.getRect(fabFinder);
          expect(fabRect.left, greaterThan(railRect.right));
        }

        // Verify FAB is unobstructed and tappable
        await tester.tap(fabFinder);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('save_note_button')), findsOneWidget);
        Navigator.of(tester.element(find.byKey(const ValueKey('save_note_button')))).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('keyboard Tab traversal visits all NavigationRail items sequentially before content body', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final config in const [
        (size: Size(800, 800), expectedRailStops: 5),
        (size: Size(1280, 800), expectedRailStops: 6), // toggle + 5 destinations
      ]) {
        setViewport(tester, config.size);
        await tester.pumpWidget(buildWorkspace(initialTabIndex: 2));
        await tester.pumpAndSettle();

        // Focus the first focusable item in the rail
        final railFinder = find.byType(NavigationRail);
        final railRect = tester.getRect(railFinder);
        final focusScope = FocusManager.instance.rootScope;
        final railNodes = focusScope.traversalDescendants.where((node) {
          final ctx = node.context;
          if (ctx == null) return false;
          final renderBox = ctx.findRenderObject();
          if (renderBox is! RenderBox || !renderBox.hasSize) return false;
          final center = renderBox.localToGlobal(renderBox.size.center(Offset.zero));
          return railRect.contains(center);
        }).toList();
        expect(railNodes.length, config.expectedRailStops);

        // Start from the topmost focusable widget in the rail (toggle at >=1200dp, Matches at 800dp)
        railNodes.sort((a, b) {
          final aBox = a.context!.findRenderObject()! as RenderBox;
          final bBox = b.context!.findRenderObject()! as RenderBox;
          return aBox
              .localToGlobal(Offset.zero)
              .dy
              .compareTo(bBox.localToGlobal(Offset.zero).dy);
        });
        railNodes.first.requestFocus();
        await tester.pump();

        var enteredBody = false;
        var railStopsVisited = 0;

        for (var i = 0; i < config.expectedRailStops + 4; i++) {
          final current = FocusManager.instance.primaryFocus;
          expect(current, isNotNull);
          final box = current!.context?.findRenderObject() as RenderBox?;
          final inRail = box != null &&
              box.hasSize &&
              railRect.contains(box.localToGlobal(box.size.center(Offset.zero)));

          if (inRail) {
            expect(
              enteredBody,
              isFalse,
              reason: 'Tab focus jumped back into NavigationRail after entering body at ${config.size}',
            );
            railStopsVisited++;
          } else {
            enteredBody = true;
            break;
          }

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }

        expect(
          railStopsVisited,
          config.expectedRailStops,
          reason: 'Expected ${config.expectedRailStops} sequential rail Tab stops at ${config.size}',
        );
        expect(enteredBody, isTrue);
      }
    });

    testWidgets('collapsed and extended NavigationRail meet WCAG contrast and tap-target guidelines in Light & Dark themes', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final handle = tester.ensureSemantics();
      try {
        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          for (final size in const [Size(800, 800), Size(1280, 800)]) {
            setViewport(tester, size);
            await tester.pumpWidget(buildWorkspace(theme: theme));
            await tester.pumpAndSettle();

            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          }
        }
      } finally {
        handle.dispose();
      }
    });
  });
}
