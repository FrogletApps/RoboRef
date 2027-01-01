import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/network/sync_client.dart';
import 'package:roboref/core/routing/app_router.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/models/note_report_entry.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/services/share_client.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';
import 'package:roboref/features/sharing/widgets/user_reports_screen.dart';

class _FakeShareController extends ShareController {
  final EventShareState initialState;
  int createCalls = 0;
  int joinCalls = 0;

  _FakeShareController(this.initialState);

  @override
  EventShareState build() => initialState;

  @override
  Future<void> loadEventShareState(String sku) async {}

  @override
  Future<void> refreshShareStatus(String sku) async {}

  @override
  Future<CreateShareResult> createShare(String sku, {bool force = false}) async {
    createCalls++;
    final session = ShareSessionModel(
      id: 'NEW123',
      sku: sku,
      adminDeviceId: 'dev-local',
      adminRefereeName: 'Local Ref',
      createdAt: 1000,
      updatedAt: 1000,
      participants: [
        ShareParticipantModel(
          deviceId: 'dev-local',
          refereeName: 'Local Ref',
          role: ShareRole.admin,
          joinedAt: 1000,
        ),
      ],
    );
    state = EventShareState(
      sku: sku,
      isShared: true,
      shareId: session.id,
      role: ShareRole.admin,
      adminDeviceId: session.adminDeviceId,
      adminRefereeName: session.adminRefereeName,
      participants: session.participants,
    );
    return CreateShareResult(success: true, session: session);
  }

  @override
  Future<bool> joinShare({required String shareId, required String sku}) async {
    joinCalls++;
    state = EventShareState(
      sku: sku,
      isShared: true,
      shareId: shareId,
      role: ShareRole.member,
      adminDeviceId: 'dev-admin',
      adminRefereeName: 'Admin Ref',
      participants: [
        ShareParticipantModel(
          deviceId: 'dev-admin',
          refereeName: 'Admin Ref',
          role: ShareRole.admin,
          joinedAt: 1000,
        ),
        ShareParticipantModel(
          deviceId: 'dev-local',
          refereeName: 'Local Ref',
          role: ShareRole.member,
          joinedAt: 2000,
        ),
      ],
    );
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late SharedPreferences prefs;
  late MockClient mockHttp;

  const sku = 'RE-V5RC-26-2450';

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'current_sku': sku,
      'referee_name': 'Admin Jane',
      'device_id': 'dev-admin',
      'server_url': 'https://test.roboref.app',
    });
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    mockHttp = MockClient((request) async {
      if (request.url.path.endsWith('/api/health')) {
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }
      if (request.url.path.endsWith('/api/sync/push')) {
        return http.Response(jsonEncode({'latestVersion': 1, 'appliedCount': 1}), 200);
      }
      if (request.url.path.endsWith('/api/sync/pull')) {
        return http.Response(jsonEncode({'changes': []}), 200);
      }
      return http.Response('{}', 200);
    });

    await db.upsertEvent(
      EventsCompanion.insert(
        sku: sku,
        name: 'Issue 245 Test Event',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-10-24T08:00:00Z',
        endDate: '2026-10-24T17:00:00Z',
        isShared: const Value(true),
        shareId: const Value('SHR245'),
        shareRole: const Value('admin'),
        adminDeviceId: const Value('dev-admin'),
        adminRefereeName: const Value('Admin Jane'),
        updatedAt: 1000,
      ),
    );
    await db.into(db.matches).insert(
      MatchesCompanion(
        matchId: const Value('m1'),
        divisionId: const Value(1),
        sku: const Value(sku),
        name: const Value('Qualifier #1'),
        redTeamsJson: Value(jsonEncode(['1114A', '254A'])),
        blueTeamsJson: Value(jsonEncode(['9999X', '100A'])),
      ),
    );
    await db.into(db.teams).insert(
      const TeamsCompanion(
        sku: Value(sku),
        teamNumber: Value('1114A'),
        teamName: Value('Simbotics'),
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('Debug Mode & Emulate iOS', () {
    test('isEffectiveIosPlatform respects emulateIos only in local/test modes', () {
      expect(
        AppRouter.isEffectiveIosPlatform(
          isWeb: true,
          targetPlatform: TargetPlatform.android,
          emulateIos: true,
          environment: AppEnvironment.local,
        ),
        isTrue,
      );
      expect(
        AppRouter.isEffectiveIosPlatform(
          isWeb: true,
          targetPlatform: TargetPlatform.android,
          emulateIos: true,
          environment: AppEnvironment.test,
        ),
        isTrue,
      );
      expect(
        AppRouter.isEffectiveIosPlatform(
          isWeb: true,
          targetPlatform: TargetPlatform.android,
          emulateIos: true,
          environment: AppEnvironment.production,
        ),
        isFalse,
      );
      expect(
        AppRouter.isEffectiveIosPlatform(
          isWeb: false,
          targetPlatform: TargetPlatform.iOS,
          emulateIos: false,
          environment: AppEnvironment.production,
        ),
        isTrue,
      );
      expect(
        AppRouter.isEffectiveIosPlatform(
          isWeb: true,
          targetPlatform: TargetPlatform.iOS,
          emulateIos: false,
          environment: AppEnvironment.production,
        ),
        isFalse,
      );
    });

    testWidgets('SettingsScreen shows Debug Mode with Emulate iOS in local/test and hides it in production',
        (tester) async {
      Future<void> pumpSettings(AppEnvironment env) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseProvider.overrideWithValue(db),
              syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
              syncSettingsEnvironmentProvider.overrideWithValue(env),
            ],
            child: const MaterialApp(
              home: SettingsScreen(showAppBar: true, overrideIsWeb: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      // Production hides Debug Mode
      await pumpSettings(AppEnvironment.production);
      expect(find.text('Debug Mode - Test/Local only'), findsNothing);
      expect(find.byKey(const ValueKey('debug_emulate_ios_checkbox')), findsNothing);
      expect(find.byKey(const ValueKey('debug_emulate_live_checkbox')), findsNothing);

      // Test mode shows Debug Mode with Emulate iOS tickbox
      await pumpSettings(AppEnvironment.test);
      await tester.scrollUntilVisible(
        find.text('Debug Mode - Test/Local only'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Debug Mode - Test/Local only'), findsOneWidget);
      expect(find.text('Emulate iOS'), findsOneWidget);
      expect(find.text('Emulate Live'), findsOneWidget);

      // Initially Change Log is visible on non-iOS and Acceptable Use Agreement is visible;
      // toggling Emulate iOS hides Change Log and View Source while keeping Acceptable Use Agreement visible
      expect(prefs.getBool('debug_emulate_ios') ?? false, isFalse);
      expect(find.byKey(const ValueKey('settings_acceptable_use_tile')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('debug_emulate_ios_checkbox')));
      await tester.pumpAndSettle();
      expect(prefs.getBool('debug_emulate_ios'), isTrue);
      expect(find.text('Change Log'), findsNothing);
      expect(find.text('View Source'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('settings_acceptable_use_tile')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('settings_acceptable_use_tile')), findsOneWidget);
    });
  });

  group('iOS-Only Acceptable Use Agreement', () {
    testWidgets('does NOT prompt on Android/Web when Emulate iOS is off', (tester) async {
      final fakeShare = _FakeShareController(const EventShareState(sku: sku, isShared: false));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            shareControllerProvider.overrideWith(() => fakeShare),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(
                sku: sku,
                overrideIsWeb: false,
                overrideTargetPlatform: TargetPlatform.android,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsNothing);
      expect(fakeShare.createCalls, 1);
    });

    testWidgets('prompts before creating or joining share when Emulate iOS is enabled and persists agreement',
        (tester) async {
      await prefs.setBool('debug_emulate_ios', true);
      final fakeShare = _FakeShareController(const EventShareState(sku: sku, isShared: false));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
            shareControllerProvider.overrideWith(() => fakeShare),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EventShareSheet(
                sku: sku,
                overrideIsWeb: true,
                overrideTargetPlatform: TargetPlatform.android,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Share Event Online -> Acceptable Use dialog appears
      await tester.tap(find.text('Share Event Online'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);
      expect(find.text('Acceptable Use Agreement'), findsOneWidget);
      expect(find.textContaining('reports@roboref.app'), findsOneWidget);

      // Cancel -> share NOT created
      await tester.tap(find.byKey(const ValueKey('acceptable_use_cancel_button')));
      await tester.pumpAndSettle();
      expect(fakeShare.createCalls, 0);
      expect(prefs.getBool('ugc_terms_accepted') ?? false, isFalse);

      // Try joining via code -> dialog appears again
      await tester.enterText(find.byType(TextField).first, 'JOIN99');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);

      // Agree -> proceeds with join and persists acceptance
      await tester.tap(find.byKey(const ValueKey('acceptable_use_agree_button')));
      await tester.pumpAndSettle();
      expect(fakeShare.joinCalls, 1);
      expect(prefs.getBool('ugc_terms_accepted'), isTrue);
    });
  });

  group('Report Content, Admin Warning Icon, and User Reports UI', () {
    test('NoteReportEntry serialization, merging, and SyncClient pushChanges include reports', () async {
      final r1 = const NoteReportEntry(
        reportedBy: 'Ref Bob',
        reportedByDeviceId: 'dev-bob',
        reportedAt: 5000,
      );
      final r2 = const NoteReportEntry(
        reportedBy: 'Ref Carol',
        reportedByDeviceId: 'dev-carol',
        reportedAt: 6000,
      );
      final merged = mergeNoteReports([r1], [r1, r2]);
      expect(merged.length, 2);
      expect(merged.first.reportedByDeviceId, 'dev-bob');
      expect(merged.last.reportedByDeviceId, 'dev-carol');

      // Verify SyncClient pushes reports array
      Map<String, dynamic>? pushedBody;
      final pushClient = MockClient((req) async {
        pushedBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'latestVersion': 2, 'appliedCount': 1}), 200);
      });
      final sync = SyncClient(
        baseUrl: 'https://test.roboref.app',
        deviceId: 'dev-bob',
        httpClient: pushClient,
      );
      final note = IncidentNote(
        id: 'note-1',
        sku: sku,
        teamNumber: '1114A',
        matchId: 'Q 5',
        ruleCodesJson: '["SG1"]',
        severity: 'minor',
        notes: 'Flagged note text',
        refereeName: 'Ref Alice',
        deviceId: 'dev-alice',
        createdAt: 4000,
        updatedAt: 5000,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: encodeNoteReports([r1]),
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: false,
      );

      final result = await sync.pushChanges(sku: sku, localNotes: [note], shareId: 'SHR245');
      expect(result.success, isTrue);
      final changes = pushedBody!['changes'] as List;
      final firstChange = changes.first as Map<String, dynamic>;
      expect(firstChange['reports'], isA<List>());
      expect((firstChange['reports'] as List).length, 1);
      expect(((firstChange['reports'] as List).first as Map)['reportedBy'], 'Ref Bob');
    });

    testWidgets('Notes page has More dropdown with Report Content that flags the note', (tester) async {
      final createdMs = DateTime(2026, 10, 24, 10, 15, 30).millisecondsSinceEpoch;
      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-report-1',
              sku: sku,
              teamNumber: '1114A',
              matchId: const Value('Q 5'),
              ruleCodesJson: '["SG1"]',
              severity: 'minor',
              notes: 'Inappropriate comment here',
              refereeName: 'Ref Alice',
              deviceId: 'dev-alice',
              createdAt: createdMs,
              updatedAt: createdMs,
            ),
          );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncClientHttpClientProvider.overrideWithValue(mockHttp),
          ],
          child: const MaterialApp(
            home: IncidentLoggerScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Third More button exists next to Edit/Delete
      final moreButton = find.byKey(const ValueKey('note_more_menu_note-report-1'));
      expect(moreButton, findsOneWidget);
      await tester.tap(moreButton);
      await tester.pumpAndSettle();

      // Dropdown contains Report Content
      final reportMenuItem = find.text('Report Content');
      expect(reportMenuItem, findsOneWidget);
      await tester.tap(reportMenuItem);
      await tester.pumpAndSettle();

      // Confirm report dialog
      await tester.tap(find.byKey(const ValueKey('report_content_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Content reported to the event admin.'), findsOneWidget);

      final updatedRow = await (db.select(db.incidentNotes)
            ..where((t) => t.id.equals('note-report-1')))
          .getSingle();
      final reports = parseNoteReports(updatedRow.reportsJson);
      expect(reports.length, 1);
      expect(reports.first.reportedBy, 'Admin Jane');
      expect(reports.first.reportedByDeviceId, 'dev-admin');
    });

    testWidgets('Local-only event hides Report Content menu for all notes', (tester) async {
      await db.updateEventShareState(sku, isShared: false);
      final createdMs = DateTime(2026, 10, 24, 10, 15, 30).millisecondsSinceEpoch;

      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-local-own',
              sku: sku,
              teamNumber: '1114A',
              matchId: const Value('Q 1'),
              ruleCodesJson: '["SG1"]',
              severity: 'minor',
              notes: 'My local note',
              refereeName: 'Admin Jane',
              deviceId: 'dev-admin',
              createdAt: createdMs,
              updatedAt: createdMs,
            ),
          );
      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-local-other',
              sku: sku,
              teamNumber: '254A',
              matchId: const Value('Q 2'),
              ruleCodesJson: '["SG2"]',
              severity: 'minor',
              notes: 'Peer note in local event',
              refereeName: 'Ref Alice',
              deviceId: 'dev-alice',
              createdAt: createdMs + 1000,
              updatedAt: createdMs + 1000,
            ),
          );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncClientHttpClientProvider.overrideWithValue(mockHttp),
          ],
          child: const MaterialApp(
            home: IncidentLoggerScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My local note'), findsOneWidget);
      expect(find.text('Peer note in local event'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));

      expect(find.byKey(const ValueKey('note_more_menu_note-local-own')), findsNothing);
      expect(find.byKey(const ValueKey('note_more_menu_note-local-other')), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets(
        'Shared event hides Report Content on own notes, shows it on others, and hides it when sharing ends',
        (tester) async {
      final createdMs = DateTime(2026, 10, 24, 10, 15, 30).millisecondsSinceEpoch;

      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-own',
              sku: sku,
              teamNumber: '1114A',
              matchId: const Value('Q 3'),
              ruleCodesJson: '["SG1"]',
              severity: 'minor',
              notes: 'My own note in shared event',
              refereeName: 'Admin Jane',
              deviceId: 'dev-admin',
              createdAt: createdMs,
              updatedAt: createdMs,
            ),
          );
      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-other',
              sku: sku,
              teamNumber: '254A',
              matchId: const Value('Q 4'),
              ruleCodesJson: '["SG2"]',
              severity: 'minor',
              notes: 'Other referee note in shared event',
              refereeName: 'Ref Alice',
              deviceId: 'dev-alice',
              createdAt: createdMs + 1000,
              updatedAt: createdMs + 1000,
            ),
          );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncClientHttpClientProvider.overrideWithValue(mockHttp),
          ],
          child: const MaterialApp(
            home: IncidentLoggerScreen(showAppBar: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Own note does not show Report Content overflow menu
      expect(find.byKey(const ValueKey('note_more_menu_note-own')), findsNothing);

      // Other participant's note shows Report Content overflow menu
      final otherMoreButton = find.byKey(const ValueKey('note_more_menu_note-other'));
      expect(otherMoreButton, findsOneWidget);
      await tester.tap(otherMoreButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('note_report_content_note-other')), findsOneWidget);
      expect(find.text('Report Content'), findsOneWidget);

      // Dismiss popup menu
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // When sharing ends, Report Content overflow menu hides reactively
      await db.updateEventShareState(sku, isShared: false);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('note_more_menu_note-other')), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets(
        'Admin sees warning icon next to share icon, User Reports button with counter, Created/Reported attribution, and warning clears on tap',
        (tester) async {
      final createdMs = DateTime(2026, 10, 24, 10, 15, 30).millisecondsSinceEpoch;
      final reportedMs = DateTime(2026, 10, 24, 10, 20, 45).millisecondsSinceEpoch;
      final createdStr = DateFormat('HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(createdMs));
      final reportedStr = DateFormat('HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(reportedMs));

      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-flagged-1',
              sku: sku,
              teamNumber: '254A',
              matchId: const Value('Q 8'),
              ruleCodesJson: '["G1"]',
              severity: 'major',
              notes: 'Flagged note body',
              refereeName: 'Ref Alice',
              deviceId: 'dev-alice',
              createdAt: createdMs,
              updatedAt: reportedMs,
              reportsJson: Value(
                encodeNoteReports([
                  NoteReportEntry(
                    reportedBy: 'Ref Bob',
                    reportedByDeviceId: 'dev-bob',
                    reportedAt: reportedMs,
                  ),
                ]),
              ),
            ),
          );

      final adminShareState = EventShareState(
        sku: sku,
        isShared: true,
        shareId: 'SHR245',
        role: ShareRole.admin,
        adminDeviceId: 'dev-admin',
        adminRefereeName: 'Admin Jane',
        participants: [
          ShareParticipantModel(
            deviceId: 'dev-admin',
            refereeName: 'Admin Jane',
            role: ShareRole.admin,
            joinedAt: 1000,
          ),
          ShareParticipantModel(
            deviceId: 'dev-alice',
            refereeName: 'Ref Alice',
            role: ShareRole.member,
            joinedAt: 2000,
          ),
          ShareParticipantModel(
            deviceId: 'dev-bob',
            refereeName: 'Ref Bob',
            role: ShareRole.member,
            joinedAt: 3000,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncClientHttpClientProvider.overrideWithValue(mockHttp),
            shareControllerProvider.overrideWith(() => _FakeShareController(adminShareState)),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(initialTabIndex: 2, initialSku: sku),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Warning icon appears next to share icon for admin
      final warningButton = find.byKey(const ValueKey('workspace_share_reports_warning_button'));
      expect(warningButton, findsOneWidget);

      // Tapping warning icon opens Event Sharing sheet with User Reports button & counter
      await tester.tap(warningButton);
      await tester.pumpAndSettle();

      final userReportsBtn = find.byKey(const ValueKey('event_share_user_reports_button'));
      expect(userReportsBtn, findsOneWidget);
      expect(find.text('User Reports'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('event_share_user_reports_count')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Tapping User Reports opens the User Reports screen with Created by & Reported by lines
      await tester.tap(userReportsBtn);
      await tester.pumpAndSettle();

      expect(find.byType(UserReportsScreen), findsOneWidget);
      expect(find.text('Flagged note body'), findsOneWidget);
      expect(find.text('Created by Ref Alice at $createdStr'), findsOneWidget);
      expect(find.text('Reported by Ref Bob at $reportedStr'), findsOneWidget);

      // Navigate back and close Event Share sheet -> warning icon on share icon is gone
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('workspace_share_reports_warning_button')), findsNothing);
    });
  });

  group('Block / Mute (Hide) Participant for Non-Admin Users', () {
    testWidgets('Non-admin sees Hide button instead of Remove, hides participant notes locally, and can unhide',
        (tester) async {
      await prefs.setString('device_id', 'dev-member');
      await prefs.setString('referee_name', 'Ref Member');
      await db.updateEventShareState(
        sku,
        isShared: true,
        shareId: 'SHR245',
        shareRole: 'member',
        adminDeviceId: 'dev-admin',
        adminRefereeName: 'Admin Jane',
      );

      final now = DateTime(2026, 10, 24, 11, 0, 0).millisecondsSinceEpoch;
      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-bad',
              sku: sku,
              teamNumber: '9999X',
              ruleCodesJson: '[]',
              severity: 'general',
              notes: 'Spammy note from peer',
              refereeName: 'Troublemaker',
              deviceId: 'dev-peer',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'note-good',
              sku: sku,
              teamNumber: '1114A',
              ruleCodesJson: '[]',
              severity: 'general',
              notes: 'Legit note from admin',
              refereeName: 'Admin Jane',
              deviceId: 'dev-admin',
              createdAt: now + 1000,
              updatedAt: now + 1000,
            ),
          );

      final memberShareState = EventShareState(
        sku: sku,
        isShared: true,
        shareId: 'SHR245',
        role: ShareRole.member,
        adminDeviceId: 'dev-admin',
        adminRefereeName: 'Admin Jane',
        participants: [
          ShareParticipantModel(
            deviceId: 'dev-admin',
            refereeName: 'Admin Jane',
            role: ShareRole.admin,
            joinedAt: 1000,
          ),
          ShareParticipantModel(
            deviceId: 'dev-member',
            refereeName: 'Ref Member',
            role: ShareRole.member,
            joinedAt: 2000,
          ),
          ShareParticipantModel(
            deviceId: 'dev-peer',
            refereeName: 'Troublemaker',
            role: ShareRole.member,
            joinedAt: 3000,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockHttp),
            syncClientHttpClientProvider.overrideWithValue(mockHttp),
            shareControllerProvider.overrideWith(() => _FakeShareController(memberShareState)),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(initialTabIndex: 2, initialSku: sku),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both notes are initially visible
      expect(find.text('Spammy note from peer'), findsOneWidget);
      expect(find.text('Legit note from admin'), findsOneWidget);

      // Non-admin does NOT see admin warning icon
      expect(find.byKey(const ValueKey('workspace_share_reports_warning_button')), findsNothing);

      // Open Event Sharing sheet
      await tester.tap(find.byIcon(Icons.share));
      await tester.pumpAndSettle();

      // Non-admin does NOT see Remove participant or User Reports buttons
      expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
      expect(find.byKey(const ValueKey('event_share_user_reports_button')), findsNothing);

      // Non-admin DOES see Hide button for other participants (and NOT for themselves)
      expect(find.byKey(const ValueKey('event_share_hide_participant_dev-member')), findsNothing);
      final sheetScroll = find
          .descendant(
            of: find.byType(EventShareSheet),
            matching: find.byType(ListView),
          )
          .first;
      await tester.drag(sheetScroll, const Offset(0, -450));
      await tester.pumpAndSettle();
      final hidePeerBtn = find.byKey(const ValueKey('event_share_hide_participant_dev-peer'));
      expect(hidePeerBtn, findsOneWidget);

      // Hide the peer participant
      await tester.tap(hidePeerBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('event_share_hide_confirm_button')));
      await tester.pumpAndSettle();

      // Peer's name is masked as Hidden Referee with HIDDEN badge
      expect(find.text('Hidden Referee'), findsOneWidget);
      expect(find.text('HIDDEN'), findsOneWidget);

      // Close sheet -> peer's note is hidden, admin's note remains visible
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Spammy note from peer'), findsNothing);
      expect(find.text('Legit note from admin'), findsOneWidget);

      // Re-open Event Sharing and unhide peer
      await tester.tap(find.byIcon(Icons.share));
      await tester.pumpAndSettle();
      await tester.drag(sheetScroll, const Offset(0, -450));
      await tester.pumpAndSettle();
      final unhidePeerBtn = find.byKey(const ValueKey('event_share_hide_participant_dev-peer'));
      await tester.tap(unhidePeerBtn);
      await tester.pumpAndSettle();
      expect(find.text('Troublemaker'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Spammy note from peer'), findsOneWidget);

      // Flush any inline notice timer from EventShareSheet
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
