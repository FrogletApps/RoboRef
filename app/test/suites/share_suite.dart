import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roboref/core/widgets/qr_image_view.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/services/share_client.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareClient Network Tests', () {
    test('getServerTypeDisplayName categorizes cloud and other servers properly', () {
      expect(getServerTypeDisplayName('https://roboref.app'), equals('RoboRef Cloud Server'));
      expect(getServerTypeDisplayName('https://test.roboref.app'), equals('RoboRef Cloud Server'));
      expect(getServerTypeDisplayName('https://my-worker.workers.dev'), equals('RoboRef Cloud Server'));
      expect(getServerTypeDisplayName('http://localhost:8080'), equals('Other Server'));
      expect(getServerTypeDisplayName('http://roboref.local:8080'), equals('Other Server'));
      expect(getServerTypeDisplayName('http://192.168.1.50:8080'), equals('Other Server'));
    });

    test('buildJoinUrl constructs correct URLs for test, prod, and custom servers', () {
      // 1. Test server URL -> targets test.roboref.app
      expect(
        buildJoinUrl(
          shareId: 'ABC123',
          sku: 'RE-VRC-24-1234',
          serverUrl: 'https://test.roboref.app',
        ),
        equals('https://test.roboref.app?joinShare=ABC123&sku=RE-VRC-24-1234'),
      );

      // 2. Test environment with cloud server -> targets test.roboref.app
      expect(
        buildJoinUrl(
          shareId: 'XYZ789',
          sku: 'RE-VRC-24-9999',
          serverUrl: 'https://roboref.app',
          environment: AppEnvironment.test,
        ),
        equals('https://test.roboref.app?joinShare=XYZ789&sku=RE-VRC-24-9999'),
      );

      // 3. Web origin with test domain -> targets test.roboref.app
      expect(
        buildJoinUrl(
          shareId: 'TEST01',
          sku: 'RE-VRC-24-5555',
          serverUrl: 'https://roboref.app',
          webOrigin: 'https://test.roboref.app',
          isWeb: true,
        ),
        equals('https://test.roboref.app?joinShare=TEST01&sku=RE-VRC-24-5555'),
      );

      // 4. Production cloud server -> targets roboref.app
      expect(
        buildJoinUrl(
          shareId: 'ABC123',
          sku: 'RE-VRC-24-1234',
          serverUrl: 'https://roboref.app',
          environment: AppEnvironment.production,
        ),
        equals('https://roboref.app?joinShare=ABC123&sku=RE-VRC-24-1234'),
      );

      // 5. Local LAN server -> preserves LAN address without trailing slash
      expect(
        buildJoinUrl(
          shareId: 'LAN123',
          sku: 'RE-VRC-24-1234',
          serverUrl: 'http://192.168.1.100:8080/',
        ),
        equals('http://192.168.1.100:8080?joinShare=LAN123&sku=RE-VRC-24-1234'),
      );

      expect(
        buildJoinUrl(
          shareId: 'LAN456',
          sku: 'RE-VRC-24-1234',
          serverUrl: 'http://roboref.local:8080',
        ),
        equals('http://roboref.local:8080?joinShare=LAN456&sku=RE-VRC-24-1234'),
      );
    });

    test('checkActiveShares parses response list correctly', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/check' && request.url.queryParameters['sku'] == 'RE-VRC-24-1234') {
          return http.Response(
            jsonEncode({
              'sku': 'RE-VRC-24-1234',
              'activeShares': [
                {
                  'id': 'ABC123',
                  'sku': 'RE-VRC-24-1234',
                  'adminRefereeName': 'Alice Ref',
                  'participantCount': 2,
                  'createdAt': 1000,
                }
              ]
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final client = ShareClient(baseUrl: 'http://test.local', httpClient: mockClient);
      final list = await client.checkActiveShares('RE-VRC-24-1234');

      expect(list.length, equals(1));
      expect(list[0].id, equals('ABC123'));
      expect(list[0].adminRefereeName, equals('Alice Ref'));
      expect(list[0].participantCount, equals(2));
    });

    test('createShareSession handles success and 409 conflict responses', () async {
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body);
        if (body['sku'] == 'CONFLICT-SKU' && body['force'] != true) {
          return http.Response(
            jsonEncode({
              'error': 'SHARE_ALREADY_EXISTS',
              'message': 'A share session already exists hosted by Bob Ref',
              'existingShares': [
                {
                  'id': 'XYZ789',
                  'sku': 'CONFLICT-SKU',
                  'adminRefereeName': 'Bob Ref',
                  'participantCount': 1,
                  'createdAt': 2000,
                }
              ]
            }),
            409,
          );
        }

        return http.Response(
          jsonEncode({
            'success': true,
            'session': {
              'id': 'NEW123',
              'sku': body['sku'],
              'adminDeviceId': body['adminDeviceId'],
              'adminRefereeName': body['adminRefereeName'],
              'createdAt': 3000,
              'updatedAt': 3000,
              'participants': [
                {
                  'deviceId': body['adminDeviceId'],
                  'refereeName': body['adminRefereeName'],
                  'role': 'admin',
                  'joinedAt': 3000,
                }
              ]
            }
          }),
          200,
        );
      });

      final client = ShareClient(baseUrl: 'http://test.local', httpClient: mockClient);

      // 1. Success creation
      final res1 = await client.createShareSession(
        sku: 'NORMAL-SKU',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(res1.success, isTrue);
      expect(res1.session?.id, equals('NEW123'));
      expect(res1.session?.participants.length, equals(1));

      // 2. Conflict response
      final res2 = await client.createShareSession(
        sku: 'CONFLICT-SKU',
        adminDeviceId: 'dev-2',
        adminRefereeName: 'Charlie',
      );
      expect(res2.success, isFalse);
      expect(res2.isConflict, isTrue);
      expect(res2.conflictMessage, contains('Bob Ref'));
      expect(res2.existingShares.length, equals(1));
    });

    test('createShareSession handles exceptions and general HTTP errors', () async {
      final mockThrowClient = MockClient((request) async {
        throw Exception('Network connection failed');
      });

      final clientWithException = ShareClient(baseUrl: 'http://test.local', httpClient: mockThrowClient);
      final exceptionResult = await clientWithException.createShareSession(
        sku: 'SKU1',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );

      expect(exceptionResult.success, isFalse);
      expect(exceptionResult.errorMessage, equals('Exception: Network connection failed'));

      final mockErrorClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'INTERNAL_SERVER_ERROR',
          }),
          500,
        );
      });

      final clientWithError = ShareClient(baseUrl: 'http://test.local', httpClient: mockErrorClient);
      final errorResult = await clientWithError.createShareSession(
        sku: 'SKU1',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );

      expect(errorResult.success, isFalse);
      expect(errorResult.errorMessage, equals('INTERNAL_SERVER_ERROR'));
    });

    test('leaveShareSession handles admin block and normal leave', () async {
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body);
        if (body['deviceId'] == 'admin-blocked') {
          return http.Response(
            jsonEncode({
              'error': 'ADMIN_CANNOT_LEAVE_WITH_ACTIVE_PARTICIPANTS',
              'message': 'The admin cannot leave while other referees are in the session.',
            }),
            400,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'deleted': true,
            'remainingCount': 0,
          }),
          200,
        );
      });

      final client = ShareClient(baseUrl: 'http://test.local', httpClient: mockClient);

      final blocked = await client.leaveShareSession(shareId: 'S1', deviceId: 'admin-blocked');
      expect(blocked.success, isFalse);
      expect(blocked.isAdminBlocked, isTrue);

      final ok = await client.leaveShareSession(shareId: 'S1', deviceId: 'member-1');
      expect(ok.success, isTrue);
      expect(ok.deleted, isTrue);
    });

    test('leaveShareSession handles exceptions and general HTTP errors', () async {
      final mockThrowClient = MockClient((request) async {
        throw Exception('Network connection failed');
      });

      final clientWithException = ShareClient(baseUrl: 'http://test.local', httpClient: mockThrowClient);
      final exceptionResult = await clientWithException.leaveShareSession(shareId: 'S1', deviceId: 'dev-1');

      expect(exceptionResult.success, isFalse);
      expect(exceptionResult.errorMessage, equals('Exception: Network connection failed'));

      final mockErrorClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': 'INTERNAL_SERVER_ERROR',
          }),
          500,
        );
      });

      final clientWithError = ShareClient(baseUrl: 'http://test.local', httpClient: mockErrorClient);
      final errorResult = await clientWithError.leaveShareSession(shareId: 'S1', deviceId: 'dev-1');

      expect(errorResult.success, isFalse);
      expect(errorResult.errorMessage, equals('INTERNAL_SERVER_ERROR'));
    });

    test('updateRefereeName sends correct request and parses session with previousNames', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, equals('/api/share/update-name'));
        final body = jsonDecode(request.body);
        expect(body['deviceId'], equals('dev-1'));
        expect(body['refereeName'], equals('New Ref Name'));
        expect(body['shareId'], equals('ABC123'));

        return http.Response(
          jsonEncode({
            'success': true,
            'session': {
              'id': 'ABC123',
              'sku': 'SKU1',
              'adminDeviceId': 'dev-1',
              'adminRefereeName': 'New Ref Name',
              'createdAt': 100,
              'updatedAt': 200,
              'participants': [
                {
                  'deviceId': 'dev-1',
                  'refereeName': 'New Ref Name',
                  'role': 'admin',
                  'joinedAt': 100,
                  'previousNames': ['Old Ref Name'],
                }
              ],
            },
          }),
          200,
        );
      });

      final client = ShareClient(baseUrl: 'http://test.local', httpClient: mockClient);
      final session = await client.updateRefereeName(
        deviceId: 'dev-1',
        refereeName: 'New Ref Name',
        shareId: 'ABC123',
      );

      expect(session, isNotNull);
      expect(session!.adminRefereeName, equals('New Ref Name'));
      expect(session.participants.first.previousNames, equals(['Old Ref Name']));
    });

    test('ShareClient normalizes trailing slashes and missing scheme in baseUrl', () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'success': true,
            'session': {
              'id': 'NORM12',
              'sku': 'RE-VRC-26-1234',
              'adminDeviceId': 'dev-1',
              'adminRefereeName': 'Alice',
              'createdAt': 100,
              'updatedAt': 100,
              'participants': [],
            },
          }),
          200,
        );
      });

      final trailingSlashClient = ShareClient(
        baseUrl: 'https://test.roboref.app/',
        httpClient: mockClient,
      );
      final res1 = await trailingSlashClient.createShareSession(
        sku: 'RE-VRC-26-1234',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(res1.success, isTrue);
      expect(capturedUri?.toString(), equals('https://test.roboref.app/api/share/create'));

      final schemeLessClient = ShareClient(
        baseUrl: 'roboref.local:8080/',
        httpClient: mockClient,
      );
      final res2 = await schemeLessClient.createShareSession(
        sku: 'RE-VRC-26-1234',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(res2.success, isTrue);
      expect(capturedUri?.toString(), equals('http://roboref.local:8080/api/share/create'));
    });

    test('createShareSession safely handles null, HTML, or missing session payloads without null check errors', () async {
      // 1. JSON "null" body
      final nullBodyClient = ShareClient(
        baseUrl: 'https://test.roboref.app',
        httpClient: MockClient((_) async => http.Response('null', 200)),
      );
      final nullRes = await nullBodyClient.createShareSession(
        sku: 'SKU1',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(nullRes.success, isFalse);
      expect(nullRes.errorMessage, isNot(contains('Null check operator')));

      // 2. 200 response with session: null
      final nullSessionClient = ShareClient(
        baseUrl: 'https://test.roboref.app',
        httpClient: MockClient(
          (_) async => http.Response(jsonEncode({'success': true, 'session': null}), 200),
        ),
      );
      final nullSessionRes = await nullSessionClient.createShareSession(
        sku: 'SKU1',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(nullSessionRes.success, isFalse);
      expect(nullSessionRes.errorMessage, isNot(contains('Null check operator')));

      // 3. HTML response (e.g. SPA fallback or proxy error)
      final htmlClient = ShareClient(
        baseUrl: 'https://test.roboref.app',
        httpClient: MockClient(
          (_) async => http.Response('<!DOCTYPE html><html><body>Error</body></html>', 502),
        ),
      );
      final htmlRes = await htmlClient.createShareSession(
        sku: 'SKU1',
        adminDeviceId: 'dev-1',
        adminRefereeName: 'Alice',
      );
      expect(htmlRes.success, isFalse);
      expect(htmlRes.errorMessage, contains('502'));
    });

    test('getShareStatusResult parses active expiresAt, ended/expired responses, and ignores transient errors', () async {
      final expiresAtMs = 1790000000000;
      final mockClient = MockClient((request) async {
        final shareId = request.url.queryParameters['shareId'];
        switch (shareId) {
          case 'ACTIVE':
            return http.Response(
              jsonEncode({
                'success': true,
                'session': {
                  'id': 'ACTIVE',
                  'sku': 'RE-V5RC-26-1234',
                  'adminDeviceId': 'dev-1',
                  'adminRefereeName': 'Alice',
                  'createdAt': 1000,
                  'updatedAt': 2000,
                  'expiresAt': expiresAtMs,
                  'participants': [],
                },
              }),
              200,
            );
          case 'ENDED404':
            return http.Response(
              jsonEncode({
                'error': 'Share session not found or has ended',
                'ended': true,
              }),
              404,
            );
          case 'EXP410':
            return http.Response(
              jsonEncode({
                'error': 'Share session has expired',
                'expired': true,
              }),
              410,
            );
          case 'EXP404':
            return http.Response(
              jsonEncode({
                'error': 'Session expired',
                'expired': true,
              }),
              404,
            );
          case 'EMPTY404':
            return http.Response('{}', 404);
          case 'HTML404':
            return http.Response('<html><body>Not Found</body></html>', 404);
          case 'ERR500':
            return http.Response(jsonEncode({'error': 'INTERNAL_SERVER_ERROR'}), 500);
          case 'THROW':
            throw Exception('Network unreachable');
          default:
            return http.Response('{}', 500);
        }
      });

      final client = ShareClient(baseUrl: 'https://test.roboref.app', httpClient: mockClient);

      final active = await client.getShareStatusResult('ACTIVE');
      expect(active.isActive, isTrue);
      expect(active.isEnded, isFalse);
      expect(active.isExpired, isFalse);
      expect(active.session?.expiresAt, equals(expiresAtMs));

      final ended404 = await client.getShareStatusResult('ENDED404');
      expect(ended404.isActive, isFalse);
      expect(ended404.isEnded, isTrue);
      expect(ended404.isExpired, isFalse);

      final exp410 = await client.getShareStatusResult('EXP410');
      expect(exp410.isActive, isFalse);
      expect(exp410.isEnded, isTrue);
      expect(exp410.isExpired, isTrue);

      final exp404 = await client.getShareStatusResult('EXP404');
      expect(exp404.isActive, isFalse);
      expect(exp404.isEnded, isTrue);
      expect(exp404.isExpired, isTrue);

      for (final id in ['EMPTY404', 'HTML404', 'ERR500', 'THROW']) {
        final res = await client.getShareStatusResult(id);
        expect(res.isActive, isFalse, reason: 'Failed for $id');
        expect(res.isEnded, isFalse, reason: 'Failed for $id');
        expect(res.isExpired, isFalse, reason: 'Failed for $id');
        expect(res.session, isNull, reason: 'Failed for $id');
      }
    });

    test('leaveShareSession treats 410 and ended 404 as clean deleted success', () async {
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['shareId'] == 'EXP410') {
          return http.Response(jsonEncode({'error': 'Session expired', 'expired': true}), 410);
        }
        if (body['shareId'] == 'ENDED404') {
          return http.Response(
            jsonEncode({'error': 'Share session not found or has ended', 'ended': true}),
            404,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ShareClient(baseUrl: 'https://test.roboref.app', httpClient: mockClient);

      final res410 = await client.leaveShareSession(shareId: 'EXP410', deviceId: 'dev-1');
      expect(res410.success, isTrue);
      expect(res410.deleted, isTrue);
      expect(res410.remainingCount, equals(0));

      final resEnded404 = await client.leaveShareSession(shareId: 'ENDED404', deviceId: 'dev-1');
      expect(resEnded404.success, isTrue);
      expect(resEnded404.deleted, isTrue);
      expect(resEnded404.remainingCount, equals(0));

      final resEmpty404 = await client.leaveShareSession(shareId: 'EMPTY404', deviceId: 'dev-1');
      expect(resEmpty404.success, isFalse);
    });
  });

  group('EventShareSheet Widget Tests', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-VRC-24-9999',
        'referee_name': 'Test Head Ref',
        'device_id': 'device-test-123',
        'server_url': 'http://localhost:8080',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());

      // Seed test event
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-VRC-24-9999',
          name: '2024 VEX National Championship',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('Renders Local-Only view with Share Event button by default', (tester) async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Event Sharing'), findsOneWidget);
      expect(find.text('Event Sharing & Sync'), findsNothing);
      expect(find.text('RE-VRC-24-9999'), findsWidgets);
      expect(find.text('LOCAL ONLY'), findsOneWidget);
      expect(find.text('Notes are stored on this device'), findsOneWidget);
      expect(find.text('Your Name'), findsOneWidget);
      expect(find.text('Test Head Ref'), findsOneWidget);
      expect(find.text('Join an existing share'), findsOneWidget);
      expect(find.text('Enter 6-Digit Share Code'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Start a new share'), findsOneWidget);
      expect(find.text('Share Event Online'), findsOneWidget);

      // Verify vertical section order:
      // Join an existing share -> Start a new share -> Your Name -> Local Only
      final joinHeaderY = tester.getTopLeft(find.text('Join an existing share')).dy;
      final codeInputY = tester.getTopLeft(find.text('Enter 6-Digit Share Code')).dy;
      final joinButtonY = tester.getTopLeft(find.text('Join')).dy;
      final startHeaderY = tester.getTopLeft(find.text('Start a new share')).dy;
      final shareButtonY = tester.getTopLeft(find.text('Share Event Online')).dy;
      final yourNameLabelY = tester.getTopLeft(find.text('Your Name')).dy;
      final refereeNameValueY = tester.getTopLeft(find.text('Test Head Ref')).dy;
      final localOnlyBadgeRect = tester.getRect(find.text('LOCAL ONLY'));
      final localOnlyTitleRect = tester.getRect(find.text('Notes are stored on this device'));

      expect(joinHeaderY, lessThan(codeInputY));
      expect(codeInputY, lessThan(startHeaderY));
      expect(joinButtonY, lessThan(startHeaderY));
      expect(startHeaderY, lessThan(shareButtonY));
      expect(shareButtonY, lessThan(yourNameLabelY));
      expect(yourNameLabelY, lessThan(refereeNameValueY));
      expect(refereeNameValueY, lessThan(localOnlyBadgeRect.top));

      // Verify "Notes are stored on this device" sits to the right of the LOCAL ONLY pill on the same line
      expect(localOnlyTitleRect.left, greaterThan(localOnlyBadgeRect.right));
      expect((localOnlyTitleRect.center.dy - localOnlyBadgeRect.center.dy).abs(), lessThan(10));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Header places SKU to the left of Event Sharing title on same line and full event name on a new line below', (tester) async {
      final seededEvent = await db.getEventBySku('RE-VRC-24-9999');
      expect(seededEvent, isNotNull);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(seededEvent)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final titleFinder = find.text('Event Sharing');
      final skuFinder = find.text('RE-VRC-24-9999');
      final nameFinder = find.text('2024 VEX National Championship');

      expect(titleFinder, findsOneWidget);
      expect(skuFinder, findsOneWidget);
      expect(nameFinder, findsOneWidget);

      final titleRect = tester.getRect(titleFinder);
      final skuRect = tester.getRect(skuFinder);
      final nameRect = tester.getRect(nameFinder);

      // SKU code sits to the left of the "Event Sharing" title on the same line
      expect((titleRect.center.dy - skuRect.center.dy).abs(), lessThan(10));
      expect(skuRect.right, lessThan(titleRect.left));

      // Full event name is on a new line below and starts at the leading edge (not indented under the title)
      expect(nameRect.top, greaterThanOrEqualTo(titleRect.bottom));
      expect(nameRect.top, greaterThanOrEqualTo(skuRect.bottom));
      expect(nameRect.left, lessThan(titleRect.left));
      expect(nameRect.left, closeTo(16.0, 1.0));

      // Event name text widget should not clip to a single line
      final nameWidget = tester.widget<Text>(nameFinder);
      expect(nameWidget.maxLines, isNull);
      expect(nameWidget.overflow, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Renders Shared Online Host / Admin view when event is shared', (tester) async {
      // Mark event as shared in DB
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'admin',
        adminRefereeName: 'Test Head Ref',
        adminDeviceId: 'device-test-123',
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Sharing: Other Server (Host / Admin)'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('CODE88'), findsOneWidget);
      expect(find.text('Copy Join Link'), findsOneWidget);
      expect(find.text('Close Share Session'), findsOneWidget);
      expect(find.text('Close & Delete Share Session'), findsNothing);
      expect(find.text('Connected Referees (1)'), findsOneWidget);
      expect(find.text('Test Head Ref'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Closing a shared session shows updated labels and dismisses sheet smoothly without flickering to local-only view', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'admin',
        adminRefereeName: 'Test Head Ref',
        adminDeviceId: 'device-test-123',
      );

      final leaveCompleter = Completer<http.Response>();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'CODE88',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-test-123',
                'adminRefereeName': 'Test Head Ref',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': 'Test Head Ref',
                    'role': 'admin',
                    'joinedAt': 1000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/leave') {
          return leaveCompleter.future;
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: ctx,
                      isScrollControlled: true,
                      builder: (_) => const EventShareSheet(sku: 'RE-VRC-24-9999'),
                    );
                  },
                  child: const Text('Open Share Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Share Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Close Share Session'), findsOneWidget);

      await tester.tap(find.text('Close Share Session'));
      await tester.pumpAndSettle();

      // Dialog uses updated title and confirm button text
      expect(find.text('Close Shared Session'), findsOneWidget);
      expect(find.text('Close & Delete Share?'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Close'), findsOneWidget);
      expect(find.text('Close & Delete'), findsNothing);

      // Tap Close and inspect intermediate frames while leaveShare is in flight
      await tester.tap(find.widgetWithText(ElevatedButton, 'Close'));
      await tester.pump();

      // Sheet remains frozen on Shared Online view (no flicker to local-only view)
      expect(find.text('CODE88'), findsOneWidget);
      expect(find.text('Join an existing share'), findsNothing);
      expect(find.text('LOCAL ONLY'), findsNothing);

      // Complete network call and step through dismissal animation frames
      leaveCompleter.complete(
        http.Response(jsonEncode({'success': true, 'deleted': true}), 200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Even mid-dismissal animation, local-only view must never appear
      expect(find.text('Join an existing share'), findsNothing);
      expect(find.text('LOCAL ONLY'), findsNothing);

      await tester.pumpAndSettle();

      // Share sheet has slid away completely
      expect(find.byType(EventShareSheet), findsNothing);
      expect(find.text('Open Share Sheet'), findsOneWidget);
      expect(find.text('Share session closed and cloud data deleted.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet omits header name history (i) button and opens per-referee name history popup', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'admin',
        adminRefereeName: 'Head Ref Current',
        adminDeviceId: 'device-test-123',
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'CODE88',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-test-123',
                'adminRefereeName': 'Head Ref Current',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': 'Head Ref Current',
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': ['Initial Ref', 'Ref Level 1'],
                  },
                  {
                    'deviceId': 'device-member-456',
                    'refereeName': 'Head Ref Bob',
                    'role': 'member',
                    'joinedAt': 1100,
                    'previousNames': <String>[],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Connected Referees section header does NOT have the Referee name history info icon
      expect(find.byTooltip('Referee name history'), findsNothing);

      // Verify individual referee item still has info icon
      final refereeInfoBtn = find.byTooltip('Previous names for Head Ref Current');
      expect(refereeInfoBtn, findsOneWidget);

      // Tap referee info button
      await tester.tap(refereeInfoBtn);
      await tester.pumpAndSettle();

      // Individual Name History dialog appears
      expect(find.text('Name History'), findsOneWidget);
      expect(find.text('Current Name: Head Ref Current'), findsOneWidget);
      expect(find.text('Previous names at this event:'), findsOneWidget);
      expect(find.text('Initial Ref'), findsOneWidget);
      expect(find.text('Ref Level 1'), findsOneWidget);

      // Close individual dialog
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Name History'), findsNothing);

      // Tapping own row (not a button) opens Change Your Name dialog
      await tester.tap(find.text('Head Ref Current'));
      await tester.pumpAndSettle();
      expect(find.text('Change Your Name'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Change Your Name'), findsNothing);

      // Tapping another participant's row (even as admin) opens Name History dialog
      await tester.tap(find.text('Head Ref Bob'));
      await tester.pumpAndSettle();
      expect(find.text('Name History'), findsOneWidget);
      expect(find.text('Current Name: Head Ref Bob'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Name History'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });



    testWidgets('Incident notes stay strictly local when event is not shared', (tester) async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );

      final incidentController = container.read(incidentControllerProvider.notifier);

      // Add a note while event is local only
      await incidentController.addNote(
        teamNumber: '9999A',
        ruleCodes: ['G1'],
        severity: 'minor',
        notes: 'Local incident note',
      );

      // Verify note is saved in SQLite database
      final notes = await db.getUnsyncedNotes();
      expect(notes.length, equals(1));
      expect(notes[0].teamNumber, equals('9999A'));
      expect(notes[0].isSynced, isFalse);

      // Trigger sync manually while unshared - should NOT sync / remains local
      await incidentController.triggerSync();

      final unsyncedAfter = await db.getUnsyncedNotes();
      expect(unsyncedAfter.length, equals(1)); // Still marked unsynced because it was not pushed

      container.dispose();
    });

    testWidgets('EventWorkspaceScreen updates share icon reactively when switching between shared and unshared events', (tester) async {
      // Event 1 is unshared
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'EVENT-LOCAL',
          name: 'Local Tournament',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          isShared: const Value(false),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      // Event 2 is shared with admin role
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'EVENT-SHARED',
          name: 'Shared Tournament',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          isShared: const Value(true),
          shareId: const Value('SHAR12'),
          shareRole: const Value('admin'),
          adminRefereeName: const Value('Head Referee'),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );

      // Set to EVENT-LOCAL
      container.read(syncSettingsProvider.notifier).setSku('EVENT-LOCAL');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expect share_outlined icon for local event
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);
      expect(find.byIcon(Icons.share), findsNothing);

      // Switch to EVENT-SHARED
      container.read(syncSettingsProvider.notifier).setSku('EVENT-SHARED');
      await tester.pumpAndSettle();

      // Expect active share icon (Icons.share) immediately without tapping
      expect(find.byIcon(Icons.share), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Tapping Share Event Online creates share and persists state even if SKU row was not pre-inserted', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'NEW777',
                'sku': body['sku'],
                'adminDeviceId': body['adminDeviceId'],
                'adminRefereeName': body['adminRefereeName'],
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': body['adminDeviceId'],
                    'refereeName': body['adminRefereeName'],
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'DEMO-UNSEEDED-2026'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Null check operator used on a null value'), findsNothing);
      expect(find.text('Share Event Online'), findsOneWidget);

      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();

      expect(find.text('Null check operator used on a null value'), findsNothing);
      expect(find.text('NEW777'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);

      final savedEvent = await db.getEventBySku('DEMO-UNSEEDED-2026');
      expect(savedEvent, isNotNull);
      expect(savedEvent!.isShared, isTrue);
      expect(savedEvent.shareId, equals('NEW777'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Conflict card requires entering a share code before joining an existing session', (tester) async {
      final joinRequests = <Map<String, dynamic>>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['force'] != true) {
            return http.Response(
              jsonEncode({
                'error': 'SHARE_ALREADY_EXISTS',
                'message': 'A share session already exists hosted by Head Referee',
                'existingShares': [
                  {
                    'id': 'SEC999',
                    'sku': 'RE-VRC-24-9999',
                    'adminRefereeName': 'Head Referee',
                    'participantCount': 2,
                    'createdAt': 1000,
                  }
                ],
              }),
              409,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'FORCED1',
                'sku': body['sku'],
                'adminDeviceId': body['adminDeviceId'],
                'adminRefereeName': body['adminRefereeName'],
                'createdAt': 2000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': body['adminDeviceId'],
                    'refereeName': body['adminRefereeName'],
                    'role': 'admin',
                    'joinedAt': 2000,
                  }
                ],
              },
            }),
            200,
          );
        }

        if (request.url.path == '/api/share/join') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          joinRequests.add(body);
          if (body['shareId'] == 'SEC999') {
            return http.Response(
              jsonEncode({
                'success': true,
                'session': {
                  'id': 'SEC999',
                  'sku': 'RE-VRC-24-9999',
                  'adminDeviceId': 'device-host-001',
                  'adminRefereeName': 'Head Referee',
                  'createdAt': 1000,
                  'updatedAt': 2000,
                  'participants': [
                    {
                      'deviceId': 'device-host-001',
                      'refereeName': 'Head Referee',
                      'role': 'admin',
                      'joinedAt': 1000,
                    },
                    {
                      'deviceId': body['deviceId'],
                      'refereeName': body['refereeName'],
                      'role': 'member',
                      'joinedAt': 2000,
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'error': 'SHARE_NOT_FOUND'}), 404);
        }

        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Try to host a new share when one already exists
      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();

      // Conflict warning is displayed without any 1-tap "Join Head Referee" bypass button
      expect(find.text('Existing Share Session Found'), findsOneWidget);
      expect(find.text('Join Head Referee'), findsNothing);
      expect(find.text('Enter the share code from Head Referee to join:'), findsOneWidget);
      expect(find.text('Enter 6-Digit Share Code'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Create Separate Share Anyway'), findsOneWidget);

      // 1. Tapping Join without entering a code shows validation error and does not call server
      await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a share code'), findsOneWidget);
      expect(joinRequests, isEmpty);
      expect(container.read(shareControllerProvider).isShared, isFalse);

      // 2. Entering a wrong share code sends ONLY the entered code (never existing.id) and stays unshared
      await tester.enterText(find.byType(TextField), 'WRONG1');
      await tester.pumpAndSettle();
      expect(find.text('Please enter a share code'), findsNothing);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
      await tester.pumpAndSettle();

      expect(joinRequests.length, equals(1));
      expect(joinRequests.first['shareId'], equals('WRONG1'));
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(find.text('Existing Share Session Found'), findsOneWidget);
      expect(find.textContaining('Could not join share session'), findsOneWidget);

      // 3. Entering the valid share code joins the session
      await tester.enterText(find.byType(TextField), 'sec999');
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
      await tester.pumpAndSettle();

      expect(joinRequests.length, equals(2));
      expect(joinRequests.last['shareId'], equals('SEC999'));
      expect(container.read(shareControllerProvider).isShared, isTrue);
      expect(container.read(shareControllerProvider).shareId, equals('SEC999'));
      expect(find.text('SEC999'), findsOneWidget);
      expect(find.text('Joined shared session successfully!'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Conflict card lists all existing sessions when multiple active shares exist', (tester) async {
      final joinRequests = <Map<String, dynamic>>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['force'] != true) {
            return http.Response(
              jsonEncode({
                'error': 'SHARE_ALREADY_EXISTS',
                'message': 'Multiple share sessions already exist',
                'existingShares': [
                  {
                    'id': 'AAA111',
                    'sku': 'RE-VRC-24-9999',
                    'adminRefereeName': 'Alice Head Ref',
                    'participantCount': 1,
                    'createdAt': 1000,
                  },
                  {
                    'id': 'BBB222',
                    'sku': 'RE-VRC-24-9999',
                    'adminRefereeName': 'Bob Division 2',
                    'participantCount': 3,
                    'createdAt': 1500,
                  },
                  {
                    'id': 'CCC333',
                    'sku': 'RE-VRC-24-9999',
                    'adminRefereeName': 'Carol Finals',
                    'participantCount': 2,
                    'createdAt': 2000,
                  },
                ],
              }),
              409,
            );
          }
        }

        if (request.url.path == '/api/share/join') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          joinRequests.add(body);
          if (body['shareId'] == 'BBB222') {
            return http.Response(
              jsonEncode({
                'success': true,
                'session': {
                  'id': 'BBB222',
                  'sku': 'RE-VRC-24-9999',
                  'adminDeviceId': 'device-bob-001',
                  'adminRefereeName': 'Bob Division 2',
                  'createdAt': 1500,
                  'updatedAt': 2500,
                  'participants': [
                    {
                      'deviceId': 'device-bob-001',
                      'refereeName': 'Bob Division 2',
                      'role': 'admin',
                      'joinedAt': 1500,
                    },
                    {
                      'deviceId': body['deviceId'],
                      'refereeName': body['refereeName'],
                      'role': 'member',
                      'joinedAt': 2500,
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'error': 'SHARE_NOT_FOUND'}), 404);
        }

        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();

      // Plural heading, description, and host-neutral prompt are displayed
      expect(find.text('Existing Share Sessions Found'), findsOneWidget);
      expect(
        find.text('3 shared sessions for RE-VRC-24-9999 are already active on the network:'),
        findsOneWidget,
      );
      expect(
        find.text('Enter the share code from one of the hosts to join:'),
        findsOneWidget,
      );

      // All three active sessions are listed with their host and participant counts
      expect(find.text('Alice Head Ref'), findsOneWidget);
      expect(find.text('1 participant'), findsOneWidget);
      expect(find.text('Bob Division 2'), findsOneWidget);
      expect(find.text('3 participants'), findsOneWidget);
      expect(find.text('Carol Finals'), findsOneWidget);
      expect(find.text('2 participants'), findsOneWidget);

      // Share IDs are never exposed in the conflict warning UI
      expect(find.textContaining('AAA111'), findsNothing);
      expect(find.textContaining('BBB222'), findsNothing);
      expect(find.textContaining('CCC333'), findsNothing);

      // User can join any of the listed sessions by entering its share code
      await tester.enterText(find.byType(TextField), 'bbb222');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
      await tester.pumpAndSettle();

      expect(joinRequests.length, equals(1));
      expect(joinRequests.first['shareId'], equals('BBB222'));
      expect(container.read(shareControllerProvider).isShared, isTrue);
      expect(container.read(shareControllerProvider).shareId, equals('BBB222'));
      expect(find.text('BBB222'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Failed manual join (HTTP error) suggests checking internet connection and updating RoboRef with liveRegion semantics', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/api/share/join') {
            return http.Response(jsonEncode({'error': 'SHARE_NOT_FOUND'}), 404);
          }
          return http.Response('{}', 404);
        });

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: EventShareSheet(sku: 'RE-VRC-24-9999'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'BAD123');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
        await tester.pumpAndSettle();

        final bannerFinder = find.byKey(const ValueKey('event_share_error_banner'));
        expect(bannerFinder, findsOneWidget);

        final errorTextFinder = find.descendant(
          of: bannerFinder,
          matching: find.textContaining('Could not join share session'),
        );
        expect(errorTextFinder, findsOneWidget);
        expect(
          find.descendant(of: bannerFinder, matching: find.textContaining('internet connection')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: bannerFinder, matching: find.textContaining('latest version of RoboRef')),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(errorTextFinder).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        container.dispose();
        await tester.pump(Duration.zero);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('Failed manual join (network exception) suggests checking internet connection and updating RoboRef', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/join') {
          throw Exception('Network connection failed');
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'ERR123');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Join'));
      await tester.pumpAndSettle();

      final bannerFinder = find.byKey(const ValueKey('event_share_error_banner'));
      expect(bannerFinder, findsOneWidget);
      expect(
        find.descendant(of: bannerFinder, matching: find.textContaining('Could not join share session')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bannerFinder, matching: find.textContaining('internet connection')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bannerFinder, matching: find.textContaining('latest version of RoboRef')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventWorkspaceScreen shows SnackBar with update and connection suggestions when deep-link join fails', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/join') {
          return http.Response(jsonEncode({'error': 'SHARE_NOT_FOUND'}), 404);
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(
              initialSku: 'RE-VRC-24-9999',
              initialJoinShare: 'BAD123',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final snackBarFinder = find.byType(SnackBar);
      expect(snackBarFinder, findsOneWidget);
      expect(
        find.descendant(of: snackBarFinder, matching: find.textContaining('Could not join share session')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: snackBarFinder, matching: find.textContaining('internet connection')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: snackBarFinder, matching: find.textContaining('latest version of RoboRef')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });
  });

  group('Legacy Database Schema Migration Regression Tests', () {
    testWidgets('Upgrades legacy v2 database missing share columns and shares event without null check error', (tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-VRC-26-1001',
        'referee_name': 'Head Ref Jane',
        'device_id': 'device-legacy-1',
        'server_url': 'https://test.roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();

      // Simulate a local database originally created before share columns were added,
      // then upgraded to schemaVersion 2 (which previously only added teams.rank).
      final legacyDb = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL
              );
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                team_name TEXT NOT NULL,
                sku TEXT NOT NULL,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              );
              CREATE TABLE matches (
                match_id TEXT NOT NULL,
                sku TEXT NOT NULL,
                division_id INTEGER NOT NULL,
                name TEXT NOT NULL,
                field TEXT,
                scheduled_time TEXT,
                red_teams_json TEXT NOT NULL,
                blue_teams_json TEXT NOT NULL,
                red_score INTEGER,
                blue_score INTEGER,
                PRIMARY KEY (match_id, sku)
              );
              CREATE TABLE incident_notes (
                id TEXT NOT NULL PRIMARY KEY,
                sku TEXT NOT NULL,
                team_number TEXT NOT NULL,
                match_id TEXT,
                rule_codes_json TEXT NOT NULL,
                severity TEXT NOT NULL,
                notes TEXT NOT NULL,
                referee_name TEXT NOT NULL,
                device_id TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                is_deleted INTEGER NOT NULL DEFAULT 0,
                version INTEGER NOT NULL DEFAULT 0,
                is_synced INTEGER NOT NULL DEFAULT 0
              );
              INSERT INTO events (sku, name, program, season, start_date, end_date, updated_at)
              VALUES ('RE-VRC-26-1001', 'Legacy Regional Qualifier', 'V5RC', '2026-2027', '2026-10-25', '2026-10-26', 1000);
              PRAGMA user_version = 2;
            ''');
          },
        ),
      );
      addTearDown(() async => legacyDb.close());

      final migratedEvent = await legacyDb.getEventBySku('RE-VRC-26-1001');
      expect(migratedEvent, isNotNull);
      expect(migratedEvent!.name, equals('Legacy Regional Qualifier'));
      expect(migratedEvent.isShared, isFalse);
      expect(migratedEvent.isHidden, isFalse);

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'MIGR88',
                'sku': 'RE-VRC-26-1001',
                'adminDeviceId': 'device-legacy-1',
                'adminRefereeName': 'Head Ref Jane',
                'createdAt': 2000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-legacy-1',
                    'refereeName': 'Head Ref Jane',
                    'role': 'admin',
                    'joinedAt': 2000,
                  }
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(legacyDb),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-26-1001'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Null check operator'), findsNothing);
      expect(find.text('Share Event Online'), findsOneWidget);

      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Null check operator'), findsNothing);
      expect(find.text('Sharing: RoboRef Cloud Server (Host / Admin)'), findsOneWidget);
      expect(find.text('MIGR88'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    test('Upgrades earliest v1 database (7-column events) and full v2 database idempotently', () async {
      // 1. Earliest v1 schema (missing venue, city, region, is_hidden, share columns, and teams.rank)
      final v1Db = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                updated_at INTEGER NOT NULL
              );
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                team_name TEXT NOT NULL,
                sku TEXT NOT NULL,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                PRIMARY KEY (team_number, sku)
              );
              INSERT INTO events (sku, name, program, season, start_date, end_date, updated_at)
              VALUES ('RE-VRC-26-0001', 'Earliest V1 Event', 'V5RC', '2026-2027', '2026-08-23', '2026-08-23', 500);
              PRAGMA user_version = 1;
            ''');
          },
        ),
      );
      addTearDown(() async => v1Db.close());

      final v1Event = await v1Db.getEventBySku('RE-VRC-26-0001');
      expect(v1Event, isNotNull);
      expect(v1Event!.isHidden, isFalse);
      expect(v1Event.isShared, isFalse);

      // 2. Full v2 schema (all 16 event columns + teams.rank already present)
      final fullV2Db = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('''
              CREATE TABLE events (
                sku TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                program TEXT NOT NULL,
                season TEXT NOT NULL,
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                venue TEXT,
                city TEXT,
                region TEXT,
                is_hidden INTEGER NOT NULL DEFAULT 0,
                is_shared INTEGER NOT NULL DEFAULT 0,
                share_id TEXT,
                share_role TEXT,
                admin_referee_name TEXT,
                admin_device_id TEXT,
                updated_at INTEGER NOT NULL
              );
              CREATE TABLE teams (
                team_number TEXT NOT NULL,
                team_name TEXT NOT NULL,
                sku TEXT NOT NULL,
                organization TEXT,
                city TEXT,
                region TEXT,
                country TEXT,
                rank INTEGER,
                PRIMARY KEY (team_number, sku)
              );
              INSERT INTO events (sku, name, program, season, start_date, end_date, is_shared, share_id, share_role, updated_at)
              VALUES ('RE-VRC-26-0002', 'Already Shared V2 Event', 'V5RC', '2026-2027', '2026-10-01', '2026-10-01', 1, 'KEEP12', 'admin', 900);
              PRAGMA user_version = 2;
            ''');
          },
        ),
      );
      addTearDown(() async => fullV2Db.close());

      final v2Event = await fullV2Db.getEventBySku('RE-VRC-26-0002');
      expect(v2Event, isNotNull);
      expect(v2Event!.isShared, isTrue);
      expect(v2Event.shareId, equals('KEEP12'));
      expect(v2Event.shareRole, equals('admin'));
    });
  });

  group('Referee Rename from EventShareSheet Tests', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-VRC-24-9999',
        'referee_name': 'Test Head Ref',
        'device_id': 'device-test-123',
        'server_url': 'http://localhost:8080',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());

      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-VRC-24-9999',
          name: '2024 VEX National Championship',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('Local-only EventShareSheet allows users to change their own referee name', (tester) async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Name'), findsOneWidget);
      expect(find.text('Test Head Ref'), findsOneWidget);

      await tester.tap(find.byTooltip('Change your name'));
      await tester.pumpAndSettle();

      expect(find.text('Change Your Name'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Field 1 Lead');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Field 1 Lead'), findsOneWidget);
      expect(container.read(syncSettingsProvider).refereeName, equals('Field 1 Lead'));
      expect(prefs.getString('referee_name'), equals('Field 1 Lead'));
      expect((await db.getRefereeNameMap())['device-test-123'], equals('Field 1 Lead'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Admin can rename themselves and any other connected referee from EventShareSheet', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'admin',
        adminRefereeName: 'Head Referee',
        adminDeviceId: 'device-test-123',
      );
      await prefs.setString('referee_name', 'Head Referee');

      var adminName = 'Head Referee';
      var adminPrev = <String>[];
      var bobName = 'Head Referee';
      var bobPrev = <String>[];
      final capturedRequests = <Map<String, dynamic>>[];

      final mockClient = MockClient((request) async {
        Map<String, dynamic> buildSession() => {
              'id': 'CODE88',
              'sku': 'RE-VRC-24-9999',
              'adminDeviceId': 'device-test-123',
              'adminRefereeName': adminName,
              'createdAt': 1000,
              'updatedAt': 2000,
              'participants': [
                {
                  'deviceId': 'device-test-123',
                  'refereeName': adminName,
                  'role': 'admin',
                  'joinedAt': 1000,
                  'previousNames': adminPrev,
                },
                {
                  'deviceId': 'device-member-456',
                  'refereeName': bobName,
                  'role': 'member',
                  'joinedAt': 1100,
                  'previousNames': bobPrev,
                },
              ],
            };

        if (request.url.path == '/api/share/status') {
          return http.Response(jsonEncode({'success': true, 'session': buildSession()}), 200);
        }
        if (request.url.path == '/api/share/update-name') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          capturedRequests.add(body);
          if (body['deviceId'] == 'device-member-456') {
            bobPrev = [...bobPrev, bobName];
            bobName = body['refereeName'] as String;
          } else if (body['deviceId'] == 'device-test-123') {
            adminPrev = [...adminPrev, adminName];
            adminName = body['refereeName'] as String;
          }
          return http.Response(jsonEncode({'success': true, 'session': buildSession()}), 200);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially both have duplicate name -> disambiguated
      expect(find.text('Head Referee - 1'), findsOneWidget);
      expect(find.text('Head Referee - 2'), findsOneWidget);

      // 1. Admin renames the other referee ("Head Referee - 2")
      final renameOtherBtn = find.byTooltip('Rename Head Referee - 2');
      expect(renameOtherBtn, findsOneWidget);
      await tester.tap(renameOtherBtn);
      await tester.pumpAndSettle();

      expect(find.text('Rename Referee'), findsOneWidget);
      // Editable text field should be pre-filled with base name (not disambiguated suffix)
      final dialogField = tester.widget<TextField>(find.byType(TextField).last);
      expect(dialogField.controller?.text, equals('Head Referee'));

      await tester.enterText(find.byType(TextField).last, 'Field 2 Bob');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Duplicate suffix disappears for admin and Bob is renamed everywhere
      expect(find.text('Field 2 Bob'), findsOneWidget);
      expect(find.text('Head Referee'), findsOneWidget);
      expect(find.text('Head Referee - 1'), findsNothing);
      expect(capturedRequests.length, equals(1));
      expect(capturedRequests.first['deviceId'], equals('device-member-456'));
      expect(capturedRequests.first['refereeName'], equals('Field 2 Bob'));
      expect(capturedRequests.first['adminDeviceId'], equals('device-test-123'));
      expect((await db.getRefereeNameMap())['device-member-456'], equals('Field 2 Bob'));

      // 2. Admin renames themselves
      final renameSelfBtn = find.byTooltip('Change your name');
      expect(renameSelfBtn, findsOneWidget);
      await tester.tap(renameSelfBtn);
      await tester.pumpAndSettle();

      expect(find.text('Change Your Name'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Head Ref Alice');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Head Ref Alice'), findsOneWidget);
      expect(container.read(syncSettingsProvider).refereeName, equals('Head Ref Alice'));
      expect(prefs.getString('referee_name'), equals('Head Ref Alice'));
      expect((await db.getRefereeNameMap())['device-test-123'], equals('Head Ref Alice'));
      expect((await db.getEventBySku('RE-VRC-24-9999'))?.adminRefereeName, equals('Head Ref Alice'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Non-admin member can rename themselves but cannot rename other referees', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'member',
        adminRefereeName: 'Admin Alice',
        adminDeviceId: 'device-admin-999',
      );
      await prefs.setString('referee_name', 'Member Bob');

      var memberName = 'Member Bob';
      var updateCalls = 0;

      final mockClient = MockClient((request) async {
        Map<String, dynamic> buildSession() => {
              'id': 'CODE88',
              'sku': 'RE-VRC-24-9999',
              'adminDeviceId': 'device-admin-999',
              'adminRefereeName': 'Admin Alice',
              'createdAt': 1000,
              'updatedAt': 2000,
              'participants': [
                {
                  'deviceId': 'device-admin-999',
                  'refereeName': 'Admin Alice',
                  'role': 'admin',
                  'joinedAt': 1000,
                  'previousNames': <String>[],
                },
                {
                  'deviceId': 'device-test-123',
                  'refereeName': memberName,
                  'role': 'member',
                  'joinedAt': 1100,
                  'previousNames': <String>[],
                },
                {
                  'deviceId': 'device-other-789',
                  'refereeName': 'Other Ref Sam',
                  'role': 'member',
                  'joinedAt': 1200,
                  'previousNames': <String>[],
                },
              ],
            };

        if (request.url.path == '/api/share/status') {
          return http.Response(jsonEncode({'success': true, 'session': buildSession()}), 200);
        }
        if (request.url.path == '/api/share/update-name') {
          updateCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['deviceId'] == 'device-test-123') {
            memberName = body['refereeName'] as String;
          }
          return http.Response(jsonEncode({'success': true, 'session': buildSession()}), 200);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Member sees edit button ONLY for themselves, NOT for Admin Alice or Other Ref Sam
      expect(find.byTooltip('Change your name'), findsOneWidget);
      expect(find.byTooltip('Rename Admin Alice'), findsNothing);
      expect(find.byTooltip('Rename Other Ref Sam'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

      // Direct controller call to rename another referee as non-admin must be rejected
      final blocked = await container.read(shareControllerProvider.notifier).renameParticipant(
            sku: 'RE-VRC-24-9999',
            targetDeviceId: 'device-other-789',
            newName: 'Unauthorized Name',
          );
      expect(blocked, isFalse);
      expect(updateCalls, equals(0));

      // Member renames themselves from the sharing screen
      await tester.tap(find.byTooltip('Change your name'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'Field 3 Bob');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Field 3 Bob'), findsOneWidget);
      expect(container.read(syncSettingsProvider).refereeName, equals('Field 3 Bob'));
      expect(prefs.getString('referee_name'), equals('Field 3 Bob'));
      expect(updateCalls, equals(1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Admin rename failure keeps dialog open and shows error message', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'admin',
        adminRefereeName: 'Admin Alice',
        adminDeviceId: 'device-test-123',
      );
      await prefs.setString('referee_name', 'Admin Alice');

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'CODE88',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-test-123',
                'adminRefereeName': 'Admin Alice',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': 'Admin Alice',
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': <String>[],
                  },
                  {
                    'deviceId': 'device-member-456',
                    'refereeName': 'Head Ref Bob',
                    'role': 'member',
                    'joinedAt': 1100,
                    'previousNames': <String>[],
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/update-name') {
          return http.Response(jsonEncode({'error': 'Server offline'}), 500);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Rename Head Ref Bob'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'Bob Updated');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Dialog stays open with inline error
      expect(find.text('Rename Referee'), findsOneWidget);
      expect(find.text('Failed to rename referee'), findsWidgets);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('Member adopts name when renamed remotely by admin and SettingsScreen syncs', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'CODE88',
        shareRole: 'member',
        adminRefereeName: 'Admin Alice',
        adminDeviceId: 'device-admin-999',
      );
      await prefs.setString('referee_name', 'Head Referee');

      var serverMemberName = 'Head Referee';
      var updateNameCalls = 0;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'CODE88',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-admin-999',
                'adminRefereeName': 'Admin Alice',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-admin-999',
                    'refereeName': 'Admin Alice',
                    'role': 'admin',
                    'joinedAt': 1000,
                    'previousNames': <String>[],
                  },
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': serverMemberName,
                    'role': 'member',
                    'joinedAt': 1100,
                    'previousNames': serverMemberName == 'Head Referee'
                        ? <String>[]
                        : ['Head Referee'],
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/update-name') {
          updateNameCalls++;
          return http.Response('{}', 200);
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isEventManagePage: true, eventSku: 'RE-VRC-24-9999'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Head Referee'), findsOneWidget);

      // Admin renames this member remotely on server
      serverMemberName = 'Field 4 Charlie';
      await container.read(shareControllerProvider.notifier).refreshShareStatus('RE-VRC-24-9999');
      await tester.pumpAndSettle();

      // Local settings, prefs, Drift DB, and SettingsScreen text field all adopt the new name
      expect(container.read(syncSettingsProvider).refereeName, equals('Field 4 Charlie'));
      expect(prefs.getString('referee_name'), equals('Field 4 Charlie'));
      expect((await db.getRefereeNameMap())['device-test-123'], equals('Field 4 Charlie'));
      expect(find.widgetWithText(TextField, 'Field 4 Charlie'), findsOneWidget);

      // Wait past debounce window to ensure no redundant /api/share/update-name echo is sent
      await tester.pump(const Duration(milliseconds: 700));
      expect(updateNameCalls, equals(0));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet displays copy notice inline inside modal bottom sheet', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        SharedPreferences.setMockInitialValues({
          'current_sku': 'RE-VRC-24-9999',
          'referee_name': 'Head Referee',
          'device_id': 'device-test-123',
          'server_url': 'https://roboref.app',
        });
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(() => db.close());

        await db.upsertEvent(
          EventsCompanion(
            sku: const Value('RE-VRC-24-9999'),
            name: const Value('Test Share Event'),
            program: const Value('V5RC'),
            season: const Value('2026-2027'),
            startDate: const Value('2026-11-29'),
            endDate: const Value('2026-11-29'),
            updatedAt: const Value(1000),
            isShared: const Value(true),
            shareId: const Value('CODE88'),
            shareRole: const Value('admin'),
            adminRefereeName: const Value('Head Referee'),
            adminDeviceId: const Value('device-test-123'),
          ),
        );

        final mockClient = MockClient((request) async {
          if (request.url.path == '/api/share/status') {
            return http.Response(
              jsonEncode({
                'success': true,
                'session': {
                  'id': 'CODE88',
                  'sku': 'RE-VRC-24-9999',
                  'adminDeviceId': 'device-test-123',
                  'adminRefereeName': 'Head Referee',
                  'createdAt': 1000,
                  'updatedAt': 2000,
                  'participants': [
                    {
                      'deviceId': 'device-test-123',
                      'refereeName': 'Head Referee',
                      'role': 'admin',
                      'joinedAt': 1000,
                      'previousNames': <String>[],
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => const EventShareSheet(sku: 'RE-VRC-24-9999'),
                      );
                    },
                    child: const Text('Open Share Sheet'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Share Sheet'));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.copy));
        await tester.pump();

        expect(find.byType(SnackBar), findsNothing);
        final noticeFinder = find.descendant(
          of: find.byType(EventShareSheet),
          matching: find.byKey(const ValueKey('event_share_inline_notice')),
        );
        expect(noticeFinder, findsOneWidget);
        expect(find.text('Share code copied to clipboard!'), findsOneWidget);
        expect(
          tester.getSemantics(find.text('Share code copied to clipboard!')).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        container.dispose();
        await tester.pump(Duration.zero);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('ShareController Expiration & Pre-Disconnect Sync Tests', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-VRC-24-9999',
        'referee_name': 'Test Head Ref',
        'device_id': 'device-test-123',
        'server_url': 'https://test.roboref.app',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());

      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-VRC-24-9999',
          name: '2024 VEX National Championship',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          isShared: const Value(true),
          shareId: const Value('EXP123'),
          shareRole: const Value('admin'),
          adminRefereeName: const Value('Test Head Ref'),
          adminDeviceId: const Value('device-test-123'),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const Value('dirty-note-1'),
          sku: const Value('RE-VRC-24-9999'),
          teamNumber: const Value('1111A'),
          ruleCodesJson: Value(jsonEncode(['G1'])),
          severity: const Value('minor'),
          notes: const Value('Local dirty note'),
          refereeName: const Value('Test Head Ref'),
          deviceId: const Value('device-test-123'),
          createdAt: const Value(1000),
          updatedAt: const Value(1000),
          isDeleted: const Value(false),
          version: const Value(0),
          isSynced: const Value(false),
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('refreshShareStatus clears share state on expired/ended while preserving notes and ignores transient errors', () async {
      var mode = 'offline';
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          switch (mode) {
            case 'offline':
              throw Exception('Offline');
            case 'err500':
              return http.Response(jsonEncode({'error': 'SERVER_ERROR'}), 500);
            case 'empty404':
              return http.Response('{}', 404);
            case 'ended404':
              return http.Response(
                jsonEncode({'error': 'Share session not found or has ended', 'ended': true}),
                404,
              );
            case 'expired410':
              return http.Response(
                jsonEncode({'error': 'Share session has expired', 'expired': true}),
                410,
              );
          }
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);

      for (final transientMode in ['offline', 'err500', 'empty404']) {
        mode = transientMode;
        await container.read(shareControllerProvider.notifier).refreshShareStatus('RE-VRC-24-9999');
        expect(container.read(shareControllerProvider).isShared, isTrue, reason: 'mode=$transientMode');
        expect((await db.getEventBySku('RE-VRC-24-9999'))?.isShared, isTrue, reason: 'mode=$transientMode');
      }

      mode = 'expired410';
      await container.read(shareControllerProvider.notifier).refreshShareStatus('RE-VRC-24-9999');
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);
      expect(container.read(shareControllerProvider).errorMessage, isNull);
      expect((await db.getEventBySku('RE-VRC-24-9999'))?.isShared, isFalse);
      expect((await db.getEventBySku('RE-VRC-24-9999'))?.shareId, isNull);
      expect((await db.select(db.incidentNotes).get()).length, equals(1));

      // Reloading local share state (e.g. opening EventShareSheet) preserves the timeout flag
      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);

      // Dismissing clears the persisted flag
      await container.read(shareControllerProvider.notifier).dismissSessionTimedOutNotice('RE-VRC-24-9999');
      expect(container.read(shareControllerProvider).isSessionTimedOut, isFalse);
      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      expect(container.read(shareControllerProvider).isSessionTimedOut, isFalse);

      // Re-share and verify 404 ended:true also sets isSessionTimedOut
      mode = 'offline';
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'END456',
        shareRole: 'member',
        adminRefereeName: 'Alice',
        adminDeviceId: 'admin-1',
      );
      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);

      mode = 'ended404';
      await container.read(shareControllerProvider.notifier).refreshShareStatus('RE-VRC-24-9999');
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);
      expect(container.read(shareControllerProvider).errorMessage, isNull);
      expect((await db.getEventBySku('RE-VRC-24-9999'))?.isShared, isFalse);
      expect((await db.select(db.incidentNotes).get()).length, equals(1));
    });

    test('leaveShare forces push and pull sync before calling leave', () async {
      final callOrder = <String>[];
      final mockClient = MockClient((request) async {
        callOrder.add('${request.method} ${request.url.path}');
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'EXP123',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-test-123',
                'adminRefereeName': 'Test Head Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': 'Test Head Ref',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/push') {
          return http.Response(
            jsonEncode({'success': true, 'latestVersion': 2, 'appliedCount': 1}),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': 'RE-VRC-24-9999',
              'latestVersion': 3,
              'changes': [
                {
                  'id': 'remote-note-1',
                  'sku': 'RE-VRC-24-9999',
                  'teamNumber': '2222B',
                  'ruleCodes': ['G2'],
                  'severity': 'general',
                  'notes': 'Pulled before disconnect',
                  'refereeName': 'Peer Ref',
                  'deviceId': 'peer-device-1',
                  'createdAt': 2000,
                  'updatedAt': 2000,
                  'isDeleted': false,
                  'version': 3,
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/leave') {
          return http.Response(
            jsonEncode({'success': true, 'deleted': true, 'remainingCount': 0}),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);
      callOrder.clear();

      final result = await container.read(shareControllerProvider.notifier).leaveShare('RE-VRC-24-9999');
      expect(result.success, isTrue);

      final pushIndex = callOrder.indexOf('POST /api/sync/push');
      final pullIndex = callOrder.indexOf('GET /api/sync/pull');
      final leaveIndex = callOrder.indexOf('POST /api/share/leave');
      expect(pushIndex, isNot(-1));
      expect(pullIndex, isNot(-1));
      expect(leaveIndex, isNot(-1));
      expect(pushIndex, lessThan(leaveIndex));
      expect(pullIndex, lessThan(leaveIndex));

      final notes = await db.select(db.incidentNotes).get();
      expect(notes.any((n) => n.id == 'dirty-note-1' && n.isSynced), isTrue);
      expect(notes.any((n) => n.id == 'remote-note-1'), isTrue);
    });

    test('leaveShare still disconnects cleanly if pre-disconnect sync fails', () async {
      var leaveCalled = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'EXP123',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-test-123',
                'adminRefereeName': 'Test Head Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'device-test-123',
                    'refereeName': 'Test Head Ref',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.startsWith('/api/sync/')) {
          throw Exception('Sync unavailable');
        }
        if (request.url.path == '/api/share/leave') {
          leaveCalled = true;
          return http.Response(
            jsonEncode({'success': true, 'deleted': true, 'remainingCount': 0}),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);

      final result = await container.read(shareControllerProvider.notifier).leaveShare('RE-VRC-24-9999');
      expect(result.success, isTrue);
      expect(leaveCalled, isTrue);
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect((await db.select(db.incidentNotes).get()).length, equals(1));
    });
  });

  group('Issue #240: Host shown in connected referees and share badge count', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-VRC-24-9999',
        'referee_name': 'Alice Host',
        'device_id': 'device-host-1',
        'server_url': 'http://localhost:8080',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());

      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-VRC-24-9999',
          name: '2024 VEX National Championship',
          program: 'VRC',
          season: '2024-2025',
          startDate: '2024-11-10',
          endDate: '2024-11-12',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('ShareSessionModel.fromJson inserts host when missing and avoids duplicates', () {
      // 1. Empty participants list -> inserts host
      final emptySession = ShareSessionModel.fromJson({
        'id': 'S1',
        'sku': 'RE-VRC-24-9999',
        'adminDeviceId': 'host-1',
        'adminRefereeName': 'Alice Host',
        'createdAt': 1000,
        'updatedAt': 1000,
        'participants': [],
      });
      expect(emptySession.participants.length, equals(1));
      expect(emptySession.participants.first.deviceId, equals('host-1'));
      expect(emptySession.participants.first.refereeName, equals('Alice Host'));
      expect(emptySession.participants.first.role, equals(ShareRole.admin));
      expect(emptySession.participants.first.joinedAt, equals(1000));

      // 2. Members-only list -> prepends host
      final memberOnlySession = ShareSessionModel.fromJson({
        'id': 'S2',
        'sku': 'RE-VRC-24-9999',
        'adminDeviceId': 'host-1',
        'adminRefereeName': 'Alice Host',
        'createdAt': 1000,
        'updatedAt': 2000,
        'participants': [
          {
            'deviceId': 'member-2',
            'refereeName': 'Bob Member',
            'role': 'member',
            'joinedAt': 2000,
          },
        ],
      });
      expect(memberOnlySession.participants.length, equals(2));
      expect(memberOnlySession.participants[0].deviceId, equals('host-1'));
      expect(memberOnlySession.participants[0].role, equals(ShareRole.admin));
      expect(memberOnlySession.participants[1].deviceId, equals('member-2'));

      // 3. Host already present -> does not duplicate
      final withHostSession = ShareSessionModel.fromJson({
        'id': 'S3',
        'sku': 'RE-VRC-24-9999',
        'adminDeviceId': 'host-1',
        'adminRefereeName': 'Alice Host',
        'createdAt': 1000,
        'updatedAt': 2000,
        'participants': [
          {
            'deviceId': 'host-1',
            'refereeName': 'Alice Host',
            'role': 'admin',
            'joinedAt': 1000,
          },
        ],
      });
      expect(withHostSession.participants.length, equals(1));

      // 4. Blank adminRefereeName falls back to 'Head Referee'
      final blankNameSession = ShareSessionModel.fromJson({
        'id': 'S4',
        'sku': 'RE-VRC-24-9999',
        'adminDeviceId': 'host-1',
        'adminRefereeName': '   ',
        'createdAt': 1000,
        'updatedAt': 1000,
        'participants': [],
      });
      expect(blankNameSession.adminRefereeName, equals('Head Referee'));
      expect(blankNameSession.participants.first.refereeName, equals('Head Referee'));
    });

    test('ActiveShareSummary.fromJson clamps participantCount of 0 to 1', () {
      final zeroCount = ActiveShareSummary.fromJson({
        'id': 'S1',
        'sku': 'RE-VRC-24-9999',
        'adminRefereeName': 'Alice Host',
        'participantCount': 0,
        'createdAt': 1000,
      });
      expect(zeroCount.participantCount, equals(1));

      final negativeCount = ActiveShareSummary.fromJson({
        'id': 'S2',
        'sku': 'RE-VRC-24-9999',
        'adminRefereeName': 'Alice Host',
        'participantCount': -2,
        'createdAt': 1000,
      });
      expect(negativeCount.participantCount, equals(1));

      final multiCount = ActiveShareSummary.fromJson({
        'id': 'S3',
        'sku': 'RE-VRC-24-9999',
        'adminRefereeName': 'Alice Host',
        'participantCount': 3,
        'createdAt': 1000,
      });
      expect(multiCount.participantCount, equals(3));
    });

    test('refreshShareStatus keeps host connected when server returns empty participants, but disconnects kicked member', () async {
      // 1. Host stays connected
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'HOST11',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      final hostClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'HOST11',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final hostContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(hostClient),
        ],
      );
      addTearDown(hostContainer.dispose);

      await hostContainer.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);

      final hostState = hostContainer.read(shareControllerProvider);
      expect(hostState.isShared, isTrue);
      expect(hostState.participants.length, equals(1));
      expect(hostState.participants.first.deviceId, equals('device-host-1'));
      expect(hostState.participants.first.role, equals(ShareRole.admin));

      // 2. Removed non-admin member is disconnected
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'MEMB22',
        shareRole: 'member',
        adminRefereeName: 'Other Host',
        adminDeviceId: 'device-other-admin',
      );

      final memberClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'MEMB22',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-other-admin',
                'adminRefereeName': 'Other Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final memberContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(memberClient),
        ],
      );
      addTearDown(memberContainer.dispose);

      await memberContainer.read(shareControllerProvider.notifier).loadEventShareState('RE-VRC-24-9999');
      await Future<void>.delayed(Duration.zero);

      final memberState = memberContainer.read(shareControllerProvider);
      expect(memberState.isShared, isFalse);
      expect(memberState.errorMessage, isNotNull);
    });

    testWidgets('EventWorkspaceScreen shows badge count 1 when hosting alone (offline or empty server participants) and updates to 2', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'SOLO01',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      var includeSecondRef = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SOLO01',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': includeSecondRef
                    ? [
                        {
                          'deviceId': 'device-member-2',
                          'refereeName': 'Bob Member',
                          'role': 'member',
                          'joinedAt': 2000,
                        },
                      ]
                    : [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareIconBtn = find.ancestor(
        of: find.byIcon(Icons.share),
        matching: find.byType(IconButton),
      );
      expect(shareIconBtn, findsOneWidget);

      final badge1 = tester.widget<Badge>(
        find.descendant(of: shareIconBtn, matching: find.byType(Badge)),
      );
      expect(badge1.label, isA<Text>().having((t) => t.data, 'text', '1'));
      expect(find.byTooltip('Hosting Online (1 connected)'), findsOneWidget);

      // Add a second referee on the server and refresh
      includeSecondRef = true;
      await container.read(shareControllerProvider.notifier).refreshShareStatus('RE-VRC-24-9999');
      await tester.pumpAndSettle();

      final badge2 = tester.widget<Badge>(
        find.descendant(of: shareIconBtn, matching: find.byType(Badge)),
      );
      expect(badge2.label, isA<Text>().having((t) => t.data, 'text', '2'));
      expect(find.byTooltip('Hosting Online (2 connected)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet shows host in Connected Referees (1) when alone and allows closing', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'SOLO01',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SOLO01',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connected Referees (1)'), findsOneWidget);
      expect(find.text('Alice Host'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(
        find.text('Remove or wait for other referees to leave before closing this session.'),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet shows Connected Referees (2) with host and member when server omits host', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'DUO002',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'DUO002',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-member-2',
                    'refereeName': 'Bob Member',
                    'role': 'member',
                    'joinedAt': 2000,
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connected Referees (2)'), findsOneWidget);
      expect(find.text('Alice Host'), findsOneWidget);
      expect(find.text('Bob Member'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet warns about 2 other referees when 3 total participants are connected', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'TRIO03',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      var leaveCalled = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'TRIO03',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-host-1',
                    'refereeName': 'Alice Host',
                    'role': 'admin',
                    'joinedAt': 1000,
                  },
                  {
                    'deviceId': 'device-member-2',
                    'refereeName': 'Bob Member',
                    'role': 'member',
                    'joinedAt': 2000,
                  },
                  {
                    'deviceId': 'device-member-3',
                    'refereeName': 'Carol Member',
                    'role': 'member',
                    'joinedAt': 3000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/leave') {
          leaveCalled = true;
          return http.Response(jsonEncode({'success': false}), 400);
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connected Referees (3)'), findsOneWidget);
      expect(
        find.text('Note: The admin cannot leave until all other referees have left or been removed.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Close Share Session'));
      await tester.pumpAndSettle();

      expect(find.text('Cannot Leave Share'), findsOneWidget);
      expect(
        find.text(
          'You cannot leave or close this session while 2 other referees are connected. Please remove all participants first or wait for them to leave.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('3 other referees'), findsNothing);
      expect(leaveCalled, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    testWidgets('EventShareSheet uses singular wording when 1 other referee is connected', (tester) async {
      await db.updateEventShareState(
        'RE-VRC-24-9999',
        isShared: true,
        shareId: 'DUO002',
        shareRole: 'admin',
        adminRefereeName: 'Alice Host',
        adminDeviceId: 'device-host-1',
      );

      var leaveCalled = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'DUO002',
                'sku': 'RE-VRC-24-9999',
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 1000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-host-1',
                    'refereeName': 'Alice Host',
                    'role': 'admin',
                    'joinedAt': 1000,
                  },
                  {
                    'deviceId': 'device-member-2',
                    'refereeName': 'Bob Member',
                    'role': 'member',
                    'joinedAt': 2000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/leave') {
          leaveCalled = true;
          return http.Response(jsonEncode({'success': false}), 400);
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(sku: 'RE-VRC-24-9999'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connected Referees (2)'), findsOneWidget);

      await tester.tap(find.text('Close Share Session'));
      await tester.pumpAndSettle();

      expect(find.text('Cannot Leave Share'), findsOneWidget);
      expect(
        find.text(
          'You cannot leave or close this session while 1 other referee is connected. Please remove them first or wait for them to leave.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2 other referees'), findsNothing);
      expect(find.textContaining('1 other referees'), findsNothing);
      expect(leaveCalled, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      container.dispose();
      await tester.pump(Duration.zero);
    });

    test('createShare and joinShare reset SKU sync cursor and run full resync on changed shareId', () async {
      const sku = 'RE-VRC-24-9999';
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: sku,
          name: 'Share Reset Event',
          program: 'VRC',
          season: '2026-2027',
          startDate: '2026-12-23',
          endDate: '2026-12-24',
          isShared: const Value(true),
          shareId: const Value('OLD001'),
          shareRole: const Value('admin'),
          updatedAt: 1000,
        ),
      );
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'pre-existing-local',
          sku: sku,
          teamNumber: '1114A',
          ruleCodesJson: jsonEncode(['<G1>']),
          severity: 'minor',
          notes: 'Pre-existing local note from OLD001',
          refereeName: 'Alice Host',
          deviceId: 'device-host-1',
          createdAt: 1000,
          updatedAt: 2000,
          version: const Value(50),
          isSynced: const Value(true),
        ),
      );

      final serverNotes = <String, Map<String, dynamic>>{
        'remote-low-ver': {
          'id': 'remote-low-ver',
          'sku': sku,
          'teamNumber': '2056A',
          'ruleCodes': ['<SG1>'],
          'severity': 'general',
          'notes': 'Remote note in new share with low version',
          'refereeName': 'Bob Member',
          'deviceId': 'device-member-2',
          'createdAt': 1500,
          'updatedAt': 1500,
          'isDeleted': false,
          'version': 2,
        },
      };
      var serverVersion = 2;
      final pullSinceValues = <String?>[];
      final pushedIds = <String>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'NEW001',
                'sku': sku,
                'adminDeviceId': 'device-host-1',
                'adminRefereeName': 'Alice Host',
                'createdAt': 2000,
                'updatedAt': 2000,
                'participants': [
                  {
                    'deviceId': 'device-host-1',
                    'refereeName': 'Alice Host',
                    'role': 'admin',
                    'joinedAt': 2000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/join') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'JOIN02',
                'sku': sku,
                'adminDeviceId': 'device-member-2',
                'adminRefereeName': 'Bob Member',
                'createdAt': 3000,
                'updatedAt': 3000,
                'participants': [
                  {
                    'deviceId': 'device-member-2',
                    'refereeName': 'Bob Member',
                    'role': 'admin',
                    'joinedAt': 3000,
                  },
                  {
                    'deviceId': 'device-host-1',
                    'refereeName': 'Alice Host',
                    'role': 'member',
                    'joinedAt': 3000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          final since = request.url.queryParameters['since'];
          pullSinceValues.add(since);
          final sinceInt = int.tryParse(since ?? '0') ?? 0;
          final matching = serverNotes.values
              .where((n) => (n['version'] as int) > sinceInt)
              .toList();
          return http.Response(
            jsonEncode({
              'sku': sku,
              'latestVersion': serverVersion,
              'changes': matching,
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/push') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final changes = (body['changes'] as List).cast<Map<String, dynamic>>();
          for (final c in changes) {
            serverVersion++;
            final id = c['id'] as String;
            pushedIds.add(id);
            serverNotes[id] = {...c, 'version': serverVersion};
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'latestVersion': serverVersion,
              'appliedCount': changes.length,
              'appliedIds': changes.map((c) => c['id']).toList(),
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      // createShare onto NEW001
      final createRes = await container.read(shareControllerProvider.notifier).createShare(sku);
      expect(createRes.success, isTrue);
      // Wait for triggered background full resync to settle
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (pushedIds.contains('pre-existing-local') &&
            (await db.getNotesByIds(['remote-low-ver'])).isNotEmpty) {
          break;
        }
      }
      expect(pullSinceValues, contains('0'));
      expect(pushedIds, contains('pre-existing-local'));
      expect((await db.getNotesByIds(['remote-low-ver'])).length, 1);

      // joinShare onto JOIN02 where server has a brand-new note at version 1
      serverNotes.clear();
      serverNotes['join-remote-v1'] = {
        'id': 'join-remote-v1',
        'sku': sku,
        'teamNumber': '3333C',
        'ruleCodes': ['<G2>'],
        'severity': 'general',
        'notes': 'Note in JOIN02 at version 1',
        'refereeName': 'Bob Member',
        'deviceId': 'device-member-2',
        'createdAt': 4000,
        'updatedAt': 4000,
        'isDeleted': false,
        'version': 1,
      };
      serverVersion = 1;
      pullSinceValues.clear();
      pushedIds.clear();

      final joined = await container
          .read(shareControllerProvider.notifier)
          .joinShare(shareId: 'JOIN02', sku: sku);
      expect(joined, isTrue);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (pushedIds.contains('pre-existing-local') &&
            (await db.getNotesByIds(['join-remote-v1'])).isNotEmpty) {
          break;
        }
      }
      expect(pullSinceValues, contains('0'));
      expect(pushedIds, contains('pre-existing-local'));
      expect((await db.getNotesByIds(['join-remote-v1'])).length, 1);
    });
  });

  group('Hardened share session auth & kick detection (Issues #294 & #156)', () {
    test('ShareClient.getShareStatusResult detects explicit non-member 403/401/200 responses without treating HTML/CORS 403 as removed', () async {
      final mockClient = MockClient((request) async {
        final shareId = request.url.queryParameters['shareId'];
        switch (shareId) {
          case 'MEMB403':
            return http.Response(
              jsonEncode({'error': 'Device is not a member of this share session'}),
              403,
            );
          case 'FLAG403':
            return http.Response(jsonEncode({'isParticipant': false}), 403);
          case 'FLAG200':
            return http.Response(jsonEncode({'success': true, 'isParticipant': false}), 200);
          case 'FLAG200S':
            return http.Response(
              jsonEncode({
                'success': true,
                'isParticipant': false,
                'session': {
                  'id': 'FLAG200S',
                  'sku': 'SKU1',
                  'adminDeviceId': 'admin-1',
                  'adminRefereeName': 'Admin',
                  'createdAt': 1000,
                  'updatedAt': 1000,
                  'participants': [],
                },
              }),
              200,
            );
          case 'TOK401':
            return http.Response(jsonEncode({'error': 'Invalid session token'}), 401);
          case 'HTML403':
            return http.Response('<html><body>Captive Portal</body></html>', 403);
          case 'EMPTY403':
            return http.Response('{}', 403);
          case 'CORS403':
            return http.Response(jsonEncode({'error': 'Origin not allowed'}), 403);
          default:
            return http.Response('{}', 500);
        }
      });

      final client = ShareClient(baseUrl: 'https://test.roboref.app', httpClient: mockClient);

      for (final id in ['MEMB403', 'FLAG403', 'FLAG200', 'FLAG200S', 'TOK401']) {
        final res = await client.getShareStatusResult(id, deviceId: 'dev-1');
        expect(res.isRemoved, isTrue, reason: 'Expected isRemoved=true for $id');
        expect(res.isActive, isFalse, reason: 'Expected isActive=false for $id');
        expect(res.isEnded, isFalse, reason: 'Expected isEnded=false for $id');
      }

      for (final id in ['HTML403', 'EMPTY403', 'CORS403']) {
        final res = await client.getShareStatusResult(id, deviceId: 'dev-1');
        expect(res.isRemoved, isFalse, reason: 'Expected isRemoved=false for $id');
        expect(res.isActive, isFalse, reason: 'Expected isActive=false for $id');
        expect(res.isEnded, isFalse, reason: 'Expected isEnded=false for $id');
      }
    });

    test('ShareClient parses tokens, attaches Bearer auth headers, stays backward-compatible without tokens, and treats 403 leave as clean disconnect', () async {
      final authHeadersByPath = <String, String?>{};
      final mockClient = MockClient((request) async {
        authHeadersByPath[request.url.path] = request.headers['authorization'];
        final sessionJson = {
          'id': 'TOK123',
          'sku': 'RE-V5RC-26-1000',
          'adminDeviceId': 'admin-1',
          'adminRefereeName': 'Alice',
          'createdAt': 1000,
          'updatedAt': 1000,
          'participants': [
            {
              'deviceId': 'admin-1',
              'refereeName': 'Alice',
              'role': 'admin',
              'joinedAt': 1000,
            }
          ],
        };
        if (request.url.path == '/api/share/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': sessionJson,
              if (body['sku'] == 'WITH-TOKENS') 'sessionToken': 'sess-create',
              if (body['sku'] == 'WITH-TOKENS') 'adminToken': 'admin-create',
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/join') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': sessionJson,
              if (body['sku'] == 'WITH-TOKENS') 'sessionToken': 'sess-join',
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/leave') {
          return http.Response(
            jsonEncode({'error': 'Device is not a member of this share session'}),
            403,
          );
        }
        return http.Response(jsonEncode({'success': true, 'session': sessionJson}), 200);
      });

      final client = ShareClient(baseUrl: 'https://test.roboref.app', httpClient: mockClient);

      final createWithTokens = await client.createShareSession(
        sku: 'WITH-TOKENS',
        adminDeviceId: 'admin-1',
        adminRefereeName: 'Alice',
      );
      expect(createWithTokens.sessionToken, 'sess-create');
      expect(createWithTokens.adminToken, 'admin-create');

      final createLegacy = await client.createShareSession(
        sku: 'LEGACY',
        adminDeviceId: 'admin-1',
        adminRefereeName: 'Alice',
      );
      expect(createLegacy.success, isTrue);
      expect(createLegacy.sessionToken, isNull);
      expect(createLegacy.adminToken, isNull);

      final joinWithToken = await client.joinShareSessionResult(
        shareId: 'TOK123',
        sku: 'WITH-TOKENS',
        deviceId: 'member-1',
        refereeName: 'Bob',
      );
      expect(joinWithToken.success, isTrue);
      expect(joinWithToken.sessionToken, 'sess-join');
      expect(joinWithToken.adminToken, isNull);

      final legacyJoinSession = await client.joinShareSession(
        shareId: 'TOK123',
        sku: 'LEGACY',
        deviceId: 'member-1',
        refereeName: 'Bob',
      );
      expect(legacyJoinSession, isNotNull);

      // Token omitted -> no Authorization header
      await client.getShareStatusResult('TOK123', deviceId: 'member-1');
      expect(authHeadersByPath['/api/share/status'], isNull);

      // Token supplied -> Authorization: Bearer <token>
      await client.getShareStatusResult('TOK123', deviceId: 'member-1', sessionToken: 'tok-status');
      expect(authHeadersByPath['/api/share/status'], 'Bearer tok-status');

      await client.removeParticipant(
        shareId: 'TOK123',
        adminDeviceId: 'admin-1',
        targetDeviceId: 'member-1',
        sessionToken: 'tok-admin',
      );
      expect(authHeadersByPath['/api/share/remove-participant'], 'Bearer tok-admin');

      await client.updateShareSettings(
        shareId: 'TOK123',
        adminDeviceId: 'admin-1',
        escalateToDqThreshold: 4,
        sessionToken: 'tok-settings',
      );
      expect(authHeadersByPath['/api/share/update-settings'], 'Bearer tok-settings');

      await client.updateRefereeName(
        deviceId: 'member-1',
        refereeName: 'Bobby',
        shareId: 'TOK123',
        sessionToken: 'tok-name',
      );
      expect(authHeadersByPath['/api/share/update-name'], 'Bearer tok-name');

      final leaveRes = await client.leaveShareSession(
        shareId: 'TOK123',
        deviceId: 'member-1',
        sessionToken: 'tok-leave',
      );
      expect(authHeadersByPath['/api/share/leave'], 'Bearer tok-leave');
      expect(leaveRes.success, isTrue);
      expect(leaveRes.deleted, isFalse);
    });

    test('ShareController persists tokens across create/join/reload, sends them, and disconnects cleanly on 403/isParticipant:false', () async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-AUTH',
        'referee_name': 'Member Ref',
        'device_id': 'device-member-1',
        'server_url': 'https://test.roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      const sku = 'RE-V5RC-26-AUTH';
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: sku,
          name: 'Auth Test Event',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          updatedAt: 1000,
        ),
      );

      final capturedAuth = <String, String?>{};
      var statusMode = 'active';
      final mockClient = MockClient((request) async {
        capturedAuth[request.url.path] = request.headers['authorization'];
        if (request.url.path == '/api/share/join') {
          return http.Response(
            jsonEncode({
              'success': true,
              'sessionToken': 'member-session-token',
              'session': {
                'id': 'AUTH01',
                'sku': sku,
                'adminDeviceId': 'admin-dev',
                'adminRefereeName': 'Admin Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'admin-dev',
                    'refereeName': 'Admin Ref',
                    'role': 'admin',
                    'joinedAt': 1000,
                  },
                  {
                    'deviceId': 'device-member-1',
                    'refereeName': 'Member Ref',
                    'role': 'member',
                    'joinedAt': 1000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/status') {
          if (statusMode == 'removed403') {
            return http.Response(
              jsonEncode({'error': 'Device is not a member', 'isParticipant': false}),
              403,
            );
          }
          if (statusMode == 'removed200') {
            return http.Response(
              jsonEncode({'success': true, 'isParticipant': false}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'AUTH01',
                'sku': sku,
                'adminDeviceId': 'admin-dev',
                'adminRefereeName': 'Admin Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'device-member-1',
                    'refereeName': 'Member Ref',
                    'role': 'member',
                    'joinedAt': 1000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({'sku': sku, 'latestVersion': 0, 'changes': []}),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      final joined = await container
          .read(shareControllerProvider.notifier)
          .joinShare(shareId: 'AUTH01', sku: sku);
      expect(joined, isTrue);

      var event = await db.getEventBySku(sku);
      expect(event!.shareSessionToken, 'member-session-token');
      expect(container.read(shareControllerProvider).effectiveSessionToken, 'member-session-token');

      await container.read(shareControllerProvider.notifier).loadEventShareState(sku);
      await Future<void>.delayed(Duration.zero);
      expect(capturedAuth['/api/share/status'], 'Bearer member-session-token');

      statusMode = 'removed403';
      await container.read(shareControllerProvider.notifier).refreshShareStatus(sku);
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isFalse);
      expect(
        container.read(shareControllerProvider).errorMessage,
        'You were removed from this shared event session.',
      );
      event = await db.getEventBySku(sku);
      expect(event!.isShared, isFalse);
      expect(event.shareSessionToken, isNull);
      expect(event.shareAdminToken, isNull);

      // Verify 200 { isParticipant: false } without session also disconnects cleanly
      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'AUTH01',
        shareRole: 'member',
        shareSessionToken: const Value('tok-2'),
      );
      statusMode = 'removed200';
      await container.read(shareControllerProvider.notifier).refreshAllSharedEventsStatus();
      event = await db.getEventBySku(sku);
      expect(event!.isShared, isFalse);
      expect(event.shareSessionToken, isNull);
    });

    testWidgets('EventWorkspaceScreen hides Sharing icon and shows offline state after kick (403 without session payload)', (tester) async {
      const sku = 'RE-V5RC-26-KICK';
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Kicked Ref',
        'device_id': 'device-kicked-1',
        'server_url': 'https://test.roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.upsertEvent(
        EventsCompanion.insert(
          sku: sku,
          name: 'Kick Test Event',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          isShared: const Value(true),
          shareId: const Value('KICK01'),
          shareRole: const Value('member'),
          shareSessionToken: const Value('kicked-token'),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      var kicked = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          if (kicked) {
            return http.Response(
              jsonEncode({'isParticipant': false, 'error': 'Removed'}),
              403,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'KICK01',
                'sku': sku,
                'adminDeviceId': 'admin-dev',
                'adminRefereeName': 'Admin Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'admin-dev',
                    'refereeName': 'Admin Ref',
                    'role': 'admin',
                    'joinedAt': 1000,
                  },
                  {
                    'deviceId': 'device-kicked-1',
                    'refereeName': 'Kicked Ref',
                    'role': 'member',
                    'joinedAt': 1000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({'sku': sku, 'latestVersion': 0, 'changes': []}),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially shows active sharing icon + badge
      expect(find.byIcon(Icons.share), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsNothing);

      // Simulate admin kick and next poll
      kicked = true;
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();

      // Active sharing icon disappears; offline Share Event Online icon appears
      expect(find.byIcon(Icons.share), findsNothing);
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);
      expect(find.byTooltip('Share Event Online'), findsOneWidget);
      expect(find.text('You were removed from this shared event session.'), findsOneWidget);

      // Settings tab shows "Sharing Not Enabled" and hides the "Sharing:" badge
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sharing:'), findsNothing);
      final manageList = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.text('Sharing Not Enabled'),
        200,
        scrollable: manageList,
      );
      expect(find.text('Sharing Not Enabled'), findsOneWidget);
      expect(find.textContaining('Sharing:'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('HomeScreen removes Sharing badge from recent event after kick detection', (tester) async {
      HomeScreen.resetDeepLinkCheckForTesting();
      const sku = 'RE-V5RC-26-HOMEK';
      SharedPreferences.setMockInitialValues({
        'current_sku': sku,
        'referee_name': 'Kicked Ref',
        'device_id': 'device-kicked-home',
        'server_url': 'https://test.roboref.app',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.upsertEvent(
        EventsCompanion.insert(
          sku: sku,
          name: 'Home Kick Event',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          isShared: const Value(true),
          shareId: const Value('HMKICK'),
          shareRole: const Value('member'),
          shareSessionToken: const Value('home-kick-tok'),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          expect(request.headers['authorization'], 'Bearer home-kick-tok');
          return http.Response(jsonEncode({'isParticipant': false}), 403);
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home Kick Event'), findsOneWidget);
      expect(find.textContaining('Sharing:'), findsNothing);
      final updatedEvent = await db.getEventBySku(sku);
      expect(updatedEvent!.isShared, isFalse);
      expect(updatedEvent.shareSessionToken, isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  });
}


