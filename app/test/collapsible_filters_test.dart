import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/state/filter_visibility_controller.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/l10n/app_localizations.dart';

class _FakeShareController extends ShareController {
  @override
  EventShareState build() => const EventShareState(
        sku: 'RE-V5RC-26-4487',
        isShared: false,
      );

  @override
  Future<void> loadEventShareState(String sku) async {}

  @override
  Future<void> refreshShareStatus(String sku) async {}
}

Future<void> _expectAccessibilityGuidelines(WidgetTester tester) async {
  final handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  } finally {
    handle.dispose();
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('EventFiltersVisibilityNotifier Unit Tests', () {
    test('defaults search hidden and filters shown, toggles independently, persists in SharedPreferences, and restores in fresh container', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container1 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container1.dispose);

      expect(
        container1.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: true,
          isFiltersMinimized: false,
        ),
      );
      final notifier = container1.read(eventHeaderVisibilityProvider.notifier);

      notifier.toggleSearch();
      expect(
        container1.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: false,
          isFiltersMinimized: false,
        ),
      );
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keySearchMinimized), isFalse);
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keyFiltersMinimized), isNull);

      notifier.toggleFilters();
      expect(
        container1.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: false,
          isFiltersMinimized: true,
        ),
      );
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keyFiltersMinimized), isTrue);

      // Verify restoration in a fresh container
      final container2 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container2.dispose);
      expect(
        container2.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: false,
          isFiltersMinimized: true,
        ),
      );

      container2.read(eventHeaderVisibilityProvider.notifier).setSearchMinimized(true);
      expect(
        container2.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: true,
          isFiltersMinimized: true,
        ),
      );
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keySearchMinimized), isTrue);
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keyFiltersMinimized), isTrue);

      container2.read(eventHeaderVisibilityProvider.notifier).setFiltersMinimized(false);
      expect(
        container2.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: true,
          isFiltersMinimized: false,
        ),
      );
      expect(prefs.getBool(EventFiltersVisibilityNotifier.keyFiltersMinimized), isFalse);
    });

    test('handles missing sharedPreferencesProvider gracefully without throwing', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: true,
          isFiltersMinimized: false,
        ),
      );
      container.read(eventHeaderVisibilityProvider.notifier).toggleSearch();
      expect(
        container.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: false,
          isFiltersMinimized: false,
        ),
      );
      container.read(eventHeaderVisibilityProvider.notifier).toggleFilters();
      expect(
        container.read(eventHeaderVisibilityProvider),
        const EventHeaderVisibilityState(
          isSearchMinimized: false,
          isFiltersMinimized: true,
        ),
      );
    });
  });

  group('Pick An Event Independent Search & Filters Toggle Tests', () {
    testWidgets('Search sits left of Filters, each toggles only its own section, badges reflect active state, and empty-state restores each', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final testDb = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );
      addTearDown(() async => testDb.close());

      final now = DateTime.now();
      final day = now.add(const Duration(days: 1)).toIso8601String();
      final mockHttpClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 1,
                'sku': 'RE-V5-1',
                'name': 'Texas Regional',
                'program': {'code': 'V5RC'},
                'start': day,
                'end': day,
                'location': {
                  'city': 'Austin',
                  'region': 'Texas',
                  'country': 'United States',
                },
              },
              {
                'id': 2,
                'sku': 'RE-IQ-2',
                'name': 'Dallas Classic',
                'program': {'code': 'VIQRC'},
                'start': day,
                'end': day,
                'location': {
                  'city': 'Dallas',
                  'region': 'Texas',
                  'country': 'United States',
                },
              },
            ],
          }),
          200,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            vexEventsClientProvider.overrideWithValue(
              VexEventsClient(
                client: mockHttpClient,
                serverUrl: 'https://test.roboref.app',
              ),
            ),
            eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EventSelectionScreen(),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      // Search button sits to the left of Filters button in the AppBar
      final searchToggleFinder =
          find.byKey(const ValueKey('toggle_search_event_selection'));
      final filtersToggleFinder =
          find.byKey(const ValueKey('toggle_filters_event_selection'));
      expect(searchToggleFinder, findsOneWidget);
      expect(filtersToggleFinder, findsOneWidget);
      expect(
        tester.getTopLeft(searchToggleFinder).dx,
        lessThan(tester.getTopLeft(filtersToggleFinder).dx),
      );

      // By default on Pick An Event, search is hidden and filters are shown
      expect(find.byType(TextField), findsNothing);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsOneWidget);

      // Tap Search to reveal the search box
      await tester.tap(searchToggleFinder);
      await tester.pumpAndSettle();

      // Verify updated search hint and expanded controls
      expect(find.text('Search for events'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsOneWidget);
      final expandedListTop = tester.getTopLeft(find.byType(ListView)).dy;

      // Activate V5RC filter and type a search query
      await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Texas');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('RE-V5-1'), findsOneWidget);
      expect(find.text('RE-IQ-2'), findsNothing);

      // 1. Clicking Search hides ONLY the TextField while FilterChips stay visible
      await tester.tap(searchToggleFinder);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsOneWidget);
      expect(
        find.descendant(of: searchToggleFinder, matching: find.byType(Badge)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: filtersToggleFinder, matching: find.byType(Badge)),
        findsNothing,
      );

      // 2. Clicking Filters hides FilterChips too -> both hidden, ListView moves up, Filters shows count badge 1
      await tester.tap(filtersToggleFinder);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsNothing);
      final minimizedListTop = tester.getTopLeft(find.byType(ListView)).dy;
      expect(minimizedListTop, lessThan(expandedListTop - 60));

      final filtersBadge = tester.widget<Badge>(
        find.descendant(of: filtersToggleFinder, matching: find.byType(Badge)),
      );
      expect(filtersBadge.label, isA<Text>().having((t) => t.data, 'text', '1'));

      // 3. Clicking Search shows ONLY TextField (preserving query) while FilterChips stay hidden
      await tester.tap(searchToggleFinder);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'Texas');

      // 4. Clicking Filters restores FilterChips (preserving V5RC selection)
      await tester.tap(filtersToggleFinder);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsOneWidget);
      expect(
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'V5RC')).selected,
        isTrue,
      );

      // 5. Enter non-matching query, hide both, and verify empty-state Show search & Show filters restore independently
      await tester.enterText(find.byType(TextField), 'NONEXISTENT_QUERY_XYZ');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(searchToggleFinder);
      await tester.pumpAndSettle();
      await tester.tap(filtersToggleFinder);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(OutlinedButton, 'Show search'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Show filters'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Show search'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Show search'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Show filters'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Show filters'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'V5RC'), findsOneWidget);
    });
  });

  group('Non-Event Screens Search Hints, Teams & Notes Titles, & No Filter Toggle', () {
    testWidgets('Match, Teams, Notes, Rules, and EventWorkspace have no show/hide filter toggles and use updated hints/titles', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
      });
      final prefs = await SharedPreferences.getInstance();
      final testDb = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );
      addTearDown(() async => testDb.close());

      await testDb.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-4487',
          name: 'Signature Event',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-10-24T08:00:00Z',
          endDate: '2026-10-25T17:00:00Z',
          updatedAt: 1000,
        ),
      );

      void expectNoFilterToggles() {
        expect(find.byIcon(Icons.filter_list), findsNothing);
        expect(find.byIcon(Icons.filter_list_off), findsNothing);
        expect(find.byIcon(Icons.search_off), findsNothing);
      }

      // 1. Standalone MatchScheduleScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MatchScheduleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Search for matches'), findsOneWidget);
      expectNoFilterToggles();

      // 2. Standalone TeamListScreen -> title is "Teams" and hint is "Search for teams"
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('standalone_teams'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TeamListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Teams'), findsOneWidget);
      expect(find.text('Team Histories'), findsNothing);
      expect(find.text('Search for teams'), findsOneWidget);
      expectNoFilterToggles();

      // 3. Standalone IncidentLoggerScreen -> title is "Notes" (not "RoboRef") and hint is "Search for notes"
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('standalone_incidents'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: IncidentLoggerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Notes'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'RoboRef'), findsNothing);
      expect(find.text('Search for notes'), findsOneWidget);
      expectNoFilterToggles();

      // 4. Standalone RulesScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('standalone_rules'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: RulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Search for rules'), findsOneWidget);
      expectNoFilterToggles();

      // 5. EventWorkspaceScreen across tabs
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('workspace_check'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            shareControllerProvider.overrideWith(_FakeShareController.new),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectNoFilterToggles();

      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Teams'), findsOneWidget);
      expect(find.text('Team Histories'), findsNothing);
      expect(find.text('Search for teams'), findsOneWidget);
      expectNoFilterToggles();

      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Notes'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'RoboRef'), findsNothing);
      expect(find.text('Search for notes'), findsOneWidget);
      expectNoFilterToggles();

      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();
      expectNoFilterToggles();

      // Clean up polling timer before test exits
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
    });
  });

  group('Accessibility & 200% Text Scaling on EventSelectionScreen', () {
    testWidgets('EventSelectionScreen passes guidelines and 200% text scaling on 390x844 in light & dark themes when both Search and Filters are minimised with active badges', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'event_filter_programs': ['V5RC'],
      });
      final prefs = await SharedPreferences.getInstance();
      final testDb = AppDatabase.forTesting(
        DatabaseConnection(NativeDatabase.memory()),
      );
      addTearDown(() async => testDb.close());

      final mockHttpClient = MockClient(
        (_) async => http.Response(jsonEncode({'data': []}), 200),
      );

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(const SizedBox());
        await prefs.setBool(EventFiltersVisibilityNotifier.keySearchMinimized, false);
        await prefs.setBool(EventFiltersVisibilityNotifier.keyFiltersMinimized, false);

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('a11y_${theme.brightness.name}'),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseProvider.overrideWithValue(testDb),
              vexEventsClientProvider.overrideWithValue(
                VexEventsClient(
                  client: mockHttpClient,
                  serverUrl: 'https://test.roboref.app',
                ),
              ),
              eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
            ],
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const EventSelectionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Enter search query so both Search dot badge and Filters count badge render
        await tester.enterText(find.byType(TextField), 'Texas');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        // Minimise both Search and Filters via their respective buttons
        await tester.tap(
          find.byKey(const ValueKey('toggle_search_event_selection')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('toggle_filters_event_selection')),
        );
        await tester.pumpAndSettle();

        await _expectAccessibilityGuidelines(tester);

        // Verify 200% text scaling without overflow when minimised
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('a11y_${theme.brightness.name}_200'),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseProvider.overrideWithValue(testDb),
              vexEventsClientProvider.overrideWithValue(
                VexEventsClient(
                  client: mockHttpClient,
                  serverUrl: 'https://test.roboref.app',
                ),
              ),
              eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
            ],
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: const EventSelectionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason: 'EventSelectionScreen overflowed at 200% text scale when minimised (${theme.brightness.name})',
        );
      }
    });
  });
}
