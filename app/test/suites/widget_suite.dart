import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roboref/main.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('RoboRefApp Hierarchical Navigation test (Home Hub -> Event Workspace)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(480, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'current_sku': 'TEST-SKU-2026',
      'referee_name': 'Test Referee',
      'device_id': 'test-device-uuid',
      'server_url': 'http://127.0.0.1:8080',
    });

    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );

    final mockHttpClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id': 1,
              'sku': 'RE-V5RC-26-4487',
              'name': '2026 Regional Tournament',
              'program': {'code': 'V5RC'},
              'start': '2026-08-22T00:00:00Z',
              'end': '2026-08-23T00:00:00Z',
              'location': {'city': 'Beijing'},
            }
          ]
        }),
        200,
      );
    });

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(testDb),
        syncSettingsHttpClientProvider.overrideWithValue(mockHttpClient),
        vexEventsClientProvider.overrideWithValue(
          VexEventsClient(
            client: mockHttpClient,
            serverUrl: 'http://127.0.0.1:8080',
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RoboRefApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Home Screen has NO bottom navigation bar
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Notes'), findsNothing);
    expect(find.text('Matches'), findsNothing);
    expect(find.text('Teams'), findsNothing);

    // Verify Home Screen quick actions and primary action
    expect(find.text('Change Log'), findsNothing);
    expect(find.text('Share RoboRef'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget); // In Quick Actions
    expect(find.text('Add a new event'), findsOneWidget);
    expect(find.text('Recent Tournaments'), findsNothing);
    expect(find.text('Browse All'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Welcome to RoboRef!'), findsOneWidget);

    // Test navigating to Event Selection Screen
    await tester.tap(find.text('Add a new event'));
    await tester.pumpAndSettle();

    expect(find.text('Pick An Event'), findsOneWidget);
    expect(find.byKey(const ValueKey('toggle_search_event_selection')), findsOneWidget);
    expect(find.text('Search for events'), findsNothing);

    // Test selecting a live event
    expect(find.text('RE-V5RC-26-4487'), findsOneWidget);
    await tester.tap(find.text('RE-V5RC-26-4487'));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    // Verify selecting an event immediately navigates to the Event Workspace displaying the 5 tabs in order
    expect(find.byType(NavigationBar), findsOneWidget);
    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navBar.selectedIndex, 0); // Matches is default tab (index 0)
    expect(navBar.destinations.length, 5);
    expect((navBar.destinations[0] as NavigationDestination).label, 'Matches');
    expect((navBar.destinations[1] as NavigationDestination).label, 'Teams');
    expect((navBar.destinations[2] as NavigationDestination).label, 'Notes');
    expect((navBar.destinations[3] as NavigationDestination).label, 'Rules');
    expect((navBar.destinations[4] as NavigationDestination).label, 'Settings');
    final settingsDest = navBar.destinations[4] as NavigationDestination;
    expect((settingsDest.icon as Icon).icon, Icons.settings_outlined);
    expect((settingsDest.selectedIcon as Icon).icon, Icons.settings);

    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Match Schedule')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('2026 Regional Tournament')),
      findsNothing,
    );
    expect(find.byTooltip('Back'), findsNothing);

    // Test switching to Settings tab in Event Workspace
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Settings')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Settings')),
      findsOneWidget,
    );
    expect(find.text('Current Event'), findsOneWidget);
    expect(find.byKey(const ValueKey('manage_connected_event_card')), findsOneWidget);
    expect(find.text('2026 Regional Tournament'), findsOneWidget);
    expect(find.text('RE-V5RC-26-4487'), findsOneWidget);
    expect(find.byKey(const ValueKey('manage_switch_event_button')), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Current Event')).dy,
      lessThan(tester.getTopLeft(find.text('Appearance')).dy),
    );
    expect(find.text('Event Information'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('manage_connected_event_card')),
        matching: find.byKey(const ValueKey('manage_vex_events_button')),
      ),
      findsOneWidget,
    );
    expect(find.text('VEX Events Page'), findsOneWidget);
    expect(find.text('About RoboRef'), findsOneWidget);
    expect(find.text('Current Version'), findsOneWidget);
    expect(find.text('Change Log'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);

    // Switch to Rules tab to verify Game Rules Summary header and Version 2.2 subtitle
    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    expect(find.text('Game Rules Summary'), findsOneWidget);
    expect(find.text('Version 2.2'), findsOneWidget);

    // Switch back to Matches tab
    await tester.tap(find.text('Matches'));
    await tester.pumpAndSettle();

    // Navigate back through visited tabs using the system back gesture, then return via Switch Event
    final router = Router.of(tester.element(find.byType(NavigationBar)));
    await router.routerDelegate.popRoute(); // Matches -> Rules
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);

    await router.routerDelegate.popRoute(); // Rules -> Settings
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);

    await tester.tap(find.byKey(const ValueKey('manage_switch_event_button')));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    // Verify returning to home and recent list displays the selected tournament with header
    expect(find.text('Recent Tournaments'), findsOneWidget);
    expect(find.widgetWithText(Card, 'RE-V5RC-26-4487'), findsOneWidget);
    expect(find.text('ACTIVE'), findsNothing);
    expect(find.text('Welcome to RoboRef!'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing); // Back on Home screen without bottom nav

    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
