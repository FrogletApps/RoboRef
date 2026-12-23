import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/routing/app_router.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'current_sku': 'RE-V5RC-24-9999',
      'referee_name': 'Head Ref Bob',
      'device_id': 'test-device-uuid',
      'server_url': 'http://localhost:8080',
    });
    prefs = await SharedPreferences.getInstance();

    db = AppDatabase.forTesting(
      drift.DatabaseConnection(NativeDatabase.memory()),
    );

    // Insert dummy event
    await db.upsertEvent(
      EventsCompanion(
        sku: const drift.Value('RE-V5RC-24-9999'),
        name: const drift.Value('National Championship'),
        program: const drift.Value('V5RC'),
        season: const drift.Value('2024-2025'),
        startDate: const drift.Value('2025-03-01'),
        endDate: const drift.Value('2025-03-02'),
        updatedAt: drift.Value(DateTime.now().millisecondsSinceEpoch),
        isShared: const drift.Value(true),
        shareId: const drift.Value('SHARE1'),
        shareRole: const drift.Value('admin'),
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('Sync Polling & Delta Version Tests', () {
    test('AppDatabase.getLatestNoteVersion returns 0 when no notes exist', () async {
      final ver = await db.getLatestNoteVersion('RE-V5RC-24-9999');
      expect(ver, 0);
    });

    test('AppDatabase.getLatestNoteVersion returns the highest version for the SKU', () async {
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('note-1'),
          sku: const drift.Value('RE-V5RC-24-9999'),
          teamNumber: const drift.Value('1111A'),
          ruleCodesJson: drift.Value(jsonEncode(['G1'])),
          severity: const drift.Value('minor'),
          notes: const drift.Value('Note 1'),
          refereeName: const drift.Value('Bob'),
          deviceId: const drift.Value('dev-1'),
          createdAt: const drift.Value(1000),
          updatedAt: const drift.Value(1000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(3),
          isSynced: const drift.Value(true),
        ),
      );

      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('note-2'),
          sku: const drift.Value('RE-V5RC-24-9999'),
          teamNumber: const drift.Value('2222B'),
          ruleCodesJson: drift.Value(jsonEncode(['G2'])),
          severity: const drift.Value('general'),
          notes: const drift.Value('Note 2'),
          refereeName: const drift.Value('Bob'),
          deviceId: const drift.Value('dev-1'),
          createdAt: const drift.Value(2000),
          updatedAt: const drift.Value(2000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(7),
          isSynced: const drift.Value(true),
        ),
      );

      // Note for another SKU shouldn't count
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('note-3'),
          sku: const drift.Value('OTHER-SKU'),
          teamNumber: const drift.Value('3333C'),
          ruleCodesJson: drift.Value(jsonEncode(['G3'])),
          severity: const drift.Value('major'),
          notes: const drift.Value('Note 3'),
          refereeName: const drift.Value('Bob'),
          deviceId: const drift.Value('dev-1'),
          createdAt: const drift.Value(3000),
          updatedAt: const drift.Value(3000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(20),
          isSynced: const drift.Value(true),
        ),
      );

      final ver = await db.getLatestNoteVersion('RE-V5RC-24-9999');
      expect(ver, 7);
    });

    testWidgets('EventWorkspaceScreen starts periodic polling and handles tab changes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify initial workspace loaded
      expect(find.byType(EventWorkspaceScreen), findsOneWidget);

      // Verify switching to Teams tab (index 1) triggers quiet sync check without error
      await tester.tap(find.text('Teams'));
      await tester.pumpAndSettle();

      // Verify switching to Notes tab (index 2) triggers quiet sync check without error
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();

      // Fast-forward 60 seconds to simulate a periodic background polling tick
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();

      // Clean up and unmount to trigger dispose()
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'EventWorkspaceScreen pauses polling on hidden/paused and resumes on resumed',
        (WidgetTester tester) async {
      addTearDown(() {
        final current = tester.binding.lifecycleState;
        if (current == AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        } else if (current == AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        } else if (current == AppLifecycleState.inactive) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }
      });

      final requestedPaths = <String>[];
      final mockClient = MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE1',
                'sku': 'RE-V5RC-24-9999',
                'adminDeviceId': 'test-device-uuid',
                'adminRefereeName': 'Head Ref Bob',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'test-device-uuid',
                    'refereeName': 'Head Ref Bob',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': 'RE-V5RC-24-9999',
              'latestVersion': 0,
              'changes': [],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Clear initial load requests and verify active 60s polling fires
      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/share/status'));
      expect(requestedPaths, contains('/api/sync/pull'));

      // Hidden stops polling completely (valid lifecycle transition: resumed -> inactive -> hidden)
      requestedPaths.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 120));
      await tester.pumpAndSettle();
      expect(requestedPaths, isEmpty);

      // Paused keeps polling stopped completely (hidden -> paused)
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 120));
      await tester.pumpAndSettle();
      expect(requestedPaths, isEmpty);

      // Resumed triggers immediate sync + status check and restarts 60s polling
      // (paused -> hidden -> inactive -> resumed)
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/share/status'));
      expect(requestedPaths, contains('/api/sync/pull'));

      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/share/status'));
      expect(requestedPaths, contains('/api/sync/pull'));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'EventWorkspaceScreen disconnects expired session, shows snackbar, keeps local notes, and stops polling',
        (WidgetTester tester) async {
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('local-note-keep'),
          sku: const drift.Value('RE-V5RC-24-9999'),
          teamNumber: const drift.Value('1234A'),
          ruleCodesJson: drift.Value(jsonEncode(['G1'])),
          severity: const drift.Value('minor'),
          notes: const drift.Value('Must remain locally'),
          refereeName: const drift.Value('Head Ref Bob'),
          deviceId: const drift.Value('test-device-uuid'),
          createdAt: const drift.Value(1000),
          updatedAt: const drift.Value(1000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(1),
          isSynced: const drift.Value(true),
        ),
      );

      final requestedPaths = <String>[];
      var sessionExpired = false;
      final mockClient = MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/api/share/status') {
          if (sessionExpired) {
            return http.Response(
              jsonEncode({
                'error': 'Share session has expired',
                'expired': true,
                'ended': true,
              }),
              410,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE1',
                'sku': 'RE-V5RC-24-9999',
                'adminDeviceId': 'test-device-uuid',
                'adminRefereeName': 'Head Ref Bob',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'test-device-uuid',
                    'refereeName': 'Head Ref Bob',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': 'RE-V5RC-24-9999',
              'latestVersion': 1,
              'changes': [],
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Confirm initially shared
      expect(container.read(shareControllerProvider).isShared, isTrue);

      // Next poll tick returns 410 expired
      sessionExpired = true;
      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();

      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);
      final event = await db.getEventBySku('RE-V5RC-24-9999');
      expect(event?.isShared, isFalse);
      expect(event?.shareId, isNull);
      expect(
        find.text(
          'This online sharing session was inactive for over 30 days and has timed out. All data is still safely stored on referees\' devices. You can join or start a new share below.',
        ),
        findsOneWidget,
      );

      // Share icon replaces count badge with red warning badge
      expect(find.byKey(const ValueKey('workspace_share_expired_badge')), findsOneWidget);
      expect(find.byTooltip('Online share session timed out'), findsOneWidget);
      expect(find.text('1'), findsNothing);

      // Tapping share icon opens sheet with timeout warning card and normal local-only join UI
      await tester.tap(find.byTooltip('Online share session timed out'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event_share_session_timed_out_card')), findsOneWidget);
      expect(find.text('Sharing Session Timed Out'), findsOneWidget);
      expect(find.text('Join an existing share'), findsOneWidget);
      expect(find.text('Share Event Online'), findsOneWidget);
      expect(find.text('Connected Referees'), findsNothing);

      // Dismissing the timeout notice clears the card and restores normal share tooltip
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('event_share_session_timed_out_card')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event_share_session_timed_out_card')), findsNothing);
      expect(find.byKey(const ValueKey('workspace_share_expired_badge')), findsNothing);
      expect(find.byTooltip('Share Event Online'), findsOneWidget);

      // Close modal sheet
      Navigator.of(tester.element(find.text('Join an existing share'))).pop();
      await tester.pumpAndSettle();

      // Local note is preserved
      final localNotes = await db.select(db.incidentNotes).get();
      expect(localNotes.length, 1);
      expect(localNotes.first.id, 'local-note-keep');

      // Subsequent polling ticks stop hitting sync/status endpoints
      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 120));
      await tester.pumpAndSettle();
      expect(requestedPaths, isEmpty);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'EventWorkspaceScreen disconnects ended (404 ended:true) session and shows ended snackbar',
        (WidgetTester tester) async {
      var sessionEnded = false;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          if (sessionEnded) {
            return http.Response(
              jsonEncode({
                'error': 'Share session not found or has ended',
                'ended': true,
              }),
              404,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE1',
                'sku': 'RE-V5RC-24-9999',
                'adminDeviceId': 'test-device-uuid',
                'adminRefereeName': 'Head Ref Bob',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'test-device-uuid',
                    'refereeName': 'Head Ref Bob',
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
      expect(container.read(shareControllerProvider).isShared, isTrue);

      sessionEnded = true;
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();

      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);
      final event = await db.getEventBySku('RE-V5RC-24-9999');
      expect(event?.isShared, isFalse);
      expect(find.byKey(const ValueKey('workspace_share_expired_badge')), findsOneWidget);
      expect(find.byTooltip('Online share session timed out'), findsOneWidget);
      expect(
        find.text(
          'This online sharing session was inactive for over 30 days and has timed out. All data is still safely stored on referees\' devices. You can join or start a new share below.',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'switching to Notes tab via AppRouterDelegate triggers only one sync pull',
        (WidgetTester tester) async {
      var pullCount = 0;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE1',
                'sku': 'RE-V5RC-24-9999',
                'adminDeviceId': 'test-device-uuid',
                'adminRefereeName': 'Head Ref Bob',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'test-device-uuid',
                    'refereeName': 'Head Ref Bob',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          pullCount++;
          return http.Response(
            jsonEncode({
              'sku': 'RE-V5RC-24-9999',
              'latestVersion': 0,
              'changes': [],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final delegate = AppRouterDelegate();
      addTearDown(delegate.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          ],
          child: MaterialApp.router(
            routerConfig: AppRouter.createConfig(
              initialPath: '/event/RE-V5RC-24-9999',
              delegate: delegate,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      pullCount = 0;
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();

      expect(pullCount, 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'manual Notes refresh button triggers full resync (since=0) while 60s polling stays incremental',
        (WidgetTester tester) async {
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('ver-note-1'),
          sku: const drift.Value('RE-V5RC-24-9999'),
          teamNumber: const drift.Value('1234A'),
          ruleCodesJson: drift.Value(jsonEncode(['G1'])),
          severity: const drift.Value('minor'),
          notes: const drift.Value('Synced high version note'),
          refereeName: const drift.Value('Head Ref Bob'),
          deviceId: const drift.Value('test-device-uuid'),
          createdAt: const drift.Value(1000),
          updatedAt: const drift.Value(1000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(12),
          isSynced: const drift.Value(true),
        ),
      );

      final pullSinceValues = <String?>[];
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHARE1',
                'sku': 'RE-V5RC-24-9999',
                'adminDeviceId': 'test-device-uuid',
                'adminRefereeName': 'Head Ref Bob',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'test-device-uuid',
                    'refereeName': 'Head Ref Bob',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          final since = request.url.queryParameters['since'];
          pullSinceValues.add(since);
          final changes = since == '0'
              ? [
                  {
                    'id': 'ver-note-1',
                    'sku': 'RE-V5RC-24-9999',
                    'teamNumber': '1234A',
                    'ruleCodes': ['G1'],
                    'severity': 'minor',
                    'notes': 'Synced high version note',
                    'refereeName': 'Head Ref Bob',
                    'deviceId': 'test-device-uuid',
                    'createdAt': 1000,
                    'updatedAt': 1000,
                    'isDeleted': false,
                    'version': 12,
                  }
                ]
              : <Map<String, dynamic>>[];
          return http.Response(
            jsonEncode({
              'sku': 'RE-V5RC-24-9999',
              'latestVersion': 12,
              'changes': changes,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(initialTabIndex: 2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Background 60s polling must stay incremental (since=12)
      pullSinceValues.clear();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(pullSinceValues, ['12']);

      // Manual Notes refresh button must perform a full resync (since=0)
      pullSinceValues.clear();
      await tester.tap(find.byTooltip('Sync Notes'));
      await tester.pumpAndSettle();
      expect(pullSinceValues, contains('0'));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  });
}
