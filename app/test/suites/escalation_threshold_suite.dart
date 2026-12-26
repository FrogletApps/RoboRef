import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/utils/escalation_utils.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/matches/widgets/match_details_sheet.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/services/share_client.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/features/teams/widgets/team_details_sheet.dart';

IncidentNote _note({
  required String id,
  required String teamNumber,
  required String severity,
  List<String> ruleCodes = const ['<SG10>'],
  String sku = 'RE-V5RC-26-4487',
  bool isDeleted = false,
  String? matchId,
}) {
  return IncidentNote(
    id: id,
    sku: sku,
    teamNumber: teamNumber,
    matchId: matchId,
    ruleCodesJson: jsonEncode(ruleCodes),
    severity: severity,
    notes: 'Note $id',
    refereeName: 'Ref A',
    deviceId: 'dev-a',
    createdAt: 1000,
    updatedAt: 1000,
    editHistoryJson: '[]',
    photoIdsJson: '[]',
    reportsJson: '[]',
    forJudges: false,
    isDeleted: isDeleted,
    version: 0,
    isSynced: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('escalation_utils unit tests', () {
    test('normalizeEscalateToDqThreshold handles null, Off, and clamping', () {
      expect(normalizeEscalateToDqThreshold(null), kDefaultEscalateToDqThreshold);
      expect(normalizeEscalateToDqThreshold(null, fallback: 5), 5);
      expect(normalizeEscalateToDqThreshold(null, fallback: 0), 0);
      expect(normalizeEscalateToDqThreshold(0), kEscalateToDqOff);
      expect(normalizeEscalateToDqThreshold(-3), kEscalateToDqOff);
      expect(normalizeEscalateToDqThreshold(1), kMinEscalateToDqThreshold);
      expect(normalizeEscalateToDqThreshold(2), 2);
      expect(normalizeEscalateToDqThreshold(3), 3);
      expect(normalizeEscalateToDqThreshold(10), 10);
      expect(normalizeEscalateToDqThreshold(99), kMaxEscalateToDqThreshold);
    });

    test('parseNullableEscalateToDqThreshold parses ints, nums, strings, and nulls', () {
      expect(parseNullableEscalateToDqThreshold(null), isNull);
      expect(parseNullableEscalateToDqThreshold('abc'), isNull);
      expect(parseNullableEscalateToDqThreshold(4), 4);
      expect(parseNullableEscalateToDqThreshold(5.0), 5);
      expect(parseNullableEscalateToDqThreshold(' 0 '), 0);
      expect(parseNullableEscalateToDqThreshold('15'), kMaxEscalateToDqThreshold);
      expect(parseNullableEscalateToDqThreshold('1'), kMinEscalateToDqThreshold);
    });

    test('normalizeEscalationRuleCode and extractNormalizedRuleCodes normalize and deduplicate', () {
      expect(normalizeEscalationRuleCode('<sg10>'), 'SG10');
      expect(normalizeEscalationRuleCode('  SG8  '), 'SG8');
      expect(normalizeEscalationRuleCode(''), '');

      expect(
        extractNormalizedRuleCodes(jsonEncode(['<sg8>', 'SG8', '<SG10>', '', '  '])),
        {'SG8', 'SG10'},
      );
      expect(extractNormalizedRuleCodes('[]'), isEmpty);
      expect(extractNormalizedRuleCodes('not valid json'), isEmpty);
    });

    test('countTeamMinorViolationsByRule counts per rule, ignores mixed/empty/deleted/other notes, and deduplicates per note', () {
      final notes = [
        _note(id: '1', teamNumber: '1114a', severity: 'minor', ruleCodes: ['<SG8>', 'sg8']),
        _note(id: '2', teamNumber: '1114A', severity: 'MINOR', ruleCodes: ['SG8']),
        _note(id: '3', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG10>']),
        _note(id: '4', teamNumber: '1114A', severity: 'minor', ruleCodes: const []),
        _note(id: '5', teamNumber: '1114A', severity: 'major', ruleCodes: ['<SG8>']),
        _note(id: '6', teamNumber: '1114A', severity: 'general', ruleCodes: ['<SG8>']),
        _note(id: '7', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>'], isDeleted: true),
        _note(id: '8', teamNumber: '2056A', severity: 'minor', ruleCodes: ['<SG8>']),
      ];

      expect(
        countTeamMinorViolationsByRule(notes, teamNumber: '1114A'),
        {'SG8': 2, 'SG10': 1},
      );
      expect(
        countTeamMinorViolationsByRule(notes, teamNumber: '1114A', excludeNoteId: '1'),
        {'SG8': 1, 'SG10': 1},
      );
      expect(countTeamMinorViolationsByRule(notes, teamNumber: '   '), isEmpty);
    });

    test('evaluateTeamEscalationByRule and evaluatePendingNoteEscalationByRule require repeated violations of the same rule', () {
      // 1x SG8 + 1x SG10 + 1x GG12 (3 total minors across different rules) -> none
      expect(
        evaluateTeamEscalationByRule(
          minorCountsByRule: const {'SG8': 1, 'SG10': 1, 'GG12': 1},
          threshold: 3,
        ).level,
        EscalationLevel.none,
      );

      // 2x SG8 + 1x SG10 (3 total minors, max 2 per rule) -> approaching SG8, NOT recommended
      expect(
        evaluateTeamEscalationByRule(
          minorCountsByRule: const {'SG8': 2, 'SG10': 1},
          threshold: 3,
        ),
        const TeamEscalationStatus(
          minorCount: 2,
          threshold: 3,
          level: EscalationLevel.approaching,
          triggeringRules: [
            RuleEscalationEntry(
              ruleCode: 'SG8',
              minorCount: 2,
              level: EscalationLevel.approaching,
            ),
          ],
        ),
      );

      // 3x SG10 -> recommended for SG10
      expect(
        evaluateTeamEscalationByRule(
          minorCountsByRule: const {'SG10': 3, 'SG8': 2},
          threshold: 3,
        ),
        const TeamEscalationStatus(
          minorCount: 3,
          threshold: 3,
          level: EscalationLevel.recommended,
          triggeringRules: [
            RuleEscalationEntry(
              ruleCode: 'SG10',
              minorCount: 3,
              level: EscalationLevel.recommended,
            ),
          ],
        ),
      );

      // Multiple triggered rules sorted by count descending, then rule code ascending
      final multiStatus = evaluateTeamEscalationByRule(
        minorCountsByRule: const {'SG10': 3, 'GG12': 3, 'SG8': 4},
        threshold: 3,
      );
      expect(multiStatus.level, EscalationLevel.recommended);
      expect(multiStatus.minorCount, 4);
      expect(multiStatus.formattedRuleCodes, 'SG8, GG12, SG10');

      // Threshold Off (0) -> none
      expect(
        evaluateTeamEscalationByRule(
          minorCountsByRule: const {'SG10': 5},
          threshold: 0,
        ).level,
        EscalationLevel.none,
      );

      // Pending note: prior 2x SG8 + pending Minor SG10 -> none (must NOT trigger)
      expect(
        evaluatePendingNoteEscalationByRule(
          priorMinorCountsByRule: const {'SG8': 2},
          selectedRuleCodes: const ['<SG10>'],
          selectedSeverity: 'minor',
          threshold: 3,
        ).level,
        EscalationLevel.none,
      );

      // Pending note: prior 2x SG8 + pending Minor SG8 -> recommended for SG8 (3/3)
      expect(
        evaluatePendingNoteEscalationByRule(
          priorMinorCountsByRule: const {'SG8': 2},
          selectedRuleCodes: const ['<SG8>', '<SG10>'],
          selectedSeverity: 'minor',
          threshold: 3,
        ),
        const TeamEscalationStatus(
          minorCount: 3,
          threshold: 3,
          level: EscalationLevel.recommended,
          triggeringRules: [
            RuleEscalationEntry(
              ruleCode: 'SG8',
              minorCount: 3,
              level: EscalationLevel.recommended,
            ),
          ],
        ),
      );

      // Pending note: prior 2x SG8 + pending Minor with no rules -> none
      expect(
        evaluatePendingNoteEscalationByRule(
          priorMinorCountsByRule: const {'SG8': 2},
          selectedRuleCodes: const [],
          selectedSeverity: 'minor',
          threshold: 3,
        ).level,
        EscalationLevel.none,
      );

      // Pending note: prior 2x SG8 + pending Major SG8 -> none
      expect(
        evaluatePendingNoteEscalationByRule(
          priorMinorCountsByRule: const {'SG8': 2},
          selectedRuleCodes: const ['<SG8>'],
          selectedSeverity: 'major',
          threshold: 3,
        ).level,
        EscalationLevel.none,
      );

      // Pending note with threshold Off (0) -> none
      expect(
        evaluatePendingNoteEscalationByRule(
          priorMinorCountsByRule: const {'SG8': 5},
          selectedRuleCodes: const ['<SG8>'],
          selectedSeverity: 'minor',
          threshold: 0,
        ).level,
        EscalationLevel.none,
      );
    });
  });

  group('SyncSettingsNotifier default escalation threshold', () {
    test('defaults to 3 and persists updates including Off (0)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(syncSettingsProvider).defaultEscalateToDqThreshold, 3);

      container.read(syncSettingsProvider.notifier).setDefaultEscalateToDqThreshold(5);
      expect(container.read(syncSettingsProvider).defaultEscalateToDqThreshold, 5);
      expect(prefs.getInt(SyncSettingsNotifier.defaultEscalateToDqPrefKey), 5);

      container.read(syncSettingsProvider.notifier).setDefaultEscalateToDqThreshold(0);
      expect(container.read(syncSettingsProvider).defaultEscalateToDqThreshold, 0);
      expect(prefs.getInt(SyncSettingsNotifier.defaultEscalateToDqPrefKey), 0);
    });
  });

  group('ShareClient and ShareController escalation threshold sync & authorization', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
        'referee_name': 'Ref Alice',
        'device_id': 'dev-alice',
        'server_url': 'https://test.roboref.app',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-4487',
          name: 'Test Regional',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          updatedAt: 1000,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('createShareSession sends escalateToDqThreshold and ShareSessionModel parses it', () async {
      Map<String, dynamic>? capturedBody;
      final mockClient = MockClient((request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'success': true,
            'session': {
              'id': 'SHR999',
              'sku': 'RE-V5RC-26-4487',
              'adminDeviceId': 'dev-alice',
              'adminRefereeName': 'Ref Alice',
              'createdAt': 2000,
              'updatedAt': 2000,
              'escalateToDqThreshold': 4,
              'participants': [
                {
                  'deviceId': 'dev-alice',
                  'refereeName': 'Ref Alice',
                  'role': 'admin',
                  'joinedAt': 2000,
                }
              ],
            },
          }),
          200,
        );
      });

      final client = ShareClient(baseUrl: 'https://test.roboref.app', httpClient: mockClient);
      final result = await client.createShareSession(
        sku: 'RE-V5RC-26-4487',
        adminDeviceId: 'dev-alice',
        adminRefereeName: 'Ref Alice',
        escalateToDqThreshold: 4,
      );

      expect(capturedBody?['escalateToDqThreshold'], 4);
      expect(result.success, isTrue);
      expect(result.session?.escalateToDqThreshold, 4);
    });

    test('ShareController admin updates sync to server and retry when offline; member update is rejected', () async {
      final updateBodies = <Map<String, dynamic>>[];
      var failUpdateSettings = false;
      var serverThreshold = 4;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          serverThreshold = (body['escalateToDqThreshold'] as int?) ?? 3;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHR100',
                'sku': 'RE-V5RC-26-4487',
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Ref Alice',
                'createdAt': 2000,
                'updatedAt': 2000,
                'escalateToDqThreshold': serverThreshold,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
                    'role': 'admin',
                    'joinedAt': 2000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/update-settings') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          updateBodies.add(body);
          if (failUpdateSettings) {
            return http.Response('{"error":"offline"}', 503);
          }
          serverThreshold = body['escalateToDqThreshold'] as int;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHR100',
                'sku': 'RE-V5RC-26-4487',
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Ref Alice',
                'createdAt': 2000,
                'updatedAt': 3000,
                'escalateToDqThreshold': serverThreshold,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
                    'role': 'admin',
                    'joinedAt': 2000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'session': {
                'id': 'SHR100',
                'sku': 'RE-V5RC-26-4487',
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Ref Alice',
                'createdAt': 2000,
                'updatedAt': 3000,
                'escalateToDqThreshold': serverThreshold,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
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
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncClientHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(syncSettingsProvider.notifier).setDefaultEscalateToDqThreshold(4);
      final shareNotifier = container.read(shareControllerProvider.notifier);
      final createRes = await shareNotifier.createShare('RE-V5RC-26-4487');
      expect(createRes.success, isTrue);
      expect(container.read(shareControllerProvider).escalateToDqThreshold, 4);
      expect(container.read(activeEventEscalateToDqThresholdProvider), 4);

      // Admin online update succeeds immediately
      expect(await shareNotifier.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 6), isTrue);
      expect(updateBodies.last['escalateToDqThreshold'], 6);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 6);

      // Admin offline update persists locally and retries on refreshShareStatus
      failUpdateSettings = true;
      expect(await shareNotifier.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 2), isTrue);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 2);
      expect(container.read(shareControllerProvider).escalateToDqThreshold, 2);

      failUpdateSettings = false;
      await shareNotifier.refreshShareStatus('RE-V5RC-26-4487');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(serverThreshold, 2);

      // Member role: update is rejected and neither DB nor network is touched
      final callsBeforeMember = updateBodies.length;
      await db.updateEventShareState(
        'RE-V5RC-26-4487',
        isShared: true,
        shareId: 'SHR100',
        shareRole: 'member',
        adminDeviceId: 'dev-host',
        adminRefereeName: 'Host Ref',
        escalateToDqThreshold: const Value(5),
      );
      await shareNotifier.loadEventShareState('RE-V5RC-26-4487');
      expect(
        await shareNotifier.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 9),
        isFalse,
      );
      expect(updateBodies.length, callsBeforeMember);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 5);
    });

    test('joinShare and refreshShareStatus adopt threshold from remote host session', () async {
      var remoteThreshold = 5;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/join' || request.url.path == '/api/share/status') {
          return http.Response(
            jsonEncode({
              'session': {
                'id': 'SHR200',
                'sku': 'RE-V5RC-26-4487',
                'adminDeviceId': 'dev-host',
                'adminRefereeName': 'Host Ref',
                'createdAt': 2000,
                'updatedAt': 2000,
                'escalateToDqThreshold': remoteThreshold,
                'participants': [
                  {
                    'deviceId': 'dev-host',
                    'refereeName': 'Host Ref',
                    'role': 'admin',
                    'joinedAt': 2000,
                  },
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
                    'role': 'member',
                    'joinedAt': 2100,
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
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncClientHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      final shareNotifier = container.read(shareControllerProvider.notifier);
      final joined = await shareNotifier.joinShare(shareId: 'SHR200', sku: 'RE-V5RC-26-4487');
      expect(joined, isTrue);
      expect(container.read(shareControllerProvider).escalateToDqThreshold, 5);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 5);

      remoteThreshold = 0; // Host turns Escalate to DQ off
      await shareNotifier.refreshShareStatus('RE-V5RC-26-4487');
      expect(container.read(shareControllerProvider).escalateToDqThreshold, 0);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 0);
    });
  });

  group('SettingsScreen Escalate to DQ UI tests', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
        'referee_name': 'Ref Alice',
        'device_id': 'dev-alice',
        'server_url': 'https://test.roboref.app',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-4487',
          name: 'Test Regional',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          updatedAt: 1000,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('App Settings edits default threshold and Manage Events inherits it then overrides per-event', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
        ],
      );
      addTearDown(container.dispose);

      // 1. App Settings shows default (3 minor violations)
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen(showAppBar: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('default_escalate_to_dq_dropdown_3')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('default_escalate_to_dq_dropdown_3')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5 minor violations').last);
      await tester.pumpAndSettle();

      expect(container.read(syncSettingsProvider).defaultEscalateToDqThreshold, 5);
      expect(find.byKey(const ValueKey('default_escalate_to_dq_dropdown_5')), findsOneWidget);

      // 2. Manage Events (local, unconfigured) inherits 5, then overrides to 2 without altering global default
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen(isEventManagePage: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_5')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_5')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 minor violations').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_2')), findsOneWidget);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 2);
      expect(container.read(syncSettingsProvider).defaultEscalateToDqThreshold, 5);
    });

    testWidgets('Shared event member sees read-only Escalate to DQ card with host lock notice and no dropdown', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await db.updateEventShareState(
        'RE-V5RC-26-4487',
        isShared: true,
        shareId: 'SHR555',
        shareRole: 'member',
        adminDeviceId: 'dev-host',
        adminRefereeName: 'Head Ref Bob',
        escalateToDqThreshold: const Value(4),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen(isEventManagePage: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('event_escalate_to_dq_member_lock_notice')), findsOneWidget);
      expect(
        find.text('Only the event host (Head Ref Bob) can change the Escalate to DQ setting for a shared event.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('event_escalate_to_dq_readonly_card')), findsOneWidget);
      expect(find.text('4 minor violations'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    });

    testWidgets('Shared event admin can edit Escalate to DQ dropdown and posts update-settings', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      int? postedThreshold;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/update-settings') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          postedThreshold = body['escalateToDqThreshold'] as int?;
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'SHR777',
                'sku': 'RE-V5RC-26-4487',
                'adminDeviceId': 'dev-alice',
                'adminRefereeName': 'Ref Alice',
                'createdAt': 1000,
                'updatedAt': 2000,
                'escalateToDqThreshold': postedThreshold,
                'participants': [
                  {
                    'deviceId': 'dev-alice',
                    'refereeName': 'Ref Alice',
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

      await db.updateEventShareState(
        'RE-V5RC-26-4487',
        isShared: true,
        shareId: 'SHR777',
        shareRole: 'admin',
        adminDeviceId: 'dev-alice',
        adminRefereeName: 'Ref Alice',
        escalateToDqThreshold: const Value(3),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen(isEventManagePage: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_3')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_3')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off').last);
      await tester.pumpAndSettle();

      expect(postedThreshold, 0);
      expect(find.byKey(const ValueKey('event_escalate_to_dq_dropdown_0')), findsOneWidget);
      expect((await db.getEventBySku('RE-V5RC-26-4487'))!.escalateToDqThreshold, 0);
    });
  });

  group('Escalation recommendations in Notes, Match Details, Team List, and Team Details', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-4487',
        'referee_name': 'Ref Alice',
        'device_id': 'dev-alice',
        'server_url': 'https://test.roboref.app',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
      await db.upsertEvent(
        EventsCompanion.insert(
          sku: 'RE-V5RC-26-4487',
          name: 'Test Regional',
          program: 'V5RC',
          season: '2026-2027',
          startDate: '2026-12-01',
          endDate: '2026-12-02',
          updatedAt: 1000,
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('AddIncidentSheet triggers banner only for repeated same-rule minors, supports Switch to Major, and allows saving as Minor', (tester) async {
      await db.into(db.incidentNotes).insert(_note(id: 'm1', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false));
      await db.into(db.incidentNotes).insert(_note(id: 'm2', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false));
      // Seed one SG10 note so both <SG8> and <SG10> appear in the common rule chips
      await db.into(db.incidentNotes).insert(_note(id: 'm-other', teamNumber: '9999Z', severity: 'minor', ruleCodes: ['<SG10>']).toCompanion(false));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AddIncidentSheet(initialTeam: '1114A')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default severity is general -> no banner
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);

      // Select Minor with no rule selected -> no banner
      await tester.tap(find.text('Minor'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);

      // Select a different rule (<SG10>): 2x SG8 + 1x SG10 must NOT trigger
      await tester.tap(find.textContaining('<SG10>').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);

      // Now select <SG8>: 3x SG8 reaches threshold -> banner appears naming SG8
      await tester.tap(find.textContaining('<SG8>').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsOneWidget);
      expect(find.text('Consider escalating to Major (DQ)'), findsOneWidget);
      expect(find.textContaining('minor violations for SG8'), findsOneWidget);
      expect(find.textContaining('You must DQ'), findsNothing);

      // Tapping Switch to Major switches severity and hides banner
      await tester.tap(find.byKey(const ValueKey('escalate_to_major_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);

      // Switching back to Minor shows banner again, and user can still save as Minor
      await tester.tap(find.text('Minor'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsOneWidget);

      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      final notes = (await db.getAllNotesForSku('RE-V5RC-26-4487'))
          .where((n) => !n.isDeleted && n.teamNumber == '1114A')
          .toList();
      expect(notes.length, 3);
      expect(notes.every((n) => n.severity == 'minor'), isTrue);
    });

    testWidgets('AddIncidentSheet excludes the edited note from prior minor count and respects Off (0)', (tester) async {
      final note1 = _note(id: 'edit-1', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>']);
      final note2 = _note(id: 'edit-2', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>']);
      await db.into(db.incidentNotes).insert(note1.toCompanion(false));
      await db.into(db.incidentNotes).insert(note2.toCompanion(false));

      // Editing note1 with only 2 total SG8 minors -> prior=1, projected=2 (< 3) -> no banner
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Scaffold(body: AddIncidentSheet(existingNote: note1)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);

      // With threshold Off (0), even 3 SG8 minors shows no banner
      await db.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 0);
      await db.into(db.incidentNotes).insert(_note(id: 'edit-3', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false));

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AddIncidentSheet(initialTeam: '1114A')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Minor'));
      await tester.tap(find.textContaining('<SG8>').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add_incident_escalation_banner')), findsNothing);
    });

    testWidgets('MatchDetailsSheet, TeamListScreen, and TeamDetailsSheet display per-rule approaching and recommended badges/banners', (tester) async {
      await db.into(db.teams).insert(
        const TeamsCompanion(
          sku: Value('RE-V5RC-26-4487'),
          teamNumber: Value('1114A'),
          teamName: Value('Simbotics'),
        ),
      );
      await db.into(db.teams).insert(
        const TeamsCompanion(
          sku: Value('RE-V5RC-26-4487'),
          teamNumber: Value('2056A'),
          teamName: Value('OP Robotics'),
        ),
      );
      await db.into(db.teams).insert(
        const TeamsCompanion(
          sku: Value('RE-V5RC-26-4487'),
          teamNumber: Value('148A'),
          teamName: Value('Robowranglers'),
        ),
      );

      // 1114A: 3x Minor SG10 (recommended)
      for (var i = 0; i < 3; i++) {
        await db.into(db.incidentNotes).insert(
          _note(id: 'r-$i', teamNumber: '1114A', severity: 'minor', ruleCodes: ['<SG10>']).toCompanion(false),
        );
      }
      // 2056A: 2x Minor SG8 + 1x Minor SG10 (approaching SG8, NOT recommended!)
      await db.into(db.incidentNotes).insert(
        _note(id: 'a-0', teamNumber: '2056A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false),
      );
      await db.into(db.incidentNotes).insert(
        _note(id: 'a-1', teamNumber: '2056A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false),
      );
      await db.into(db.incidentNotes).insert(
        _note(id: 'a-2', teamNumber: '2056A', severity: 'minor', ruleCodes: ['<SG10>']).toCompanion(false),
      );
      // 148A: 1x Minor SG8 + 1x Minor SG10 + 1x Minor GG12 (3 total across different rules -> NO badge!)
      await db.into(db.incidentNotes).insert(
        _note(id: 'n-0', teamNumber: '148A', severity: 'minor', ruleCodes: ['<SG8>']).toCompanion(false),
      );
      await db.into(db.incidentNotes).insert(
        _note(id: 'n-1', teamNumber: '148A', severity: 'minor', ruleCodes: ['<SG10>']).toCompanion(false),
      );
      await db.into(db.incidentNotes).insert(
        _note(id: 'n-2', teamNumber: '148A', severity: 'minor', ruleCodes: ['<GG12>']).toCompanion(false),
      );

      // 1. TeamListScreen does NOT show escalation badges directly on the main list
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(home: TeamListScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('team_list_escalation_1114A')), findsNothing);
      expect(find.byKey(const ValueKey('team_list_escalation_2056A')), findsNothing);
      expect(find.byKey(const ValueKey('team_list_escalation_148A')), findsNothing);
      expect(find.text('Consider DQ: SG10 (3/3 minor)'), findsNothing);
      expect(find.text('1 more SG8 minor reaches DQ recommendation (2/3)'), findsNothing);

      // 2. TeamDetailsSheet banner for recommended team
      await tester.tap(find.text('1114A'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_details_escalation_banner')), findsOneWidget);
      expect(find.text('Consider escalating to Major (DQ)'), findsOneWidget);
      expect(find.textContaining('minor violations for SG10'), findsOneWidget);

      // 3. MatchDetailsSheet badges
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showMatchDetailsSheet(
                    context,
                    matchName: 'Qualification 1',
                    redTeams: const ['1114A', '2056A'],
                    blueTeams: const ['148A'],
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('match_team_escalation_1114A')), findsOneWidget);
      expect(find.byKey(const ValueKey('match_team_escalation_2056A')), findsOneWidget);
      expect(find.byKey(const ValueKey('match_team_escalation_148A')), findsNothing);

      // Notes are not attached to Qualification 1, so match-specific pills are absent
      final matchTeam1114 = find.byKey(const ValueKey('match_team_1114A'));
      final matchTeam2056 = find.byKey(const ValueKey('match_team_2056A'));
      expect(find.descendant(of: matchTeam1114, matching: find.text('No notes for this match')), findsOneWidget);
      expect(find.descendant(of: matchTeam1114, matching: find.text('Minor <SG10> ×3')), findsNothing);
      expect(find.descendant(of: matchTeam2056, matching: find.text('No notes for this match')), findsOneWidget);
      expect(find.descendant(of: matchTeam2056, matching: find.text('Minor <SG8> ×2')), findsNothing);

      // Turning threshold Off hides badges across MatchDetailsSheet
      await db.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 0);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('match_team_escalation_1114A')), findsNothing);
      expect(find.byKey(const ValueKey('match_team_escalation_2056A')), findsNothing);

      // Verify TeamDetailsSheet approaching state directly (2x SG8 + 1x SG10)
      await db.updateEventEscalateToDqThreshold('RE-V5RC-26-4487', 3);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TeamDetailsSheet(teamNumber: '2056A')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_details_escalation_banner')), findsOneWidget);
      expect(find.text('Approaching DQ recommendation'), findsOneWidget);
      expect(find.textContaining('minor violations for SG8'), findsOneWidget);
    });
  });
}
