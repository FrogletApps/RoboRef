import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/utils/event_regions.dart';
import 'package:roboref/core/utils/server_info_sanitizer.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/screens/event_import_sheet.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_selection/widgets/event_filters_bar.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/home/screens/share_screen.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/widgets/note_edit_history_sheet.dart';
import 'package:roboref/features/incidents/widgets/rule_selection_sheet.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/rules/data/default_rules.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/settings/screens/privacy_policy_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/l10n/app_localizations.dart';

void configureContrastViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> expectMeetsTextContrastGuideline(WidgetTester tester) async {
  final SemanticsHandle handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  } finally {
    handle.dispose();
  }
}

class _FakeShareController extends ShareController {
  final EventShareState initialState;
  _FakeShareController(this.initialState);

  @override
  EventShareState build() => initialState;

  @override
  Future<void> loadEventShareState(String sku) async {}

  @override
  Future<void> refreshShareStatus(String sku) async {}
}

class _FakeSyncSettingsNotifier extends SyncSettingsNotifier {
  final SyncSettingsState initialState;
  _FakeSyncSettingsNotifier(this.initialState);

  @override
  SyncSettingsState build() => initialState;

  @override
  Future<ServerInfo?> fetchServerInfo([String? targetUrlOverride]) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase testDb;
  late SharedPreferences prefs;
  late MockClient mockHttpClient;

  final int nowMs = DateTime(2026, 10, 24, 10, 30).millisecondsSinceEpoch;

  setUp(() async {
    HomeScreen.resetDeepLinkCheckForTesting();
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

    // Seed events covering V5RC, VIQRC, VEX AI, and default SKU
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
        isShared: const Value(true),
        shareRole: const Value('admin'),
        adminRefereeName: const Value('Head Referee Jane'),
        updatedAt: nowMs,
      ),
    );
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: 'RE-VIQRC-26-1002',
        name: '2026 State VIQRC Championship',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-11-01T08:00:00Z',
        endDate: '2026-11-01T17:00:00Z',
        venue: const Value('High School Gym'),
        city: const Value('Dallas'),
        region: const Value('Texas'),
        isShared: const Value(false),
        updatedAt: nowMs - 1000,
      ),
    );
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: 'RE-VAIRC-26-3003',
        name: '2026 VEX AI Invitational',
        program: 'VEX AI',
        season: '2026-2027',
        startDate: '2026-11-05T08:00:00Z',
        endDate: '2026-11-05T17:00:00Z',
        venue: const Value('Engineering Hall'),
        city: const Value('Houston'),
        region: const Value('Texas'),
        isShared: const Value(false),
        updatedAt: nowMs - 2000,
      ),
    );
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: 'RE-OTHER-26-4004',
        name: '2026 Open Robotics Scrimmage',
        program: 'VEX',
        season: '2026-2027',
        startDate: '2026-11-10T08:00:00Z',
        endDate: '2026-11-10T17:00:00Z',
        venue: const Value('Community Center'),
        city: const Value('San Antonio'),
        region: const Value('Texas'),
        isShared: const Value(false),
        updatedAt: nowMs - 3000,
      ),
    );

    // Seed teams
    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('1114A'),
        teamName: Value('Simbotics'),
        organization: Value('Gov. Simcoe SS'),
        rank: Value(1),
      ),
    );
    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('2056A'),
        teamName: Value('OP Robotics'),
        rank: Value(14),
      ),
    );
    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('217A'),
        teamName: Value('ThunderChickens'),
        rank: Value(null),
      ),
    );

    // Seed matches (Red vs Blue and single-alliance)
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m1'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Qualifier #12'),
        field: const Value('Field 1'),
        scheduledTime: const Value('2026-10-24T09:30:00Z'),
        redTeamsJson: Value(jsonEncode(['1114A', '2056A'])),
        blueTeamsJson: Value(jsonEncode(['217A', '148A'])),
      ),
    );
    await testDb.into(testDb.matches).insert(
      MatchesCompanion(
        matchId: const Value('m2'),
        divisionId: const Value(1),
        sku: const Value('RE-V5RC-26-4487'),
        name: const Value('Practice #1'),
        field: const Value('Field 2'),
        scheduledTime: const Value('2026-10-24T08:15:00Z'),
        redTeamsJson: Value(jsonEncode(['3333A', '4444B'])),
        blueTeamsJson: Value(jsonEncode([])),
      ),
    );

    // Seed incident note
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-1'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 12'),
        severity: const Value('major'),
        notes: const Value('Entanglement warning'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        ruleCodesJson: Value(jsonEncode(['<SG1>', '<GG2>'])),
        createdAt: Value(nowMs),
        updatedAt: Value(nowMs + 60000),
        editHistoryJson: Value(
          encodeNoteEditHistory([
            NoteEditEntry(
              editedBy: 'Head Ref Bob',
              editedByDeviceId: 'peer-device-uuid',
              editedAt: nowMs + 60000,
              changes: const NoteEditChanges(
                severity: NoteValueChange(from: 'minor', to: 'major'),
                notes: NoteValueChange(
                  from: 'Initial warning',
                  to: 'Entanglement warning',
                ),
              ),
            ),
          ]),
        ),
      ),
    );

    mockHttpClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id': 1,
              'sku': 'RE-V5RC-26-4487',
              'name': '2026 Signature V5RC Regional',
              'program': {'code': 'V5RC'},
              'start': '2026-10-24T00:00:00Z',
              'end': '2026-10-25T00:00:00Z',
              'location': {'venue': 'Convention Center', 'city': 'Austin', 'region': 'Texas', 'country': 'United States'},
            },
            {
              'id': 2,
              'sku': 'RE-VIQRC-26-1002',
              'name': '2026 State VIQRC Championship',
              'program': {'code': 'VIQRC'},
              'start': '2026-11-01T00:00:00Z',
              'end': '2026-11-01T00:00:00Z',
              'location': {'venue': 'High School Gym', 'city': 'Dallas', 'region': 'Texas', 'country': 'United States'},
            },
            {
              'id': 3,
              'sku': 'RE-VAIRC-26-3003',
              'name': '2026 VEX AI Invitational',
              'program': {'code': 'VAIRC'},
              'start': '2026-11-05T00:00:00Z',
              'end': '2026-11-05T00:00:00Z',
              'location': {'venue': 'Engineering Hall', 'city': 'Houston', 'region': 'Texas', 'country': 'United States'},
            },
            {
              'id': 4,
              'sku': 'RE-OTHER-26-4004',
              'name': '2026 Open Robotics Scrimmage',
              'program': {'code': 'VEX'},
              'start': '2026-11-10T00:00:00Z',
              'end': '2026-11-10T00:00:00Z',
              'location': {'venue': 'Community Center', 'city': 'San Antonio', 'region': 'Texas', 'country': 'United States'},
            },
          ],
        }),
        200,
      );
    });
  });

  tearDown(() async {
    await testDb.close();
  });

  Widget buildTestableScreen({
    required Widget child,
    required ThemeData theme,
    List<Override> extraOverrides = const [],
  }) {
    return ProviderScope(
      key: UniqueKey(),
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
        ...extraOverrides,
      ],
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  for (final themeEntry in {
    'Light Theme': AppTheme.lightTheme,
    'Dark Theme': AppTheme.darkTheme,
  }.entries) {
    final themeName = themeEntry.key;
    final themeData = themeEntry.value;
    final isDark = themeData.brightness == Brightness.dark;
    final expectedGreen = isDark ? Colors.green.shade300 : Colors.green.shade800;

    group('WCAG 1.4.3 & 1.4.1 Color Contrast ($themeName)', () {
      testWidgets('HomeScreen meets contrast guidelines and uses accessible green sharing badge', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const HomeScreen()),
        );
        await tester.pumpAndSettle();

        expect(find.text('RE-V5RC-26-4487'), findsOneWidget);
        expect(find.text('RE-VIQRC-26-1002'), findsOneWidget);
        expect(find.text('RE-VAIRC-26-3003'), findsOneWidget);
        expect(find.text('RE-OTHER-26-4004'), findsOneWidget);

        final sharingText = tester.widget<Text>(find.textContaining('Sharing:'));
        expect(sharingText.style?.color, equals(expectedGreen));

        await expectMeetsTextContrastGuideline(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(Duration.zero);
      });

      testWidgets('EventSelectionScreen, RegionPickerSheet, and DivisionPickerSheet meet contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const EventSelectionScreen()),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            child: Scaffold(
              body: RegionPickerSheet(
                selectedRegions: const {'Texas'},
                onRegionsApplied: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            child: Scaffold(
              body: DivisionPickerSheet(
                config: getRegionDivisionConfig('United States')!,
                selectedDivisions: const {'Texas'},
                onDivisionsApplied: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('MatchScheduleScreen & Match Details Sheet meet contrast and show explicit RED/BLUE badges', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const MatchScheduleScreen()),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('RED')).dx, greaterThan(tester.getTopLeft(find.text('1114A')).dx));
        expect(tester.getTopLeft(find.text('RED')).dx, greaterThan(tester.getTopLeft(find.text('2056A')).dx));
        expect(tester.getTopLeft(find.text('BLUE')).dx, greaterThan(tester.getTopLeft(find.text('148A')).dx));
        expect(tester.getTopLeft(find.text('BLUE')).dx, greaterThan(tester.getTopLeft(find.text('217A')).dx));
        final listPill148 = find.ancestor(of: find.text('148A'), matching: find.byType(Container)).first;
        final listPill1114 = find.ancestor(of: find.text('1114A'), matching: find.byType(Container)).first;
        expect(tester.getSize(listPill148).width, equals(tester.getSize(listPill1114).width));
        await expectMeetsTextContrastGuideline(tester);

        // Open Red vs Blue match details modal
        await tester.tap(find.text('Q 12'));
        await tester.pumpAndSettle();

        final redCard = find.byKey(const ValueKey('match_team_1114A'));
        final redCard2 = find.byKey(const ValueKey('match_team_2056A'));
        final blueCard = find.byKey(const ValueKey('match_team_217A'));
        final blueCard2 = find.byKey(const ValueKey('match_team_148A'));
        final redLabel1 = find.descendant(of: redCard, matching: find.text('RED'));
        final redPill1 = find.descendant(of: redCard, matching: find.text('1114A'));
        final blueLabel1 = find.descendant(of: blueCard, matching: find.text('BLUE'));
        final bluePill1 = find.descendant(of: blueCard, matching: find.text('217A'));
        expect(redLabel1, findsOneWidget);
        expect(find.descendant(of: redCard2, matching: find.text('RED')), findsOneWidget);
        expect(blueLabel1, findsOneWidget);
        expect(find.descendant(of: blueCard2, matching: find.text('BLUE')), findsOneWidget);
        expect(tester.getTopLeft(redLabel1).dx, greaterThan(tester.getTopLeft(redPill1).dx));
        expect(tester.getTopLeft(blueLabel1).dx, greaterThan(tester.getTopLeft(bluePill1).dx));
        final modalPill1114 = find.ancestor(of: redPill1, matching: find.byType(Container)).first;
        final modalPill217 = find.ancestor(of: bluePill1, matching: find.byType(Container)).first;
        expect(tester.getSize(modalPill1114).width, equals(tester.getSize(modalPill217).width));
        expect(tester.getSize(modalPill1114).width, equals(tester.getSize(listPill1114).width));

        await expectMeetsTextContrastGuideline(tester);

        // Close modal and open single-alliance match details modal (should not show RED/BLUE badges)
        Navigator.of(tester.element(redCard)).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.text('P 1'));
        await tester.pumpAndSettle();

        final singleCard = find.byKey(const ValueKey('match_team_3333A'));
        expect(singleCard, findsOneWidget);
        expect(find.descendant(of: singleCard, matching: find.text('RED')), findsNothing);
        expect(find.descendant(of: singleCard, matching: find.text('BLUE')), findsNothing);
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('TeamListScreen, Team History Sheet, IncidentLoggerScreen, AddIncidentSheet, RuleSelectionSheet, and NoteEditHistorySheet meet contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const TeamListScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.tap(find.text('1114A'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.tap(find.text('Schedule'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const IncidentLoggerScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.tap(find.text('Add Note'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        final majorSegment = find.text('Major');
        await tester.ensureVisible(majorSegment);
        await tester.tap(majorSegment);
        await tester.pumpAndSettle();
        final saveNoteBtn = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveNoteBtn);
        await tester.tap(saveNoteBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rule_violations_required_badge')), findsOneWidget);
        expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            child: Scaffold(
              body: RuleSelectionSheet(
                ruleset: getGameRuleset('V5RC', '2026-2027'),
                initialSelectedRules: const {'<SG1>'},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        final editedNote = IncidentNote(
          id: 'note-1',
          sku: 'RE-V5RC-26-4487',
          teamNumber: '1114A',
          matchId: 'Q 12',
          ruleCodesJson: jsonEncode(['<SG1>', '<GG2>']),
          severity: 'major',
          notes: 'Entanglement warning',
          refereeName: 'Head Referee Jane',
          deviceId: 'test-device-uuid',
          createdAt: nowMs,
          updatedAt: nowMs + 60000,
          editHistoryJson: encodeNoteEditHistory([
            NoteEditEntry(
              editedBy: 'Head Ref Bob',
              editedByDeviceId: 'peer-device-uuid',
              editedAt: nowMs + 60000,
              changes: const NoteEditChanges(
                severity: NoteValueChange(from: 'minor', to: 'major'),
                notes: NoteValueChange(
                  from: 'Initial warning',
                  to: 'Entanglement warning',
                ),
              ),
            ),
          ]),
          photoIdsJson: '[]',
          reportsJson: '[]',
          forJudges: false,
          isDeleted: false,
          version: 2,
          isSynced: true,
        );
        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            child: Scaffold(body: NoteEditHistorySheet(note: editedNote)),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('RulesScreen & Rule Details Sheet meet contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const RulesScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.tap(find.text('<SG1>'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('SettingsScreen (unshared, shared admin, shared member, checking & error states) meets contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        // 1. Unshared Event Manage view
        const unsharedState = EventShareState(sku: 'RE-V5RC-26-4487', isShared: false);
        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(unsharedState)),
            ],
            child: const SettingsScreen(
              showAppBar: true,
              isEventManagePage: true,
              eventSku: 'RE-V5RC-26-4487',
              overrideVersion: '2026.12.13+352',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        // 2. Shared Admin with Idle/Ready & successful connection message
        final adminSettings = SyncSettingsState(
          currentSku: 'RE-V5RC-26-4487',
          refereeName: 'Head Referee Jane',
          deviceId: 'test-device-uuid',
          serverUrl: 'https://test.roboref.app',
          connectionStatus: ServerConnectionStatus.connectedCloud,
          lastConnectionMessage: 'Connected to Cloud Server (42 ms)',
          lastConnectionSuccess: true,
          serverVersion: '1.0.0',
        );
        final sharedAdminState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.admin,
          adminRefereeName: 'Head Referee Jane',
          participants: [
            ShareParticipantModel(
              deviceId: 'test-device-uuid',
              refereeName: 'Head Referee Jane',
              role: ShareRole.admin,
              joinedAt: 1000,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              syncSettingsProvider.overrideWith(() => _FakeSyncSettingsNotifier(adminSettings)),
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedAdminState)),
            ],
            child: const SettingsScreen(
              showAppBar: true,
              isEventManagePage: true,
              eventSku: 'RE-V5RC-26-4487',
              overrideVersion: '2026.12.13+352',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final idleReadyFinder = find.text('Idle / Ready');
        await tester.scrollUntilVisible(idleReadyFinder, 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();

        expect(tester.widget<Text>(idleReadyFinder).style?.color, equals(expectedGreen));
        expect(
          tester.widget<Text>(find.text('Connected to Cloud Server (42 ms)')).style?.color,
          equals(expectedGreen),
        );
        await expectMeetsTextContrastGuideline(tester);

        // 3. Shared Member with Checking & Error states
        final memberSettings = SyncSettingsState(
          currentSku: 'RE-V5RC-26-4487',
          refereeName: 'Scorekeeper Bob',
          deviceId: 'peer-device-uuid',
          serverUrl: 'https://test.roboref.app',
          connectionStatus: ServerConnectionStatus.unknown,
          lastConnectionMessage: 'Connection timed out',
          lastConnectionSuccess: false,
          lastError: 'Sync failed',
        );
        const sharedMemberState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.member,
          adminRefereeName: 'Head Referee Jane',
        );

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              syncSettingsProvider.overrideWith(() => _FakeSyncSettingsNotifier(memberSettings)),
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedMemberState)),
            ],
            child: const SettingsScreen(
              showAppBar: true,
              isEventManagePage: true,
              eventSku: 'RE-V5RC-26-4487',
              overrideVersion: '2026.12.13+352',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Error: Sync failed'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('EventShareSheet (Local Only, Conflict, Shared Admin & Member, Error, Previous Names) meets contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        // 1. Local Only
        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              shareControllerProvider.overrideWith(
                () => _FakeShareController(const EventShareState(sku: 'RE-V5RC-26-4487', isShared: false)),
              ),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        // 2. Conflict + Error
        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              shareControllerProvider.overrideWith(
                () => _FakeShareController(
                  EventShareState(
                    sku: 'RE-V5RC-26-4487',
                    isShared: false,
                    isConflict: true,
                    errorMessage: 'Invalid join code',
                    existingShares: [
                      ActiveShareSummary(
                        id: 'XYZ789',
                        sku: 'RE-V5RC-26-4487',
                        adminRefereeName: 'Other Head Ref',
                        participantCount: 2,
                        createdAt: 1000,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        // 3. Shared Admin (with multiple participants + ADMIN badge + Previous Names dialog)
        final sharedAdminState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.admin,
          adminDeviceId: 'test-device-uuid',
          adminRefereeName: 'Head Referee Jane',
          participants: [
            ShareParticipantModel(
              deviceId: 'test-device-uuid',
              refereeName: 'Head Referee Jane',
              previousNames: const ['Ref Jane'],
              role: ShareRole.admin,
              joinedAt: 1000,
            ),
            ShareParticipantModel(
              deviceId: 'peer-device-uuid',
              refereeName: 'Scorekeeper Bob',
              role: ShareRole.member,
              joinedAt: 1100,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedAdminState)),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();

        final adminStatusFinder = find.textContaining('(Host / Admin)');
        expect(tester.widget<Text>(adminStatusFinder).style?.color, equals(expectedGreen));
        expect(tester.widget<Text>(find.text('Admin')).style?.color, equals(expectedGreen));
        await expectMeetsTextContrastGuideline(tester);

        // Open Previous Names dialog for Scorekeeper Bob (empty previous names state)
        await tester.ensureVisible(find.text('Scorekeeper Bob'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Scorekeeper Bob'));
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // 4. Shared Member
        final sharedMemberState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.member,
          adminDeviceId: 'admin-device-uuid',
          adminRefereeName: 'Head Referee Jane',
          participants: [
            ShareParticipantModel(
              deviceId: 'admin-device-uuid',
              refereeName: 'Head Referee Jane',
              role: ShareRole.admin,
              joinedAt: 1000,
            ),
            ShareParticipantModel(
              deviceId: 'test-device-uuid',
              refereeName: 'Scorekeeper Bob',
              role: ShareRole.member,
              joinedAt: 1100,
            ),
          ],
        );

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedMemberState)),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });

      testWidgets('ShareScreen, EventImportSheet, ChangeLogScreen, and PrivacyPolicyScreen meet contrast guidelines', (tester) async {
        configureContrastViewport(tester);
        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const ShareScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(
            theme: themeData,
            child: const Scaffold(body: EventImportSheet()),
          ),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const ChangeLogScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);

        await tester.pumpWidget(
          buildTestableScreen(theme: themeData, child: const PrivacyPolicyScreen()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTextContrastGuideline(tester);
      });
    });
  }
}
