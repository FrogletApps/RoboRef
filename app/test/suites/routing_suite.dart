import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roboref/core/l10n/l10n.dart';
import 'package:roboref/core/routing/app_router.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/home/screens/share_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/settings/screens/privacy_policy_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppRoutes & AppRouter.parseRoute', () {
    test('parses root and top-level static routes cleanly', () {
      expect(AppRouter.parseRoute('/').kind, AppRouteKind.home);
      expect(AppRouter.parseRoute('/').canonicalPath, '/');
      expect(AppRouter.parseRoute('').kind, AppRouteKind.home);
      expect(AppRouter.parseRoute(null).kind, AppRouteKind.home);

      expect(AppRouter.parseRoute('/events').kind, AppRouteKind.events);
      expect(AppRouter.parseRoute('/events/').canonicalPath, '/events');

      expect(AppRouter.parseRoute('/share').kind, AppRouteKind.share);
      expect(AppRouter.parseRoute('/SHARE').canonicalPath, '/share');

      expect(AppRouter.parseRoute('/settings').kind, AppRouteKind.settings);
      expect(AppRouter.parseRoute('/changelog').kind, AppRouteKind.changelog);
      expect(AppRouter.parseRoute('/ChangeLog/').canonicalPath, '/changelog');

      expect(AppRouter.parseRoute('/privacy').kind, AppRouteKind.privacy);
      expect(AppRouter.parseRoute('/rules').kind, AppRouteKind.rules);
    });

    test('hides /changelog only on native iOS', () {
      expect(
        AppRouter.isChangelogAvailable(isWeb: false, targetPlatform: TargetPlatform.iOS),
        isFalse,
      );
      expect(
        AppRouter.isChangelogAvailable(isWeb: true, targetPlatform: TargetPlatform.iOS),
        isTrue,
      );
      expect(
        AppRouter.isChangelogAvailable(isWeb: false, targetPlatform: TargetPlatform.android),
        isTrue,
      );

      final nativeIos = AppRouter.parseRoute(
        '/changelog',
        isWeb: false,
        targetPlatform: TargetPlatform.iOS,
      );
      expect(nativeIos.kind, AppRouteKind.home);
      expect(nativeIos.canonicalPath, '/');

      final iosWeb = AppRouter.parseRoute(
        '/changelog',
        isWeb: true,
        targetPlatform: TargetPlatform.iOS,
      );
      expect(iosWeb.kind, AppRouteKind.changelog);
      expect(iosWeb.canonicalPath, '/changelog');

      final android = AppRouter.parseRoute(
        '/changelog',
        isWeb: false,
        targetPlatform: TargetPlatform.android,
      );
      expect(android.kind, AppRouteKind.changelog);
      expect(android.canonicalPath, '/changelog');
    });

    test('parses event workspace routes with SKU, tab, and joinShare query', () {
      final base = AppRouter.parseRoute('/event/re-v5rc-26-0042');
      expect(base.kind, AppRouteKind.eventWorkspace);
      expect(base.sku, 'RE-V5RC-26-0042');
      expect(base.tabIndex, 0);
      expect(base.canonicalPath, '/event/RE-V5RC-26-0042');

      final teams = AppRouter.parseRoute('/event/re-v5rc-26-0042/teams');
      expect(teams.kind, AppRouteKind.eventWorkspace);
      expect(teams.sku, 'RE-V5RC-26-0042');
      expect(teams.tabIndex, 1);
      expect(teams.canonicalPath, '/event/RE-V5RC-26-0042/teams');

      final notes = AppRouter.parseRoute('/event/RE-V5RC-26-0042/notes');
      expect(notes.tabIndex, 2);
      expect(notes.canonicalPath, '/event/RE-V5RC-26-0042/notes');

      final rules = AppRouter.parseRoute('/event/RE-V5RC-26-0042/rules');
      expect(rules.tabIndex, 3);
      expect(rules.canonicalPath, '/event/RE-V5RC-26-0042/rules');

      final manage = AppRouter.parseRoute('/event/RE-V5RC-26-0042/manage?joinShare=abc123');
      expect(manage.tabIndex, 4);
      expect(manage.joinShare, 'ABC123');
      expect(manage.canonicalPath, '/event/RE-V5RC-26-0042/manage');

      // Unknown tab defaults to matches (index 0)
      final unknownTab = AppRouter.parseRoute('/event/RE-V5RC-26-0042/unknown');
      expect(unknownTab.tabIndex, 0);
      expect(unknownTab.canonicalPath, '/event/RE-V5RC-26-0042');
    });

    test('falls back to home for unknown paths or missing event SKU', () {
      expect(AppRouter.parseRoute('/does-not-exist').kind, AppRouteKind.home);
      expect(AppRouter.parseRoute('/event').kind, AppRouteKind.home);
      expect(AppRouter.parseRoute('/event/').kind, AppRouteKind.home);
    });

    test('AppRoutes.eventPath builds canonical event paths', () {
      expect(AppRoutes.eventPath('re-v5rc-26-0042'), '/event/RE-V5RC-26-0042');
      expect(AppRoutes.eventPath('re-v5rc-26-0042', tabIndex: 0), '/event/RE-V5RC-26-0042');
      expect(AppRoutes.eventPath('re-v5rc-26-0042', tabIndex: 1), '/event/RE-V5RC-26-0042/teams');
      expect(AppRoutes.eventPath('re-v5rc-26-0042', tabIndex: 2), '/event/RE-V5RC-26-0042/notes');
      expect(AppRoutes.eventPath('re-v5rc-26-0042', tabIndex: 3), '/event/RE-V5RC-26-0042/rules');
      expect(AppRoutes.eventPath('re-v5rc-26-0042', tabIndex: 4), '/event/RE-V5RC-26-0042/manage');
      expect(AppRoutes.eventPath(''), '/');
    });

    test('onGenerateInitialRoutes returns single Home route for / and stacked routes for deep paths', () {
      final rootRoutes = AppRouter.onGenerateInitialRoutes('/');
      expect(rootRoutes.length, 1);
      expect(rootRoutes.first.settings.name, '/');

      final changelogRoutes = AppRouter.onGenerateInitialRoutes('/changelog');
      expect(changelogRoutes.length, 2);
      expect(changelogRoutes[0].settings.name, '/');
      expect(changelogRoutes[1].settings.name, '/changelog');

      final eventRoutes = AppRouter.onGenerateInitialRoutes('/event/RE-V5RC-26-0042/teams');
      expect(eventRoutes.length, 2);
      expect(eventRoutes[0].settings.name, '/');
      expect(eventRoutes[1].settings.name, '/event/RE-V5RC-26-0042/teams');
    });
  });

  group('AppRouter Widget Navigation', () {
    late SharedPreferences prefs;
    late AppDatabase db;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());
      HomeScreen.resetDeepLinkCheckForTesting();
    });

    tearDown(() async {
      await db.close();
    });

    Widget buildRoutedApp(String initialRoute, {AppRouterDelegate? delegate}) {
      return ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: AppRouter.createConfig(
            initialPath: initialRoute,
            delegate: delegate,
          ),
        ),
      );
    }

    test('AppTheme left-aligns AppBar titles in light and dark themes', () {
      expect(AppTheme.lightTheme.appBarTheme.centerTitle, isFalse);
      expect(AppTheme.darkTheme.appBarTheme.centerTitle, isFalse);
    });

    testWidgets('opens /changelog directly without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/changelog'));
      await tester.pumpAndSettle();
      expect(find.byType(ChangeLogScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets(
      'redirects /changelog deep link to HomeScreen on native iOS',
      (tester) async {
        final delegate = AppRouterDelegate();
        addTearDown(delegate.dispose);
        await tester.pumpWidget(buildRoutedApp('/changelog', delegate: delegate));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(ChangeLogScreen), findsNothing);
        expect(delegate.currentConfiguration.canonicalPath, '/');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('opens /privacy directly without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/privacy'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('opens /share directly without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/share'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('opens /settings directly without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('opens /events directly with clickable RoboRef logo and no Back button', (tester) async {
      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/events', delegate: delegate));
      await tester.pumpAndSettle();
      expect(find.byType(EventSelectionScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      final logoButton = find.byKey(const ValueKey('roboref_header_logo_button'));
      expect(logoButton, findsOneWidget);

      await tester.tap(logoButton);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(delegate.currentConfiguration.canonicalPath, '/');
    });

    testWidgets('opens /rules directly without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/rules'));
      await tester.pumpAndSettle();
      expect(find.byType(RulesScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('opens /event/<SKU>/teams directly on Teams tab without Back button', (tester) async {
      await tester.pumpWidget(buildRoutedApp('/event/RE-V5RC-26-0042/teams'));
      await tester.pump();
      final workspace = tester.widget<EventWorkspaceScreen>(
        find.byType(EventWorkspaceScreen),
      );
      expect(workspace.initialSku, 'RE-V5RC-26-0042');
      expect(workspace.initialTabIndex, 1);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('EventWorkspaceScreen AppBar hides event name and left-aligns Rules version', (tester) async {
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-0042',
          name: 'Very Long Tournament Name That Should Not Be In Header',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-19',
          endDate: '2026-12-20',
          updatedAt: 1000,
        ),
      );

      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/event/RE-V5RC-26-0042', delegate: delegate));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Very Long Tournament Name That Should Not Be In Header'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Match Schedule')),
        findsOneWidget,
      );

      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();

      final appBarTitle = tester.widget<AppBar>(find.byType(AppBar)).title;
      expect(appBarTitle, isA<Column>());
      expect((appBarTitle! as Column).crossAxisAlignment, CrossAxisAlignment.start);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Game Rules Summary')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Version 2.2')),
        findsOneWidget,
      );
    });

    testWidgets('EventWorkspaceScreen AppBar uses Icons.refresh on Matches, Teams, and Notes tabs', (tester) async {
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-0042',
          name: 'Icon Consistency Event',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-19',
          endDate: '2026-12-20',
          updatedAt: 1000,
        ),
      );

      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/event/RE-V5RC-26-0042', delegate: delegate));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final appBarFinder = find.byType(AppBar);

      // Matches tab
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.refresh)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.sync)),
        findsNothing,
      );

      // Teams tab
      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.refresh)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.sync)),
        findsNothing,
      );

      // Notes tab
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.refresh)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBarFinder, matching: find.byIcon(Icons.sync)),
        findsNothing,
      );
    });

    testWidgets('supports Web Back/Forward history across top-level pages', (tester) async {
      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/', delegate: delegate));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);

      // Home -> Settings -> ChangeLog
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(delegate.currentConfiguration.canonicalPath, '/settings');

      delegate.push('/changelog');
      await tester.pumpAndSettle();
      expect(find.byType(ChangeLogScreen), findsOneWidget);
      expect(delegate.currentConfiguration.canonicalPath, '/changelog');

      // Browser Back: ChangeLog -> Settings -> Home
      await delegate.setNewRoutePath(AppRouter.parseRoute('/settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Browser Forward: Home -> Settings -> ChangeLog
      await delegate.setNewRoutePath(AppRouter.parseRoute('/settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/changelog'));
      await tester.pumpAndSettle();
      expect(find.byType(ChangeLogScreen), findsOneWidget);
    });

    testWidgets('supports Web Back/Forward and mobile popRoute across event tabs and overlays', (tester) async {
      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/', delegate: delegate));
      await tester.pumpAndSettle();

      // Home -> Event Matches -> Teams -> Notes
      delegate.push('/event/RE-V5RC-26-0042');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(EventWorkspaceScreen), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

      await tester.tap(find.text('Teams'));
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
      expect(delegate.currentConfiguration.canonicalPath, '/event/RE-V5RC-26-0042/teams');

      await tester.tap(find.text('Notes'));
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
      expect(delegate.currentConfiguration.canonicalPath, '/event/RE-V5RC-26-0042/notes');

      // Browser Back: Notes -> Teams -> Matches -> Home
      await delegate.setNewRoutePath(AppRouter.parseRoute('/event/RE-V5RC-26-0042/teams'));
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/event/RE-V5RC-26-0042'));
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Browser Forward: Home -> Matches -> Teams -> Notes
      await delegate.setNewRoutePath(AppRouter.parseRoute('/event/RE-V5RC-26-0042'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/event/RE-V5RC-26-0042/teams'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);

      await delegate.setNewRoutePath(AppRouter.parseRoute('/event/RE-V5RC-26-0042/notes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);

      // Open an imperative dialog and verify popRoute closes dialog BEFORE popping tab
      showDialog<void>(
        context: delegate.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(title: Text('Temp Dialog')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Temp Dialog'), findsOneWidget);

      expect(await delegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Temp Dialog'), findsNothing);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);

      // Mobile native back steps through visited tabs: Notes -> Teams -> Matches -> Home
      expect(await delegate.popRoute(), isTrue);
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);

      expect(await delegate.popRoute(), isTrue);
      await tester.pump();
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

      expect(await delegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // At Home, popRoute returns false so OS exits/handles normally
      expect(await delegate.popRoute(), isFalse);
    });

    testWidgets('AppRouter.goHome returns cleanly to Home from nested event tab', (tester) async {
      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/event/RE-V5RC-26-0042/manage', delegate: delegate));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(EventWorkspaceScreen), findsOneWidget);
      final manageButton = find.byKey(const ValueKey('manage_switch_event_button'));
      expect(manageButton, findsOneWidget);

      await tester.tap(manageButton);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(delegate.currentConfiguration.canonicalPath, '/');
    });

    testWidgets('HomeScreen uses standard AppBar with RoboRef.app, logo, and exclusive LOCAL badge', (tester) async {
      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);
      await tester.pumpWidget(buildRoutedApp('/', delegate: delegate));
      await tester.pumpAndSettle();

      final appBar = find.byType(AppBar);
      expect(appBar, findsOneWidget);
      expect(
        find.descendant(
          of: appBar,
          matching: find.byKey(const ValueKey('roboref_header_logo_button')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: appBar,
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.textSpan != null && w.textSpan!.toPlainText() == 'RoboRef.app',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.text('LOCAL')),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Container && w.constraints != null && w.constraints!.minHeight == 56,
        ),
        findsNothing,
      );

      final routeTypes = <String, Type>{
        '/events': EventSelectionScreen,
        '/settings': SettingsScreen,
        '/share': ShareScreen,
        '/changelog': ChangeLogScreen,
        '/privacy': PrivacyPolicyScreen,
        '/rules': RulesScreen,
        '/event/RE-V5RC-26-0042/teams': EventWorkspaceScreen,
      };

      for (final entry in routeTypes.entries) {
        final path = entry.key;
        delegate.push(path);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        final screenAppBar = find.descendant(
          of: find.byType(entry.value),
          matching: find.byType(AppBar),
        );
        expect(screenAppBar, findsOneWidget, reason: 'Expected AppBar on $path');
        expect(
          find.descendant(of: screenAppBar, matching: find.text('LOCAL')),
          findsNothing,
          reason: 'LOCAL badge should be exclusive to the HomeScreen header (checked $path)',
        );
        expect(
          find.descendant(
            of: screenAppBar,
            matching: find.byKey(const ValueKey('roboref_header_logo_button')),
          ),
          findsOneWidget,
          reason: 'RoboRef header logo should appear on $path',
        );
      }
    });

    testWidgets('tapping left RoboRef header logo returns home from all non-home pages', (tester) async {
      final routes = <String, Type>{
        '/events': EventSelectionScreen,
        '/settings': SettingsScreen,
        '/share': ShareScreen,
        '/changelog': ChangeLogScreen,
        '/privacy': PrivacyPolicyScreen,
        '/rules': RulesScreen,
        '/event/RE-V5RC-26-0042/teams': EventWorkspaceScreen,
      };

      for (final entry in routes.entries) {
        final delegate = AppRouterDelegate();
        addTearDown(delegate.dispose);
        await tester.pumpWidget(buildRoutedApp(entry.key, delegate: delegate));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(entry.value), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('roboref_header_logo_button')));
        await tester.pumpAndSettle();
        expect(
          find.byType(HomeScreen),
          findsOneWidget,
          reason: 'Tapping header logo on ${entry.key} should navigate to HomeScreen',
        );
        expect(delegate.currentConfiguration.canonicalPath, '/');
      }
    });
  });
}
