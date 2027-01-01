import 'dart:async';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:roboref/core/utils/external_url_launcher.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:roboref/database/app_database.dart';
import 'package:roboref/main.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/settings/screens/local_server_picker_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('URI Helper & URL Normalization', () {
    test('buildHealthCheckUri formats candidate endpoints correctly', () {
      expect(
        buildHealthCheckUri('http://roboref.local:8080')?.toString(),
        equals('http://roboref.local:8080/api/health'),
      );
      expect(
        buildHealthCheckUri('http://localhost:8080')?.toString(),
        equals('http://localhost:8080/api/health'),
      );
      expect(
        buildHealthCheckUri('http://roboref.local:8080/')?.toString(),
        equals('http://roboref.local:8080/api/health'),
      );
      expect(
        buildHealthCheckUri('roboref.local:8080')?.toString(),
        equals('http://roboref.local:8080/api/health'),
      );
      expect(
        buildHealthCheckUri('https://test.roboref.app')?.toString(),
        equals('https://test.roboref.app/api/health'),
      );
      expect(
        buildHealthCheckUri('https://test.roboref.app/api/health')?.toString(),
        equals('https://test.roboref.app/api/health'),
      );
      expect(buildHealthCheckUri(''), isNull);
      expect(buildHealthCheckUri('   '), isNull);
      expect(
        buildVersionUri('https://test.roboref.app')?.toString(),
        equals('https://test.roboref.app/api/version'),
      );
      expect(
        buildVersionUri('https://test.roboref.app/api/version')?.toString(),
        equals('https://test.roboref.app/api/version'),
      );
      expect(buildVersionUri(''), isNull);
    });

    test('resolveDefaultServerUrl returns http://localhost:8080 for local environment', () {
      expect(
        resolveDefaultServerUrl(environment: AppEnvironment.local, isWeb: false),
        equals('http://localhost:8080'),
      );
    });

    test('resolveDefaultServerUrl returns https://test.roboref.app for test environment', () {
      expect(
        resolveDefaultServerUrl(environment: AppEnvironment.test, isWeb: false),
        equals('https://test.roboref.app'),
      );
    });

    test('resolveDefaultServerUrl returns https://roboref.app for production environment', () {
      expect(
        resolveDefaultServerUrl(environment: AppEnvironment.production, isWeb: false),
        equals('https://roboref.app'),
      );
      expect(
        resolveDefaultServerUrl(
          environment: AppEnvironment.production,
          isWeb: true,
          webOrigin: 'https://roboref.app',
        ),
        equals('https://roboref.app'),
      );
    });

    test('resolveDefaultServerUrl honors event-specific stored preferences over global preferences', () async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://roboref.app',
        'server_url_RE-V5RC-24-1234': 'http://192.168.1.99:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(
        resolveDefaultServerUrl(prefs: prefs, sku: 'RE-V5RC-24-1234'),
        equals('http://192.168.1.99:8080'),
      );
      expect(
        resolveDefaultServerUrl(prefs: prefs, sku: 'RE-V5RC-24-9999'),
        equals('https://roboref.app'),
      );
    });

    test('SyncSettingsNotifier updates and saves serverUrl per event SKU', () async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'SKU-A',
        'server_url_SKU-A': 'http://server-a.local:8080',
        'server_url_SKU-B': 'http://server-b.local:8080',
      });
      final testPrefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(testPrefs),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(syncSettingsProvider.notifier);
      expect(container.read(syncSettingsProvider).currentSku, equals('SKU-A'));
      expect(container.read(syncSettingsProvider).serverUrl, equals('http://server-a.local:8080'));

      notifier.setSku('SKU-B');
      expect(container.read(syncSettingsProvider).currentSku, equals('SKU-B'));
      expect(container.read(syncSettingsProvider).serverUrl, equals('http://server-b.local:8080'));

      notifier.setServerUrl('http://new-b.local:8080');
      expect(container.read(syncSettingsProvider).serverUrl, equals('http://new-b.local:8080'));
      expect(testPrefs.getString('server_url_SKU-B'), equals('http://new-b.local:8080'));

      notifier.setSku('SKU-A');
      expect(container.read(syncSettingsProvider).serverUrl, equals('http://server-a.local:8080'));
    });

    test('detectSyncServerPreset and urlForSyncServerPreset map presets accurately', () {
      expect(urlForSyncServerPreset(SyncServerPreset.local), equals(kLocalSyncServerUrl));
      expect(urlForSyncServerPreset(SyncServerPreset.test), equals(kTestSyncServerUrl));
      expect(urlForSyncServerPreset(SyncServerPreset.live), equals(kLiveSyncServerUrl));
      expect(urlForSyncServerPreset(SyncServerPreset.custom), isNull);

      expect(detectSyncServerPreset('http://localhost:8080'), equals(SyncServerPreset.local));
      expect(detectSyncServerPreset('https://localhost:8080/'), equals(SyncServerPreset.local));
      expect(detectSyncServerPreset('https://test.roboref.app'), equals(SyncServerPreset.test));
      expect(detectSyncServerPreset('http://test.roboref.app/api/health'), equals(SyncServerPreset.test));
      expect(detectSyncServerPreset('https://roboref.app'), equals(SyncServerPreset.live));
      expect(detectSyncServerPreset('http://roboref.app/'), equals(SyncServerPreset.live));
      expect(detectSyncServerPreset('http://roboref.local:8080'), equals(SyncServerPreset.custom));
      expect(detectSyncServerPreset('http://127.0.0.1:8080'), equals(SyncServerPreset.custom));
      expect(detectSyncServerPreset('http://192.168.1.50:8080'), equals(SyncServerPreset.custom));
      expect(detectSyncServerPreset(''), equals(SyncServerPreset.custom));
    });

    test('SyncSettingsNotifier.setServerUrl with clearEventOverrides removes all per-SKU overrides', () async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'SKU-A',
        'server_url': 'https://roboref.app',
        'server_url_SKU-A': 'http://server-a.local:8080',
        'server_url_SKU-B': 'http://server-b.local:8080',
      });
      final testPrefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(testPrefs),
        ],
      );
      addTearDown(container.dispose);

      container.read(syncSettingsProvider.notifier).setServerUrl(
            kTestSyncServerUrl,
            clearEventOverrides: true,
            checkHealth: false,
          );

      expect(container.read(syncSettingsProvider).serverUrl, equals(kTestSyncServerUrl));
      expect(testPrefs.getString('server_url'), equals(kTestSyncServerUrl));
      expect(testPrefs.getString('server_url_SKU-A'), isNull);
      expect(testPrefs.getString('server_url_SKU-B'), isNull);

      container.read(syncSettingsProvider.notifier).setSku('SKU-B');
      expect(container.read(syncSettingsProvider).serverUrl, equals(kTestSyncServerUrl));
    });
  });

  group('SyncSettingsNotifier Server Health Checks', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'http://roboref.local:8080',
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      prefs = await SharedPreferences.getInstance();
    });

    test('successfully detects Venue LAN connection (HTTP 200)', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('http://roboref.local:8080');

      expect(result.isSuccess, isTrue);
      expect(result.status, equals(ServerConnectionStatus.connectedLocal));
      expect(result.message, contains('Venue LAN'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.connectedLocal));
      expect(container.read(syncSettingsProvider).lastConnectionSuccess, isTrue);
      expect(container.read(syncSettingsProvider).lastConnectionMessage, contains('Venue LAN'));
    });

    test('successfully detects Localhost Server connection (HTTP 200)', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('http://localhost:8080');

      expect(result.isSuccess, isTrue);
      expect(result.status, equals(ServerConnectionStatus.connectedLocal));
      expect(result.message, contains('Local Server'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.connectedLocal));
      expect(container.read(syncSettingsProvider).lastConnectionSuccess, isTrue);
      expect(container.read(syncSettingsProvider).lastConnectionMessage, contains('Local Server'));
    });

    test('successfully detects Cloud Server connection (HTTP 200)', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('https://test.roboref.app');

      expect(result.isSuccess, isTrue);
      expect(result.status, equals(ServerConnectionStatus.connectedCloud));
      expect(result.message, contains('Cloud Server'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.connectedCloud));
      expect(container.read(syncSettingsProvider).lastConnectionSuccess, isTrue);
      expect(container.read(syncSettingsProvider).lastConnectionMessage, contains('Cloud Server'));
    });

    test('parses and sanitizes server name and version from /api/health and falls back to /api/version', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response(
            '{"status":"ok","server":"RoboApps Server (Test)\\u202E\\n","version":"v2026.11.26+1\\r\\n"}',
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('https://test.roboref.app');

      expect(result.isSuccess, isTrue);
      expect(result.serverName, equals('RoboApps Server (Test)'));
      expect(result.serverVersion, equals('v2026.11.26+1'));
      expect(container.read(syncSettingsProvider).serverName, equals('RoboApps Server (Test)'));
      expect(container.read(syncSettingsProvider).serverVersion, equals('v2026.11.26+1'));

      // Fallback to /api/version when /api/health only returns {"status":"ok"}
      final fallbackClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        if (request.url.path == '/api/version') {
          return http.Response(
            '{"server":"Venue Pi Server","version":"v2026.11.26+9"}',
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final fallbackContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(fallbackClient),
        ],
      );
      addTearDown(fallbackContainer.dispose);
      final fallbackResult = await fallbackContainer
          .read(syncSettingsProvider.notifier)
          .checkServerHealth('http://roboref.local:8080');

      expect(fallbackResult.isSuccess, isTrue);
      expect(fallbackResult.serverName, equals('Venue Pi Server'));
      expect(fallbackResult.serverVersion, equals('v2026.11.26+9'));
    });

    test('handles HTTP 500 error response gracefully', () async {
      final mockClient = MockClient((request) async {
        return http.Response('Internal Server Error', 500);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('http://roboref.local:8080');

      expect(result.isSuccess, isFalse);
      expect(result.status, equals(ServerConnectionStatus.unreachable));
      expect(result.message, contains('500'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.unreachable));
      expect(container.read(syncSettingsProvider).lastConnectionSuccess, isFalse);
    });

    test('handles TimeoutException / network failure gracefully', () async {
      final mockClient = MockClient((request) async {
        throw TimeoutException('Connection timed out');
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('http://roboref.local:8080');

      expect(result.isSuccess, isFalse);
      expect(result.status, equals(ServerConnectionStatus.unreachable));
      expect(result.message, contains('timed out'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.unreachable));
      expect(container.read(syncSettingsProvider).lastConnectionSuccess, isFalse);
    });

    test('handles empty server URL gracefully', () async {
      final mockClient = MockClient((request) async => http.Response('ok', 200));
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(syncSettingsProvider.notifier);
      final result = await notifier.checkServerHealth('');

      expect(result.isSuccess, isFalse);
      expect(result.message, contains('empty'));
      expect(container.read(syncSettingsProvider).connectionStatus, equals(ServerConnectionStatus.unreachable));
    });
  });

  group('SettingsScreen Widget Tests', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'http://roboref.local:8080',
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      prefs = await SharedPreferences.getInstance();
    });

    testWidgets('event manage page when shared as admin renders dropdown mode, switches to custom URL, and tests connection with auto sync', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'server_url': kLocalSyncServerUrl,
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      final localPrefs = await SharedPreferences.getInstance();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('admin'),
        ),
      );

      int healthRequests = 0;
      int syncPullRequests = 0;
      final completer = Completer<http.Response>();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          healthRequests++;
          if (healthRequests == 1) {
            return http.Response('{"status":"ok"}', 200);
          }
          return await completer.future;
        }
        if (request.url.path == '/api/sync/pull') {
          syncPullRequests++;
          return http.Response('{"changes":[],"version":0}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(localPrefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify title, Sync Now removed, and Dropdown exists
      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.text('Sync Now'), findsNothing);
      expect(find.text('Sync Server Mode'), findsOneWidget);
      expect(find.text('Local (http://localhost:8080)'), findsOneWidget);

      // Custom URL field should not be visible when Local preset is selected
      expect(find.widgetWithText(TextField, 'Custom Server URL'), findsNothing);

      // 2. Select Custom option from dropdown
      await tester.tap(
        find.ancestor(
          of: find.text('Sync Server Mode'),
          matching: find.byType(DropdownButtonFormField<SyncServerPreset>),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test (https://test.roboref.app)'), findsOneWidget);
      expect(find.text('Live (https://roboref.app)'), findsOneWidget);
      await tester.tap(find.text('Custom Server URL').last);
      await tester.pumpAndSettle();

      // Custom URL textfield should now appear
      expect(find.widgetWithText(TextField, 'Custom Server URL'), findsOneWidget);

      // 3. Tap Test Connection and verify in-flight, success state, and automatic sync trigger
      final testConnFinder = find.byKey(const ValueKey('settings_test_connection_button'));
      expect(testConnFinder, findsOneWidget);
      await tester.tap(testConnFinder);
      await tester.pump(); // In-flight

      // Progress message should be displayed while request is in flight
      expect(find.textContaining('Testing connection'), findsOneWidget);

      // Complete async request
      completer.complete(http.Response('{"status":"ok"}', 200));
      await tester.pumpAndSettle();

      // Verify success SnackBar is displayed and sync ran automatically
      expect(find.textContaining('Connection successful'), findsOneWidget);
      expect(syncPullRequests, greaterThanOrEqualTo(1));
    });

    testWidgets('shows failure SnackBar and does not sync when connection test fails on event manage page as admin', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('admin'),
        ),
      );

      int syncPullRequests = 0;
      final failingClient = MockClient((request) async {
        if (request.url.path == '/api/sync/pull') {
          syncPullRequests++;
        }
        throw TimeoutException('Network unreachable');
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(failingClient),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final testConnFinder = find.byKey(const ValueKey('settings_test_connection_button'));
      expect(testConnFinder, findsOneWidget);
      expect(find.text('Sync Now'), findsNothing);

      await tester.tap(testConnFinder);
      await tester.pump();
      await tester.pumpAndSettle();

      // Verify failure SnackBar is displayed and sync was NOT triggered
      expect(find.textContaining('Connection failed'), findsOneWidget);
      expect(syncPullRequests, equals(0));
    });

    testWidgets('event manage page when unshared displays Sharing Not Enabled card and shows test-only Sync Server Configuration in local env', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(false),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sharing Not Enabled'), findsOneWidget);
      expect(find.text('Share Event Online'), findsOneWidget);
      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.text('Sync Server Mode'), findsOneWidget);
      expect(find.text('Sync Now'), findsNothing);
      expect(find.byKey(const ValueKey('settings_test_connection_button')), findsOneWidget);
    });

    testWidgets('event manage page when shared as member displays host-managed banner, read-only server URL, and Test Connection only', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('member'),
          adminRefereeName: const Value('Lead Host'),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.textContaining('Managed by Host (Lead Host)'), findsOneWidget);
      expect(find.text('Sync Server Mode'), findsNothing); // Admin only
      expect(find.text('Sync Now'), findsNothing);
      expect(find.byKey(const ValueKey('settings_test_connection_button')), findsOneWidget);
    });

    testWidgets('renders main settings page with Sync Server Configuration in local and test environments', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final env in [AppEnvironment.local, AppEnvironment.test]) {
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsEnvironmentProvider.overrideWithValue(env),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Referee Setup'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Referee Display Name'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Tournament SKU'), findsNothing);
        expect(find.text('Tournament & Referee Setup'), findsNothing);

        expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
        expect(find.text('Sync Server Mode'), findsOneWidget);
        expect(find.text('Sync Now'), findsNothing);
        expect(find.byKey(const ValueKey('settings_test_connection_button')), findsOneWidget);
      }
    });

    testWidgets('defaults to Local preset on event manage page when running on local system without saved preference', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
        // No server_url stored
      });
      final freshPrefs = await SharedPreferences.getInstance();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('admin'),
        ),
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(freshPrefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Dropdown defaults to Local (http://localhost:8080)
      expect(find.text('Local (http://localhost:8080)'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Custom Server URL'), findsNothing);
    });

    testWidgets('hides Sync Server Configuration completely on production builds across main settings and event manage views', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      final freshPrefs = await SharedPreferences.getInstance();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('admin'),
        ),
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(freshPrefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      // 1. Shared Admin Event Manage view
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sync Server Configuration - Test/Local only'), findsNothing);
      expect(find.text('Sync Server Mode'), findsNothing);
      expect(find.byKey(const ValueKey('settings_test_connection_button')), findsNothing);
      expect(find.text('Sync Now'), findsNothing);
      expect(find.byIcon(Icons.wifi_find), findsNothing);
      expect(find.text('Debug Mode - Test/Local only'), findsNothing);
      expect(find.text('Enable Event Data Import (Experimental)'), findsNothing);
      expect(find.text('Show Language Toggle (Experimental)'), findsNothing);
      expect(find.text('Language'), findsNothing);

      // 2. Main Settings view
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sync Server Configuration - Test/Local only'), findsNothing);
      expect(find.text('Sync Server Mode'), findsNothing);
      expect(find.byKey(const ValueKey('settings_test_connection_button')), findsNothing);
      expect(find.text('Sync Now'), findsNothing);
      expect(find.byIcon(Icons.wifi_find), findsNothing);
    });

    testWidgets('displays "About RoboRef" and does NOT display "Event Information" when on general settings', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find About RoboRef label
      expect(find.text('About RoboRef'), findsOneWidget);
      // "Event Information" and "VEX Events Page" should not be present
      expect(find.text('Event Information'), findsNothing);
      expect(find.text('VEX Events Page'), findsNothing);
    });

    testWidgets('displays "VEX Events Page" and "Switch Event" buttons inside "Current Event" card and hides "Event Information" when on event manage page', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Current Event card exists above Appearance and About RoboRef; Event Information is removed
      expect(find.text('Current Event'), findsOneWidget);
      expect(find.text('Event Information'), findsNothing);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('About RoboRef'), findsOneWidget);

      final currentEventPos = tester.getTopLeft(find.text('Current Event')).dy;
      final appearancePos = tester.getTopLeft(find.text('Appearance')).dy;
      final aboutPos = tester.getTopLeft(find.text('About RoboRef')).dy;
      expect(currentEventPos, lessThan(appearancePos));
      expect(appearancePos, lessThan(aboutPos));

      // Both buttons are inside the Current Event card with expected icons
      final eventCard = find.byKey(const ValueKey('manage_connected_event_card'));
      expect(eventCard, findsOneWidget);

      final vexEventsButton = find.byKey(const ValueKey('manage_vex_events_button'));
      final switchEventButton = find.byKey(const ValueKey('manage_switch_event_button'));
      expect(find.descendant(of: eventCard, matching: vexEventsButton), findsOneWidget);
      expect(find.descendant(of: eventCard, matching: switchEventButton), findsOneWidget);
      expect(find.descendant(of: vexEventsButton, matching: find.text('VEX Events Page')), findsOneWidget);
      expect(find.descendant(of: vexEventsButton, matching: find.byIcon(Icons.public)), findsOneWidget);
      expect(find.descendant(of: switchEventButton, matching: find.text('Switch Event')), findsOneWidget);
      expect(find.descendant(of: switchEventButton, matching: find.byIcon(Icons.swap_horiz_rounded)), findsOneWidget);

      // Wide viewport renders buttons side-by-side
      expect(
        tester.getTopLeft(vexEventsButton).dy,
        equals(tester.getTopLeft(switchEventButton).dy),
      );

      // Tap VEX Events Page button
      await tester.tap(vexEventsButton);
      await tester.pump();
    });

    testWidgets('stacks "VEX Events Page" above "Switch Event" on narrow mobile viewport without overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final vexEventsButton = find.byKey(const ValueKey('manage_vex_events_button'));
      final switchEventButton = find.byKey(const ValueKey('manage_switch_event_button'));
      expect(vexEventsButton, findsOneWidget);
      expect(switchEventButton, findsOneWidget);

      expect(
        tester.getBottomLeft(vexEventsButton).dy,
        lessThanOrEqualTo(tester.getTopLeft(switchEventButton).dy),
      );
    });

    testWidgets('toggling Debug Mode experimental checkboxes updates Import Event Data and Language independently without dialogs', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
        'experimental_features_enabled': false,
        'debug_show_language_toggle': false,
      });
      final freshPrefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(freshPrefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both checkboxes are present under Debug Mode and unchecked
      final importCheckboxFinder = find.byKey(const ValueKey('debug_event_data_import_checkbox'));
      final languageCheckboxFinder = find.byKey(const ValueKey('debug_show_language_toggle_checkbox'));
      expect(importCheckboxFinder, findsOneWidget);
      expect(languageCheckboxFinder, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(importCheckboxFinder).value, isFalse);
      expect(tester.widget<CheckboxListTile>(languageCheckboxFinder).value, isFalse);

      // Import Event Data button and Language dropdown are not present
      expect(find.text('Import Event Data'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Import Event Data (TM CSV)'), findsNothing);
      expect(find.text('Language'), findsNothing);

      // Tap Event Data Import checkbox — enables immediately with no warning dialog
      await tester.tap(importCheckboxFinder);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(container.read(syncSettingsProvider).experimentalFeaturesEnabled, isTrue);
      expect(freshPrefs.getBool('experimental_features_enabled'), isTrue);
      expect(tester.widget<CheckboxListTile>(importCheckboxFinder).value, isTrue);
      expect(find.text('Import Event Data'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Import Event Data (TM CSV)'), findsOneWidget);
      expect(find.text('Language'), findsNothing);

      // Tap Event Data Import checkbox again to uncheck
      await tester.tap(importCheckboxFinder);
      await tester.pumpAndSettle();

      expect(container.read(syncSettingsProvider).experimentalFeaturesEnabled, isFalse);
      expect(freshPrefs.getBool('experimental_features_enabled'), isFalse);
      expect(find.text('Import Event Data'), findsNothing);
      expect(find.text('Language'), findsNothing);

      // Tap Show Language Toggle checkbox — enables immediately with no warning dialog
      await tester.tap(languageCheckboxFinder);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(container.read(syncSettingsProvider).showLanguageToggleEnabled, isTrue);
      expect(freshPrefs.getBool('debug_show_language_toggle'), isTrue);
      expect(tester.widget<CheckboxListTile>(languageCheckboxFinder).value, isTrue);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Import Event Data'), findsNothing);

      // Tap Show Language Toggle checkbox again to uncheck
      await tester.tap(languageCheckboxFinder);
      await tester.pumpAndSettle();

      expect(container.read(syncSettingsProvider).showLanguageToggleEnabled, isFalse);
      expect(freshPrefs.getBool('debug_show_language_toggle'), isFalse);
      expect(find.text('Language'), findsNothing);
      expect(find.text('Import Event Data'), findsNothing);
    });
  });

  group('SyncSettingsNotifier Experimental Features Unit Tests', () {
    test('defaults to false and toggles state with persistence', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      final notifier = container.read(syncSettingsProvider.notifier);
      expect(container.read(syncSettingsProvider).experimentalFeaturesEnabled, isFalse);
      expect(container.read(syncSettingsProvider).showLanguageToggleEnabled, isFalse);

      notifier.setExperimentalFeaturesEnabled(true);
      expect(container.read(syncSettingsProvider).experimentalFeaturesEnabled, isTrue);
      expect(prefs.getBool('experimental_features_enabled'), isTrue);

      notifier.setExperimentalFeaturesEnabled(false);
      expect(container.read(syncSettingsProvider).experimentalFeaturesEnabled, isFalse);
      expect(prefs.getBool('experimental_features_enabled'), isFalse);

      notifier.setShowLanguageToggleEnabled(true);
      expect(container.read(syncSettingsProvider).showLanguageToggleEnabled, isTrue);
      expect(prefs.getBool('debug_show_language_toggle'), isTrue);

      notifier.setShowLanguageToggleEnabled(false);
      expect(container.read(syncSettingsProvider).showLanguageToggleEnabled, isFalse);
      expect(prefs.getBool('debug_show_language_toggle'), isFalse);
    });
  });

  group('SettingsScreen About RoboRef Section Tests', () {
    testWidgets('displays version card, Change Log tile, View Source tile, and Privacy Policy tile in order', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      PackageInfo.setMockInitialValues(
        appName: 'RoboRef',
        packageName: 'app.roboref',
        version: '2026.10.11',
        buildNumber: '157',
        buildSignature: '',
      );

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('About RoboRef'), findsOneWidget);
      expect(find.text('Current Version'), findsOneWidget);
      expect(find.text('RELEASE'), findsNothing);
      expect(find.text('RoboRef'), findsOneWidget);
      expect(find.text('v2026.10.11+157'), findsOneWidget);
      expect(find.text('Copy Info'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Copy'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Change Log'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'View Source'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Privacy Policy'), findsOneWidget);

      final changelogTile = find.widgetWithText(ListTile, 'Change Log');
      final viewSourceTile = find.widgetWithText(ListTile, 'View Source');
      final privacyTile = find.widgetWithText(ListTile, 'Privacy Policy');

      final changelogPos = tester.getTopLeft(changelogTile).dy;
      final viewSourcePos = tester.getTopLeft(viewSourceTile).dy;
      final privacyPos = tester.getTopLeft(privacyTile).dy;

      expect(changelogPos, lessThan(viewSourcePos), reason: 'Change Log must be above View Source');
      expect(viewSourcePos, lessThan(privacyPos), reason: 'View Source must be above Privacy Policy');
      final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');
      expect(contactUsTile, findsOneWidget);
      final contactUsPos = tester.getTopLeft(contactUsTile).dy;
      expect(privacyPos, lessThan(contactUsPos), reason: 'Contact Us must be beneath Privacy Policy');
      expect(find.descendant(of: viewSourceTile, matching: find.byIcon(Icons.code_rounded)), findsOneWidget);
    });

    testWidgets('copies full version and debug info to clipboard when Copy Info button is tapped', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            copiedText = (methodCall.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      SharedPreferences.setMockInitialValues({
        'server_url': 'https://roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(
              overrideVersion: '2026.10.11+999',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('v2026.10.11+999'), findsOneWidget);

      final copyInfoButton = find.byKey(const ValueKey('copy_debug_info_button'));
      expect(copyInfoButton, findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Copy Info'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Copy'), findsNothing);

      await tester.tap(copyInfoButton);
      await tester.pump();

      expect(find.text('Debug info copied to clipboard'), findsOneWidget);
      expect(copiedText, isNotNull);
      expect(copiedText, contains('RoboRef: v2026.10.11+999'));
      expect(copiedText, contains('App Environment: Live'));
      expect(copiedText, contains('Platform: '));
      expect(copiedText, contains('Server URL: https://roboref.app'));
      expect(copiedText, contains('Server Environment: Live'));
    });

    testWidgets('displays sanitized server name and version below RoboRef with single top-right Copy Info button', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            copiedText = (methodCall.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health' || request.url.path == '/api/version') {
          return http.Response(
            '{"status":"ok","server":"RoboApps Server (Test)\\u202E\\n","version":"\\u001B[31mv2026.11.26+1\\u001B[0m\\n"}',
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      SharedPreferences.setMockInitialValues({
        'server_url': 'https://test.roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(overrideVersion: '2026.11.26+303'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.text('Current Version');
      final copyInfoBtnFinder = find.byKey(const ValueKey('copy_debug_info_button'));
      final appLabelFinder = find.text('RoboRef');
      final appVersionFinder = find.text('v2026.11.26+303');
      final serverNameFinder = find.text('RoboApps Server (Test)');
      final serverVersionFinder = find.text('v2026.11.26+1');

      expect(find.text('RELEASE'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Copy'), findsNothing);
      expect(copyInfoBtnFinder, findsOneWidget);
      expect(appLabelFinder, findsOneWidget);
      expect(appVersionFinder, findsOneWidget);
      expect(serverNameFinder, findsOneWidget);
      expect(serverVersionFinder, findsOneWidget);

      // Copy Info button is positioned at the top right alongside Current Version title
      expect(
        (tester.getTopLeft(titleFinder).dy - tester.getTopLeft(copyInfoBtnFinder).dy).abs(),
        lessThan(15.0),
      );
      expect(
        tester.getTopLeft(titleFinder).dx,
        lessThan(tester.getTopLeft(copyInfoBtnFinder).dx),
      );
      expect(
        tester.getTopLeft(copyInfoBtnFinder).dy,
        lessThan(tester.getTopLeft(appLabelFinder).dy),
      );

      // Server name & version appear below RoboRef
      expect(
        tester.getTopLeft(appLabelFinder).dy,
        lessThan(tester.getTopLeft(serverNameFinder).dy),
      );
      expect(
        tester.getTopLeft(appVersionFinder).dy,
        lessThan(tester.getTopLeft(serverVersionFinder).dy),
      );

      // On wide screens, full server name appears to the left of server version without truncation
      expect(
        (tester.getTopLeft(serverNameFinder).dy - tester.getTopLeft(serverVersionFinder).dy).abs(),
        lessThan(15.0),
      );
      expect(
        tester.getTopLeft(serverNameFinder).dx,
        lessThan(tester.getTopLeft(serverVersionFinder).dx),
      );
      final serverNameRender = tester.renderObject<RenderParagraph>(serverNameFinder);
      expect(serverNameRender.didExceedMaxLines, isFalse);
      final appLabelRender = tester.renderObject<RenderParagraph>(appLabelFinder);
      expect(appLabelRender.didExceedMaxLines, isFalse);

      // Tapping Copy Info copies all version & debug info
      await tester.tap(copyInfoBtnFinder);
      await tester.pump();
      expect(find.text('Debug info copied to clipboard'), findsOneWidget);
      expect(copiedText, contains('RoboRef: v2026.11.26+303'));
      expect(copiedText, contains('App Environment: Test'));
      expect(copiedText, contains('Server: RoboApps Server (Test)'));
      expect(copiedText, contains('Server Version: v2026.11.26+1'));
      expect(copiedText, contains('Server URL: https://test.roboref.app'));
      expect(copiedText, contains('Server Environment: Test'));
    });

    testWidgets('adapts version card layout responsively across wide, medium, and small screens (DPR 2.75, width < 330px)', (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      // 1. Wide screen (800px) - Header with Copy Info on right, RoboRef to the left of version
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(overrideVersion: '2026.10.16+167'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('RELEASE'), findsNothing);
      final titleFinder = find.text('Current Version');
      final labelFinder = find.text('RoboRef');
      final versionFinder = find.text('v2026.10.16+167');
      final copyBtnFinder = find.byKey(const ValueKey('copy_debug_info_button'));

      expect(titleFinder, findsOneWidget);
      expect(labelFinder, findsOneWidget);
      expect(versionFinder, findsOneWidget);
      expect(copyBtnFinder, findsOneWidget);

      final titlePosWide = tester.getTopLeft(titleFinder);
      final labelPosWide = tester.getTopLeft(labelFinder);
      final versionPosWide = tester.getTopLeft(versionFinder);
      final copyPosWide = tester.getTopLeft(copyBtnFinder);

      // On wide screen, Current Version and Copy Info share the top row
      expect((titlePosWide.dy - copyPosWide.dy).abs(), lessThan(15.0));
      expect(titlePosWide.dx, lessThan(copyPosWide.dx));
      // RoboRef and version are horizontally arranged on the same row below header
      expect((labelPosWide.dy - versionPosWide.dy).abs(), lessThan(15.0));
      expect(labelPosWide.dx, lessThan(versionPosWide.dx));

      // 2. Small screen with DPR 2.75 and horizontal resolution < 330px (e.g. 320px)
      // Header wraps cleanly and label stacks above version box without overflow
      tester.view.physicalSize = const Size(320 * 2.75, 2000 * 2.75);
      tester.view.devicePixelRatio = 2.75;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final titlePosSmall = tester.getTopLeft(titleFinder);
      final copyPosSmall = tester.getTopLeft(copyBtnFinder);
      final labelPosSmall = tester.getTopLeft(labelFinder);
      final versionPosSmall = tester.getTopLeft(versionFinder);

      // Vertical hierarchy on narrow screen: Title < Copy Info < Label < Version
      expect(titlePosSmall.dy, lessThan(copyPosSmall.dy));
      expect(copyPosSmall.dy, lessThan(labelPosSmall.dy));
      expect(labelPosSmall.dy, lessThan(versionPosSmall.dy));

      // Tap Copy Info button in small screen layout and verify copying works
      await tester.tap(copyBtnFinder);
      await tester.pump();
      expect(find.text('Debug info copied to clipboard'), findsOneWidget);
    });

    testWidgets('navigates to ChangeLogScreen when Change Log tile is tapped', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final changelogTile = find.widgetWithText(ListTile, 'Change Log');
      expect(changelogTile, findsOneWidget);

      await tester.tap(changelogTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ChangeLogScreen), findsOneWidget);
      expect(find.text('Change Log'), findsWidgets);
    });

    testWidgets(
      'hides Change Log and View Source tiles on native iOS',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'Change Log'), findsNothing);
        expect(find.text('About RoboRef'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'View Source'), findsNothing);
        expect(find.widgetWithText(ListTile, 'Privacy Policy'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Acceptable Use Agreement'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Contact Us'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'shows Acceptable Use Agreement tile on native iOS beneath Privacy Policy and opens read-only dialog',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final privacyTile = find.widgetWithText(ListTile, 'Privacy Policy');
        final acceptableUseTile = find.byKey(const ValueKey('settings_acceptable_use_tile'));
        final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');

        expect(acceptableUseTile, findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Acceptable Use Agreement'), findsOneWidget);

        final privacyPos = tester.getTopLeft(privacyTile).dy;
        final acceptableUsePos = tester.getTopLeft(acceptableUseTile).dy;
        final contactUsPos = tester.getTopLeft(contactUsTile).dy;

        expect(privacyPos, lessThan(acceptableUsePos),
            reason: 'Acceptable Use Agreement must be beneath Privacy Policy');
        expect(acceptableUsePos, lessThan(contactUsPos),
            reason: 'Acceptable Use Agreement must be above Contact Us');

        await tester.tap(acceptableUseTile);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);
        expect(find.textContaining('reports@roboref.app'), findsOneWidget);
        expect(find.textContaining('violating content may be removed'), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_close_button')), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_agree_button')), findsNothing);
        expect(find.byKey(const ValueKey('acceptable_use_cancel_button')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('acceptable_use_close_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsNothing);
        expect(prefs.getBool('ugc_terms_accepted') ?? false, isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'shows Acceptable Use Agreement tile on Android beneath Privacy Policy and opens read-only dialog',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final privacyTile = find.widgetWithText(ListTile, 'Privacy Policy');
        final acceptableUseTile = find.byKey(const ValueKey('settings_acceptable_use_tile'));
        final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');

        expect(acceptableUseTile, findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Acceptable Use Agreement'), findsOneWidget);

        final privacyPos = tester.getTopLeft(privacyTile).dy;
        final acceptableUsePos = tester.getTopLeft(acceptableUseTile).dy;
        final contactUsPos = tester.getTopLeft(contactUsTile).dy;

        expect(privacyPos, lessThan(acceptableUsePos),
            reason: 'Acceptable Use Agreement must be beneath Privacy Policy');
        expect(acceptableUsePos, lessThan(contactUsPos),
            reason: 'Acceptable Use Agreement must be above Contact Us');

        await tester.tap(acceptableUseTile);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);
        expect(find.textContaining('reports@roboref.app'), findsOneWidget);
        expect(find.textContaining('violating content may be removed'), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_close_button')), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_agree_button')), findsNothing);
        expect(find.byKey(const ValueKey('acceptable_use_cancel_button')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('acceptable_use_close_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsNothing);
        expect(prefs.getBool('ugc_terms_accepted') ?? false, isFalse);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'shows Acceptable Use Agreement tile on Web and opens read-only dialog',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(overrideIsWeb: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tile = find.byKey(const ValueKey('settings_acceptable_use_tile'));
        expect(tile, findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Acceptable Use Agreement'), findsOneWidget);

        await tester.tap(tile);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);
        expect(find.textContaining('reports@roboref.app'), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_close_button')), findsOneWidget);
        expect(find.byKey(const ValueKey('acceptable_use_agree_button')), findsNothing);
        expect(find.byKey(const ValueKey('acceptable_use_cancel_button')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('acceptable_use_close_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'shows Acceptable Use Agreement tile in both production and test environments regardless of Emulate iOS',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        Future<void> pumpForEnv(AppEnvironment env) async {
          final container = ProviderContainer(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              syncSettingsEnvironmentProvider.overrideWithValue(env),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(
                home: SettingsScreen(overrideIsWeb: true),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        for (final env in [AppEnvironment.production, AppEnvironment.test]) {
          await pumpForEnv(env);
          final tile = find.byKey(const ValueKey('settings_acceptable_use_tile'));
          expect(tile, findsOneWidget);

          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);
          expect(find.textContaining('reports@roboref.app'), findsOneWidget);
          expect(find.byKey(const ValueKey('acceptable_use_close_button')), findsOneWidget);
          expect(find.byKey(const ValueKey('acceptable_use_agree_button')), findsNothing);
          expect(find.byKey(const ValueKey('acceptable_use_cancel_button')), findsNothing);

          await tester.tap(find.byKey(const ValueKey('acceptable_use_close_button')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsNothing);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'shows Change Log and View Source tiles on Android',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'Change Log'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'View Source'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'shows Change Log and View Source tiles on Web even when platform is iOS',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SettingsScreen(overrideIsWeb: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'Change Log'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'View Source'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Emulate iOS hides View Source in test env and is ignored in production',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        final testPrefs = await SharedPreferences.getInstance();

        final testContainer = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(testPrefs),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
          ],
        );
        addTearDown(testContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: testContainer,
            child: const MaterialApp(
              home: SettingsScreen(overrideIsWeb: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'View Source'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('debug_emulate_ios_checkbox')));
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'View Source'), findsNothing);
        expect(find.widgetWithText(ListTile, 'Privacy Policy'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Contact Us'), findsOneWidget);

        SharedPreferences.setMockInitialValues({'debug_emulate_ios': true});
        final prodPrefs = await SharedPreferences.getInstance();

        final prodContainer = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prodPrefs),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          ],
        );
        addTearDown(prodContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: prodContainer,
            child: const MaterialApp(
              home: SettingsScreen(overrideIsWeb: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ListTile, 'View Source'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('tapping View Source tile executes without errors', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final viewSourceTile = find.widgetWithText(ListTile, 'View Source');
      expect(viewSourceTile, findsOneWidget);

      await tester.tap(viewSourceTile);
    });

    testWidgets('tapping Contact Us displays feedback message, dev@roboref.app email, and GitHub issues link', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final contactUsTile = find.widgetWithText(ListTile, 'Contact Us');
      expect(contactUsTile, findsOneWidget);

      await tester.tap(contactUsTile);
      await tester.pumpAndSettle();

      final messageFinder = find.text("If you've got feedback about RoboRef feel free to get in touch!");
      final emailFinder = find.text('dev@roboref.app');
      final issuesTitleFinder = find.text('RoboRef GitHub Issues');
      final issuesUrlFinder = find.text('https://github.com/FrogletApps/RoboRef/issues');

      expect(messageFinder, findsOneWidget);
      expect(emailFinder, findsOneWidget);
      expect(issuesTitleFinder, findsOneWidget);
      expect(issuesUrlFinder, findsOneWidget);

      final messagePos = tester.getTopLeft(messageFinder).dy;
      final emailPos = tester.getTopLeft(emailFinder).dy;
      final issuesPos = tester.getTopLeft(issuesTitleFinder).dy;

      expect(messagePos, lessThan(emailPos), reason: 'Email address must be below feedback message');
      expect(emailPos, lessThan(issuesPos), reason: 'GitHub issues link must be below email address');

      await tester.tap(emailFinder);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(issuesTitleFinder);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pumpAndSettle();
      expect(messageFinder, findsNothing);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Contact Us copies email or URL to clipboard when launchUrl returns false or throws', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copiedText;

      messenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedText = args['text'] as String?;
        }
        return null;
      });

      final launchedCalls = <({Uri uri, LaunchMode mode})>[];
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        launchedCalls.add((uri: uri, mode: mode));
        return false;
      };

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugLaunchUrlOverride = null;
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ListTile, 'Contact Us'));
      await tester.pumpAndSettle();

      final emailFinder = find.text('dev@roboref.app');
      final issuesTitleFinder = find.text('RoboRef GitHub Issues');

      // 1. launchUrl returns false for mailto: -> copies email without mailto: prefix
      await tester.tap(emailFinder);
      await tester.pumpAndSettle();

      expect(launchedCalls, hasLength(1));
      expect(launchedCalls.single.uri, equals(Uri.parse('mailto:dev@roboref.app')));
      expect(launchedCalls.single.mode, equals(LaunchMode.externalApplication));
      expect(copiedText, equals('dev@roboref.app'));
      expect(find.text('Link copied to clipboard: dev@roboref.app'), findsOneWidget);
      expect(find.textContaining('Could not open link'), findsNothing);

      // 2. launchUrl throws for mailto: -> copies email without mailto: prefix
      copiedText = null;
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
      };

      await tester.tap(emailFinder);
      await tester.pumpAndSettle();

      expect(copiedText, equals('dev@roboref.app'));
      expect(find.text('Link copied to clipboard: dev@roboref.app'), findsOneWidget);

      // 3. launchUrl returns false for https: -> copies full URL
      copiedText = null;
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async => false;

      await tester.tap(issuesTitleFinder);
      await tester.pumpAndSettle();

      expect(copiedText, equals('https://github.com/FrogletApps/RoboRef/issues'));
      expect(
        find.text('Link copied to clipboard: https://github.com/FrogletApps/RoboRef/issues'),
        findsOneWidget,
      );
    });

    testWidgets('Contact Us does not copy to clipboard when mailto launch succeeds', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copiedText;

      messenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedText = args['text'] as String?;
        }
        return null;
      });

      final launchedCalls = <({Uri uri, LaunchMode mode})>[];
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        launchedCalls.add((uri: uri, mode: mode));
        return true;
      };

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugLaunchUrlOverride = null;
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ListTile, 'Contact Us'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('dev@roboref.app'));
      await tester.pumpAndSettle();

      expect(launchedCalls, hasLength(1));
      expect(launchedCalls.single.uri, equals(Uri.parse('mailto:dev@roboref.app')));
      expect(launchedCalls.single.mode, equals(LaunchMode.externalApplication));
      expect(copiedText, isNull);
      expect(find.textContaining('Link copied to clipboard'), findsNothing);
    });
  });

  group('SettingsScreen Sync & Sharing and Section Order Tests', () {
    testWidgets('displays Sync Server Configuration on main settings in test env with dividers between all sections', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Advanced Settings'), findsNothing);
      expect(find.text('Current Event'), findsNothing);
      expect(find.text('Switch Event'), findsNothing);
      expect(find.text('About RoboRef'), findsOneWidget);
      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.text('Sync & Sharing'), findsNothing);
      expect(find.text('Event Information'), findsNothing);
      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Experimental Features - Test/Local only'), findsNothing);

      // On main settings page in test env:
      // Dividers between: Referee Setup & Escalate to DQ, Escalate to DQ & Sync Server Configuration,
      // Sync Server Configuration & Appearance, Appearance & About RoboRef,
      // About RoboRef & Debug Mode, and 3 card-internal dividers inside Debug Mode
      // (Emulate iOS | Event Data Import | Show Language Toggle | Emulate Live)
      expect(find.byType(Divider), findsNWidgets(8));
      expect(find.text('Escalate to DQ'), findsOneWidget);
      final refereePos = tester.getTopLeft(find.text('Referee Setup')).dy;
      final escalatePos = tester.getTopLeft(find.text('Escalate to DQ')).dy;
      final syncServerPos = tester.getTopLeft(find.text('Sync Server Configuration - Test/Local only')).dy;
      final appearancePos = tester.getTopLeft(find.text('Appearance')).dy;
      final aboutPos = tester.getTopLeft(find.text('About RoboRef')).dy;
      final debugPos = tester.getTopLeft(find.text('Debug Mode - Test/Local only')).dy;
      final emulateIosPos = tester.getTopLeft(find.text('Emulate iOS')).dy;
      final eventDataImportPos = tester.getTopLeft(find.text('Enable Event Data Import (Experimental)')).dy;
      final showLanguagePos = tester.getTopLeft(find.text('Show Language Toggle (Experimental)')).dy;
      final emulateLivePos = tester.getTopLeft(find.text('Emulate Live')).dy;

      final divider0Pos = tester.getTopLeft(find.byType(Divider).at(0)).dy;
      final divider1Pos = tester.getTopLeft(find.byType(Divider).at(1)).dy;
      final divider2Pos = tester.getTopLeft(find.byType(Divider).at(2)).dy;
      final divider3Pos = tester.getTopLeft(find.byType(Divider).at(3)).dy;
      final divider4Pos = tester.getTopLeft(find.byType(Divider).at(4)).dy;
      final divider5Pos = tester.getTopLeft(find.byType(Divider).at(5)).dy;
      final divider6Pos = tester.getTopLeft(find.byType(Divider).at(6)).dy;
      final divider7Pos = tester.getTopLeft(find.byType(Divider).at(7)).dy;

      expect(refereePos, lessThan(divider0Pos));
      expect(divider0Pos, lessThan(escalatePos));
      expect(escalatePos, lessThan(divider1Pos));
      expect(divider1Pos, lessThan(syncServerPos));
      expect(syncServerPos, lessThan(divider2Pos));
      expect(divider2Pos, lessThan(appearancePos));
      expect(appearancePos, lessThan(divider3Pos));
      expect(divider3Pos, lessThan(aboutPos));
      expect(aboutPos, lessThan(divider4Pos));
      expect(divider4Pos, lessThan(debugPos));
      expect(debugPos, lessThan(emulateIosPos));
      expect(emulateIosPos, lessThan(divider5Pos));
      expect(divider5Pos, lessThan(eventDataImportPos));
      expect(eventDataImportPos, lessThan(divider6Pos));
      expect(divider6Pos, lessThan(showLanguagePos));
      expect(showLanguagePos, lessThan(divider7Pos));
      expect(divider7Pos, lessThan(emulateLivePos));
    });

    testWidgets('hides Sync Server Configuration and displays dividers between remaining sections on event manage page in production when shared', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      final prefs = await SharedPreferences.getInstance();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(true),
          shareId: const Value('ABC123'),
          shareRole: const Value('admin'),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Advanced Settings'), findsNothing);
      expect(find.text('Current Event'), findsOneWidget);
      expect(find.text('Test Tournament'), findsOneWidget);
      expect(find.text('RE-V5RC-24-1234'), findsOneWidget);
      expect(find.text('VEX Events Page'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('manage_connected_event_card')),
          matching: find.byKey(const ValueKey('manage_vex_events_button')),
        ),
        findsOneWidget,
      );
      expect(find.text('Switch Event'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Referee Setup'), findsOneWidget);
      expect(find.text('Escalate to DQ'), findsOneWidget);
      expect(find.text('Event Information'), findsNothing);
      expect(find.text('Sync Server Configuration - Test/Local only'), findsNothing);
      expect(find.text('About RoboRef'), findsOneWidget);
      expect(find.byType(Divider), findsNWidgets(4));

      final currentEventPos = tester.getTopLeft(find.text('Current Event')).dy;
      final refereePos = tester.getTopLeft(find.text('Referee Setup')).dy;
      final escalatePos = tester.getTopLeft(find.text('Escalate to DQ')).dy;
      final appearancePos = tester.getTopLeft(find.text('Appearance')).dy;
      final aboutPos = tester.getTopLeft(find.text('About RoboRef')).dy;

      final divider0Pos = tester.getTopLeft(find.byType(Divider).at(0)).dy;
      final divider1Pos = tester.getTopLeft(find.byType(Divider).at(1)).dy;
      final divider2Pos = tester.getTopLeft(find.byType(Divider).at(2)).dy;
      final divider3Pos = tester.getTopLeft(find.byType(Divider).at(3)).dy;

      expect(currentEventPos, lessThan(divider0Pos), reason: 'Current Event must be above Divider 0');
      expect(divider0Pos, lessThan(refereePos), reason: 'Divider 0 must be above Referee Setup');
      expect(refereePos, lessThan(divider1Pos), reason: 'Referee Setup must be above Divider 1');
      expect(divider1Pos, lessThan(escalatePos), reason: 'Divider 1 must be above Escalate to DQ');
      expect(escalatePos, lessThan(divider2Pos), reason: 'Escalate to DQ must be above Divider 2');
      expect(divider2Pos, lessThan(appearancePos), reason: 'Divider 2 must be above Appearance');
      expect(appearancePos, lessThan(divider3Pos), reason: 'Appearance must be above Divider 3');
      expect(divider3Pos, lessThan(aboutPos), reason: 'Divider 3 must be above About RoboRef');
    });

    testWidgets('displays dividers between all sections on event manage page when not shared', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      final prefs = await SharedPreferences.getInstance();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-24-1234',
          name: 'Test Tournament',
          program: 'V5RC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: 1000,
          isShared: const Value(false),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          databaseProvider.overrideWithValue(db),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Advanced Settings'), findsNothing);
      expect(find.text('Current Event'), findsOneWidget);
      expect(find.text('Test Tournament'), findsOneWidget);
      expect(find.text('RE-V5RC-24-1234'), findsOneWidget);
      expect(find.text('VEX Events Page'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('manage_connected_event_card')),
          matching: find.byKey(const ValueKey('manage_vex_events_button')),
        ),
        findsOneWidget,
      );
      expect(find.text('Switch Event'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Referee Setup'), findsOneWidget);
      expect(find.text('Escalate to DQ'), findsOneWidget);
      expect(find.text('Event Information'), findsNothing);
      expect(find.text('Sync & Sharing'), findsOneWidget);
      expect(find.text('Sharing Not Enabled'), findsOneWidget);
      expect(find.text('About RoboRef'), findsOneWidget);
      expect(find.byType(Divider), findsNWidgets(5));

      final currentEventPos = tester.getTopLeft(find.text('Current Event')).dy;
      final refereePos = tester.getTopLeft(find.text('Referee Setup')).dy;
      final escalatePos = tester.getTopLeft(find.text('Escalate to DQ')).dy;
      final syncSharingPos = tester.getTopLeft(find.text('Sync & Sharing')).dy;
      final appearancePos = tester.getTopLeft(find.text('Appearance')).dy;
      final aboutPos = tester.getTopLeft(find.text('About RoboRef')).dy;

      final divider0Pos = tester.getTopLeft(find.byType(Divider).at(0)).dy;
      final divider1Pos = tester.getTopLeft(find.byType(Divider).at(1)).dy;
      final divider2Pos = tester.getTopLeft(find.byType(Divider).at(2)).dy;
      final divider3Pos = tester.getTopLeft(find.byType(Divider).at(3)).dy;
      final divider4Pos = tester.getTopLeft(find.byType(Divider).at(4)).dy;

      expect(currentEventPos, lessThan(divider0Pos), reason: 'Current Event must be above Divider 0');
      expect(divider0Pos, lessThan(refereePos), reason: 'Divider 0 must be above Referee Setup');
      expect(refereePos, lessThan(divider1Pos), reason: 'Referee Setup must be above Divider 1');
      expect(divider1Pos, lessThan(escalatePos), reason: 'Divider 1 must be above Escalate to DQ');
      expect(escalatePos, lessThan(divider2Pos), reason: 'Escalate to DQ must be above Divider 2');
      expect(divider2Pos, lessThan(syncSharingPos), reason: 'Divider 2 must be above Sync & Sharing');
      expect(syncSharingPos, lessThan(divider3Pos), reason: 'Sync & Sharing must be above Divider 3');
      expect(divider3Pos, lessThan(appearancePos), reason: 'Divider 3 must be above Appearance');
      expect(appearancePos, lessThan(divider4Pos), reason: 'Appearance must be above Divider 4');
      expect(divider4Pos, lessThan(aboutPos), reason: 'Divider 4 must be above About RoboRef');
    });
  });

  group('LocalServerPickerScreen & Launch Integration Tests', () {
    testWidgets('shows launch server picker only in local env when enabled', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final mockClient = MockClient((request) async => http.Response('{"status":"ok"}', 200));

      // Test env skips picker
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            localServerPickerOnLaunchProvider.overrideWithValue(true),
          ],
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocalServerPickerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);

      // Production env skips picker
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
            localServerPickerOnLaunchProvider.overrideWithValue(true),
          ],
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocalServerPickerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);

      // Local env shows picker
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
            localServerPickerOnLaunchProvider.overrideWithValue(true),
          ],
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocalServerPickerScreen), findsOneWidget);
      expect(find.text('Select Sync Server'), findsOneWidget);
      expect(find.text('LOCAL TESTING'), findsOneWidget);
    });

    testWidgets('selecting preset clears stale per-SKU overrides and transitions to HomeScreen', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'current_sku': 'SKU-OLD',
        'server_url': kLocalSyncServerUrl,
        'server_url_SKU-OLD': 'http://stale.local:8080',
      });
      final prefs = await SharedPreferences.getInstance();
      final mockClient = MockClient((request) async => http.Response('{"status":"ok"}', 200));

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
          localServerPickerOnLaunchProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('server_picker_option_test')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('server_picker_continue_button')));
      await tester.pumpAndSettle();

      expect(find.byType(LocalServerPickerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(container.read(syncSettingsProvider).serverUrl, equals(kTestSyncServerUrl));
      expect(prefs.getString('server_url'), equals(kTestSyncServerUrl));
      expect(prefs.getString('server_url_SKU-OLD'), isNull);
    });

    testWidgets('validates custom URL and normalizes valid custom URL on continue', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String? pickedUrl;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalServerPickerScreen(
            initialServerUrl: kLocalSyncServerUrl,
            onServerSelected: (url) => pickedUrl = url,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('server_picker_option_custom')));
      await tester.pumpAndSettle();

      // Empty custom URL shows inline error
      await tester.tap(find.byKey(const ValueKey('server_picker_continue_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid server URL'), findsOneWidget);
      expect(pickedUrl, isNull);

      // Valid custom URL is normalized and passed to callback
      await tester.enterText(
        find.byKey(const ValueKey('server_picker_custom_url_field')),
        '192.168.1.42:8080/',
      );
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid server URL'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('server_picker_continue_button')));
      await tester.pumpAndSettle();
      expect(pickedUrl, equals('http://192.168.1.42:8080'));
    });
  });

  group('Debug Mode - Emulate Live Tests', () {
    test('setEmulateLiveEnabled persists flag and updates effective providers without changing serverUrl', () async {
      SharedPreferences.setMockInitialValues({
        'debug_emulate_ios': true,
        'experimental_features_enabled': true,
        'debug_show_language_toggle': true,
        'server_url': kTestSyncServerUrl,
      });
      final prefs = await SharedPreferences.getInstance();
      final mockClient = MockClient((request) async => http.Response('{"status":"ok"}', 200));

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(syncSettingsProvider).emulateLiveEnabled, isFalse);
      expect(container.read(effectiveAppEnvironmentProvider), AppEnvironment.test);
      expect(container.read(effectiveExperimentalFeaturesEnabledProvider), isTrue);
      expect(container.read(effectiveShowLanguageToggleEnabledProvider), isTrue);

      container.read(syncSettingsProvider.notifier).setEmulateLiveEnabled(true);
      expect(prefs.getBool('debug_emulate_live'), isTrue);
      expect(container.read(syncSettingsProvider).emulateLiveEnabled, isTrue);
      expect(container.read(effectiveAppEnvironmentProvider), AppEnvironment.production);
      expect(container.read(effectiveExperimentalFeaturesEnabledProvider), isFalse);
      expect(container.read(effectiveShowLanguageToggleEnabledProvider), isFalse);
      expect(container.read(syncSettingsProvider).serverUrl, kTestSyncServerUrl);
      expect(prefs.getBool('debug_emulate_ios'), isTrue);
      expect(prefs.getBool('experimental_features_enabled'), isTrue);
      expect(prefs.getBool('debug_show_language_toggle'), isTrue);

      container.read(syncSettingsProvider.notifier).setEmulateLiveEnabled(false);
      expect(prefs.getBool('debug_emulate_live'), isFalse);
      expect(container.read(effectiveAppEnvironmentProvider), AppEnvironment.test);
      expect(container.read(effectiveExperimentalFeaturesEnabledProvider), isTrue);
      expect(container.read(effectiveShowLanguageToggleEnabledProvider), isTrue);
      expect(container.read(syncSettingsProvider).serverUrl, kTestSyncServerUrl);
    });

    testWidgets('SettingsScreen toggles Emulate Live cleanly in test env and hides Debug Mode in production', (tester) async {
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'debug_emulate_ios': true,
        'experimental_features_enabled': true,
        'debug_show_language_toggle': true,
        'ugc_terms_accepted': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final mockClient = MockClient((request) async => http.Response('{"status":"ok"}', 200));

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(overrideIsWeb: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially in test env with Emulate iOS + Event Data Import + Language Toggle enabled
      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Experimental Features - Test/Local only'), findsNothing);
      expect(find.text('Emulate iOS'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_reset_terms_tile')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_event_data_import_checkbox')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_show_language_toggle_checkbox')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_emulate_live_checkbox')), findsOneWidget);
      expect(
        find.text('Show the UI as a live build. This toggle remains visible for debugging and will not appear on live builds.'),
        findsOneWidget,
      );
      expect(find.text('Import Event Data'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('debug_emulate_ios_checkbox'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('debug_event_data_import_checkbox'))).dy),
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('debug_event_data_import_checkbox'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('debug_show_language_toggle_checkbox'))).dy),
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('debug_show_language_toggle_checkbox'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('debug_emulate_live_checkbox'))).dy),
      );
      // Emulate iOS hides Change Log and View Source
      expect(find.text('Change Log'), findsNothing);
      expect(find.text('View Source'), findsNothing);

      // Enable Emulate Live
      await tester.tap(find.byKey(const ValueKey('debug_emulate_live_checkbox')));
      await tester.pumpAndSettle();

      expect(prefs.getBool('debug_emulate_live'), isTrue);
      expect(find.text('Sync Server Configuration - Test/Local only'), findsNothing);
      expect(find.text('Language'), findsNothing);
      expect(find.text('Import Event Data'), findsNothing);
      expect(find.byKey(const ValueKey('debug_emulate_ios_checkbox')), findsNothing);
      expect(find.byKey(const ValueKey('debug_reset_terms_tile')), findsNothing);
      expect(find.byKey(const ValueKey('debug_event_data_import_checkbox')), findsNothing);
      expect(find.byKey(const ValueKey('debug_show_language_toggle_checkbox')), findsNothing);
      // Debug Mode - Test/Local only and Emulate Live remain visible
      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_emulate_live_checkbox')), findsOneWidget);
      // Emulate iOS effect is suppressed while Emulate Live is ON
      expect(find.text('Change Log'), findsOneWidget);
      expect(find.text('View Source'), findsOneWidget);

      // Disable Emulate Live restores everything
      await tester.tap(find.byKey(const ValueKey('debug_emulate_live_checkbox')));
      await tester.pumpAndSettle();

      expect(prefs.getBool('debug_emulate_live'), isFalse);
      expect(find.text('Sync Server Configuration - Test/Local only'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Import Event Data'), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_emulate_ios_checkbox')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_reset_terms_tile')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_event_data_import_checkbox')), findsOneWidget);
      expect(find.byKey(const ValueKey('debug_show_language_toggle_checkbox')), findsOneWidget);
      expect(find.text('Change Log'), findsNothing);
      expect(find.text('View Source'), findsNothing);

      // Production hides entire Debug Mode section even when debug_emulate_live is persisted true
      await prefs.setBool('debug_emulate_live', true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          ],
          child: const MaterialApp(
            home: SettingsScreen(overrideIsWeb: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Debug Mode - Test/Local only'), findsNothing);
      expect(find.byKey(const ValueKey('debug_emulate_live_checkbox')), findsNothing);
    });

    testWidgets('HomeScreen hides LOCAL/TEST badge and RoboRefApp skips launch picker when Emulate Live is on', (tester) async {
      HomeScreen.resetDeepLinkCheckForTesting();
      SharedPreferences.setMockInitialValues({
        'debug_emulate_live': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final mockClient = MockClient((request) async => http.Response('{"status":"ok"}', 200));

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
          localServerPickerOnLaunchProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Skips LocalServerPickerScreen and uses live title
      expect(find.byType(LocalServerPickerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, 'RoboRef');
      expect(find.text('LOCAL'), findsNothing);
      expect(find.text('TEST'), findsNothing);

      // Toggling Emulate Live OFF mid-session restores LOCAL badge without hijacking with LocalServerPickerScreen
      container.read(syncSettingsProvider.notifier).setEmulateLiveEnabled(false);
      await tester.pumpAndSettle();

      expect(find.byType(LocalServerPickerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('LOCAL'), findsOneWidget);
      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(updatedApp.title, 'RoboRef Local');
    });
  });
}

