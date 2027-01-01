import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/matches/state/match_controller.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/features/teams/state/team_controller.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/core/utils/sku_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase testDb;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
  });

  tearDown(() async {
    await testDb.close();
  });

  group('MatchScheduleScreen experimental features gating', () {
    testWidgets('hides import buttons when experimentalFeaturesEnabled is false', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: MatchScheduleScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Load / Import Schedule'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Fetch or Import Schedule'), findsNothing);
      expect(find.text('No match schedule has been loaded yet.'), findsOneWidget);
    });

    testWidgets('shows import buttons when experimentalFeaturesEnabled is true', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: MatchScheduleScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Load / Import Schedule'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Fetch or Import Schedule'), findsOneWidget);
    });
  });

  group('TeamListScreen experimental features gating', () {
    testWidgets('hides Load / Import Teams button when experimentalFeaturesEnabled is false', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: TeamListScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Load / Import Teams'), findsNothing);
    });

    testWidgets('shows Load / Import Teams button when experimentalFeaturesEnabled is true', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: TeamListScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Load / Import Teams'), findsOneWidget);
    });
  });

  group('EventWorkspaceScreen experimental features gating', () {
    testWidgets('hides header import buttons across tabs when experimentalFeaturesEnabled is false', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // In Matches tab (index 0)
      expect(find.byTooltip('Load / Import Schedule'), findsNothing);

      // Switch to Teams tab (index 1)
      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Teams'), findsNothing);
    });

    testWidgets('shows header import buttons across tabs when experimentalFeaturesEnabled is true', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // In Matches tab (index 0)
      expect(find.byTooltip('Load / Import Schedule'), findsOneWidget);

      // Switch to Teams tab (index 1)
      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Teams'), findsOneWidget);
    });
  });

  group('SettingsScreen Experimental Features Flow', () {
    testWidgets('toggles Event Data Import and Language Toggle directly under Debug Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': false,
        'debug_show_language_toggle': false,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify initial state: both toggles are under Debug Mode and unchecked
      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Experimental Features - Test/Local only'), findsNothing);
      final importCheckboxFinder = find.byKey(const ValueKey('debug_event_data_import_checkbox'));
      final languageCheckboxFinder = find.byKey(const ValueKey('debug_show_language_toggle_checkbox'));
      expect(importCheckboxFinder, findsOneWidget);
      expect(languageCheckboxFinder, findsOneWidget);
      expect(find.text('Enable Event Data Import (Experimental)'), findsOneWidget);
      expect(find.text('Show Language Toggle (Experimental)'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(importCheckboxFinder).value, isFalse);
      expect(tester.widget<CheckboxListTile>(languageCheckboxFinder).value, isFalse);
      expect(find.text('Import Event Data (TM CSV)'), findsNothing);
      expect(find.text('Language'), findsNothing);

      // Tap Event Data Import checkbox to enable immediately (no warning dialog)
      await tester.tap(importCheckboxFinder);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.widget<CheckboxListTile>(importCheckboxFinder).value, isTrue);
      expect(find.text('Import Event Data (TM CSV)'), findsOneWidget);
      expect(find.text('Language'), findsNothing);

      // Untick disables immediately
      await tester.tap(importCheckboxFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(importCheckboxFinder).value, isFalse);
      expect(find.text('Import Event Data (TM CSV)'), findsNothing);
      expect(find.text('Language'), findsNothing);

      // Tap Language Toggle checkbox to enable immediately (no warning dialog)
      await tester.tap(languageCheckboxFinder);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.widget<CheckboxListTile>(languageCheckboxFinder).value, isTrue);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Import Event Data (TM CSV)'), findsNothing);

      // Untick disables immediately
      await tester.tap(languageCheckboxFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(languageCheckboxFinder).value, isFalse);
      expect(find.text('Language'), findsNothing);
      expect(find.text('Import Event Data (TM CSV)'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('hides experimental features toggles and Language dropdown in live / production releases', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'experimental_features_enabled': true,
        'debug_show_language_toggle': true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debug Mode - Test/Local only'), findsNothing);
      expect(find.text('Enable Event Data Import (Experimental)'), findsNothing);
      expect(find.text('Show Language Toggle (Experimental)'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Import Event Data'), findsNothing);
      expect(find.text('Language'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('shows experimental toggles under Debug Mode in test deployments', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Experimental Features - Test/Local only'), findsNothing);
      expect(find.text('Enable Event Data Import (Experimental)'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_event_data_import_checkbox')), findsOneWidget);
      expect(find.text('Show Language Toggle (Experimental)'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_show_language_toggle_checkbox')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('shows experimental toggles under Debug Mode in local deployments', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
          ],
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Experimental Features - Test/Local only'), findsNothing);
      expect(find.text('Enable Event Data Import (Experimental)'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_event_data_import_checkbox')), findsOneWidget);
      expect(find.text('Show Language Toggle (Experimental)'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_show_language_toggle_checkbox')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('hides experimental import buttons across screens when Emulate Live is enabled', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'TEST-SKU',
        'experimental_features_enabled': true,
        'debug_emulate_live': true,
      });
      final prefs = await SharedPreferences.getInstance();

      // MatchScheduleScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('emulate_live_match_scope'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: MatchScheduleScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Schedule'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Fetch or Import Schedule'), findsNothing);

      // TeamListScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('emulate_live_team_scope'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: TeamListScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Teams'), findsNothing);

      // EventWorkspaceScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('emulate_live_workspace_scope'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(testDb),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            activeTournamentMatchesProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentTeamsProvider.overrideWith((ref) => Stream.value([])),
            activeTournamentNotesProvider.overrideWith((ref) => Stream.value([])),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Schedule'), findsNothing);
      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Load / Import Teams'), findsNothing);
    });
  });
}
