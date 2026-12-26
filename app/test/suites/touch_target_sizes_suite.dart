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
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';
import 'package:roboref/l10n/app_localizations.dart';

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
              'location': {
                'venue': 'Convention Center',
                'city': 'Austin',
                'region': 'Texas',
                'country': 'United States',
              },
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
    TargetPlatform platform = TargetPlatform.android,
    MockClient? httpClientOverride,
    List<Override> extraOverrides = const [],
  }) {
    final effectiveClient = httpClientOverride ?? mockHttpClient;
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(testDb),
        syncSettingsHttpClientProvider.overrideWithValue(effectiveClient),
        vexEventsClientProvider.overrideWithValue(
          VexEventsClient(
            client: effectiveClient,
            serverUrl: 'https://test.roboref.app',
          ),
        ),
        eventCacheServiceProvider.overrideWithValue(EventCacheService(prefs)),
        ...extraOverrides,
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme.copyWith(platform: platform),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Issue #168 Touch Target Sizes (WCAG 2.5.5 / 2.5.8)', () {
    testWidgets(
      'HomeScreen recent event PopupMenuButton is >= 48x48, exposes localized tooltip, and does not overflow on narrow viewports',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(buildTestableScreen(child: const HomeScreen()));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          final menuButtons = find.byType(PopupMenuButton<String>);
          expect(menuButtons, findsNWidgets(2));

          for (final element in menuButtons.evaluate()) {
            final size = tester.getSize(find.byWidget(element.widget));
            expect(size.width, greaterThanOrEqualTo(48.0));
            expect(size.height, greaterThanOrEqualTo(48.0));
            final widget = element.widget as PopupMenuButton<String>;
            expect(widget.padding, isNot(EdgeInsets.zero));
            expect(widget.constraints, isNull);
          }

          final regionalMenuFinder = find.byTooltip(
            'More options for 2026 Signature V5RC Regional',
          );
          expect(regionalMenuFinder, findsOneWidget);
          expect(
            find.byTooltip('More options for 2026 State VIQRC Championship'),
            findsOneWidget,
          );

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          await tester.tap(regionalMenuFinder);
          await tester.pumpAndSettle();

          expect(find.text('Share Event Online'), findsOneWidget);
          expect(find.text('Remove from recent'), findsOneWidget);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'HomeScreen event card preserves 14dp padding, 8dp title spacing, aligned menu icon, and 48dp touch target',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var navigatedToIncidents = false;
        await tester.pumpWidget(
          buildTestableScreen(
            child: HomeScreen(
              onNavigateToIncidents: () {
                navigatedToIncidents = true;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final cardFinder = find.ancestor(
          of: find.text('RE-VIQRC-26-1002'),
          matching: find.byType(Card),
        );
        expect(cardFinder, findsOneWidget);

        // Measure the visible card surface (InkWell), excluding Card's outer margin.
        final cardSurfaceFinder = find.descendant(
          of: cardFinder,
          matching: find.byType(InkWell),
        ).first;
        final skuBadgeFinder = find.ancestor(
          of: find.text('RE-VIQRC-26-1002'),
          matching: find.byType(Container),
        ).first;
        final eventNameFinder = find.descendant(
          of: cardFinder,
          matching: find.text('2026 State VIQRC Championship'),
        );
        final menuButtonFinder = find.descendant(
          of: cardFinder,
          matching: find.byType(PopupMenuButton<String>),
        );
        final menuIconFinder = find.descendant(
          of: menuButtonFinder,
          matching: find.byIcon(Icons.more_vert),
        );

        final cardRect = tester.getRect(cardSurfaceFinder);
        final wrapFinder = find.descendant(
          of: cardFinder,
          matching: find.byType(Wrap),
        );
        final wrapRect = tester.getRect(wrapFinder);
        final skuRect = tester.getRect(skuBadgeFinder);
        final eventNameRect = tester.getRect(eventNameFinder);
        final menuRect = tester.getRect(menuButtonFinder);
        final iconRect = tester.getRect(menuIconFinder);

        // 14dp top padding above SKU badge and 8dp gap before event name.
        expect(skuRect.top - cardRect.top, closeTo(14.0, 1.0));
        expect(eventNameRect.top - wrapRect.bottom, closeTo(8.0, 1.0));

        // 48x48dp touch target contained within card bounds without overlapping top-row widgets.
        expect(menuRect.width, greaterThanOrEqualTo(48.0));
        expect(menuRect.height, greaterThanOrEqualTo(48.0));
        expect(menuRect.top, greaterThanOrEqualTo(cardRect.top));
        expect(menuRect.bottom, lessThanOrEqualTo(cardRect.bottom));
        expect(menuRect.right, lessThanOrEqualTo(cardRect.right));
        expect(menuRect.overlaps(skuRect), isFalse);

        final topRowTexts = find.descendant(
          of: wrapFinder,
          matching: find.byType(Text),
        );
        for (final element in topRowTexts.evaluate()) {
          expect(
            menuRect.overlaps(tester.getRect(find.byWidget(element.widget))),
            isFalse,
          );
        }

        // Menu icon stays vertically centered with the SKU badge.
        expect((iconRect.center.dy - skuRect.center.dy).abs(), lessThanOrEqualTo(2.5));

        // When top row fits on a single line (500dp even with Ahem test font),
        // event name sits 8dp directly below the SKU badge.
        tester.view.physicalSize = const Size(500, 844);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(eventNameFinder).top - tester.getRect(skuBadgeFinder).bottom,
          closeTo(8.0, 1.0),
        );

        // Card tap still triggers event navigation.
        await tester.tap(eventNameFinder);
        await tester.pumpAndSettle();
        expect(navigatedToIncidents, isTrue);
      },
    );

    testWidgets(
      'EventSelectionScreen Reset Filters button is >= 48x48 and does not collide with Region/Division chips',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final semanticsHandle = tester.ensureSemantics();
        try {
          final emptyEventsClient = MockClient(
            (request) async => http.Response(jsonEncode({'data': []}), 200),
          );
          await tester.pumpWidget(
            buildTestableScreen(
              httpClientOverride: emptyEventsClient,
              child: const EventSelectionScreen(),
            ),
          );
          await tester.pumpAndSettle();

          // Activate V5RC and United States so Region, Division, and Reset Filters render
          await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('All Regions'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(
              TextField,
              'Search region (e.g. United States, UK, Australia)...',
            ),
            'USA',
          );
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ListTile, 'United States'));
          await tester.pumpAndSettle();

          final resetBtnFinder = find.widgetWithText(TextButton, 'Reset Filters');
          expect(resetBtnFinder, findsOneWidget);

          final resetSize = tester.getSize(resetBtnFinder);
          expect(resetSize.width, greaterThanOrEqualTo(48.0));
          expect(resetSize.height, greaterThanOrEqualTo(48.0));

          final resetSemantics = tester.getSemantics(resetBtnFinder);
          expect(resetSemantics.rect.width, greaterThanOrEqualTo(48.0));
          expect(resetSemantics.rect.height, greaterThanOrEqualTo(48.0));

          final resetRect = tester.getRect(resetBtnFinder);
          final regionRect = tester.getRect(
            find.widgetWithText(FilterChip, 'Region: United States'),
          );
          final divisionRect = tester.getRect(
            find.widgetWithText(FilterChip, 'All States'),
          );

          expect(resetRect.overlaps(regionRect), isFalse);
          expect(resetRect.overlaps(divisionRect), isFalse);
          expect(regionRect.overlaps(divisionRect), isFalse);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'EventShareSheet Copy Share Code IconButton is >= 48x48 and copies share code on tap',
      (tester) async {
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

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            buildTestableScreen(
              extraOverrides: [
                shareControllerProvider.overrideWith(
                  () => _FakeShareController(sharedAdminState),
                ),
              ],
              child: const Scaffold(
                body: EventShareSheet(sku: 'RE-V5RC-26-4487'),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final copyTooltipFinder = find.byTooltip('Copy Share Code');
          expect(copyTooltipFinder, findsOneWidget);

          final copyBtnFinder = find.ancestor(
            of: find.byIcon(Icons.copy),
            matching: find.byType(IconButton),
          );
          expect(copyBtnFinder, findsOneWidget);

          final copyBtnWidget = tester.widget<IconButton>(copyBtnFinder);
          expect(copyBtnWidget.padding, isNot(EdgeInsets.zero));
          expect(copyBtnWidget.constraints, isNull);

          final copyBtnSize = tester.getSize(copyBtnFinder);
          expect(copyBtnSize.width, greaterThanOrEqualTo(48.0));
          expect(copyBtnSize.height, greaterThanOrEqualTo(48.0));

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

          await tester.tap(copyBtnFinder);
          await tester.pumpAndSettle();

          expect(find.text('Share code copied to clipboard!'), findsOneWidget);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'RulesScreen Dismiss disclaimer IconButton is >= 48x48 and dismisses the banner on tap',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(buildTestableScreen(child: const RulesScreen()));
          await tester.pumpAndSettle();

          final dismissTooltipFinder = find.byTooltip('Dismiss disclaimer');
          expect(dismissTooltipFinder, findsOneWidget);

          final dismissFinder = find.ancestor(
            of: find.byIcon(Icons.close),
            matching: find.byType(IconButton),
          );
          expect(dismissFinder, findsOneWidget);

          final dismissWidget = tester.widget<IconButton>(dismissFinder);
          expect(dismissWidget.padding, isNot(EdgeInsets.zero));
          expect(dismissWidget.constraints?.minWidth, greaterThanOrEqualTo(48.0));
          expect(dismissWidget.constraints?.minHeight, greaterThanOrEqualTo(48.0));

          final dismissSize = tester.getSize(dismissFinder);
          expect(dismissSize.width, greaterThanOrEqualTo(48.0));
          expect(dismissSize.height, greaterThanOrEqualTo(48.0));

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

          await tester.tap(dismissFinder);
          await tester.pumpAndSettle();

          expect(find.textContaining('DISCLAIMER:'), findsNothing);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      testWidgets(
        'MatchScheduleScreen match sheet Add Note buttons are >= 48x48 (${platform.name}) and open AddIncidentSheet',
        (tester) async {
          final semanticsHandle = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              buildTestableScreen(
                platform: platform,
                child: const MatchScheduleScreen(),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.text('Q 12'));
            await tester.pumpAndSettle();

            expect(find.text('Qualification 12'), findsOneWidget);

            for (final team in ['1114A', '2056A', '148A', '217A']) {
              final addNoteFinder = find.byKey(ValueKey('add_note_$team'));
              expect(addNoteFinder, findsOneWidget);
              final size = tester.getSize(addNoteFinder);
              expect(
                size.width,
                greaterThanOrEqualTo(48.0),
                reason: 'Add Note button for $team width must be >= 48dp',
              );
              expect(
                size.height,
                greaterThanOrEqualTo(48.0),
                reason: 'Add Note button for $team height must be >= 48dp',
              );
            }

            if (platform == TargetPlatform.android) {
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            }

            final addNote1114A = find.byKey(const ValueKey('add_note_1114A'));
            await tester.ensureVisible(addNote1114A);
            await tester.tap(addNote1114A);
            await tester.pumpAndSettle();

            expect(find.text('New Note'), findsOneWidget);
          } finally {
            semanticsHandle.dispose();
          }
        },
      );
    }

    testWidgets(
      'MatchScheduleScreen match sheet centers Add Note vertically when there is space and moves it up when pills wrap underneath',
      (tester) async {
        tester.view.physicalSize = const Size(412, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // 1 note for 2056A (fits beside Add Note button on one line)
        await testDb.into(testDb.incidentNotes).insert(
          IncidentNotesCompanion(
            id: const Value('n_2056_1'),
            sku: const Value('RE-V5RC-26-4487'),
            teamNumber: const Value('2056A'),
            matchId: const Value('Q 12'),
            severity: const Value('minor'),
            notes: const Value('Single minor'),
            refereeName: const Value('Head Referee Jane'),
            deviceId: const Value('d1'),
            ruleCodesJson: Value(jsonEncode(['<SG1>'])),
            createdAt: Value(nowMs),
            updatedAt: Value(nowMs),
          ),
        );

        // 4 distinct notes for 1114A (does not fit beside Add Note button -> wraps underneath)
        final multiNotes = [
          ('n_1114_1', 'major', ['<SG1>']),
          ('n_1114_2', 'minor', ['<GG2>']),
          ('n_1114_3', 'disabled', ['<S1>']),
          ('n_1114_4', 'minor', ['<G4>']),
        ];
        for (final (id, severity, rules) in multiNotes) {
          await testDb.into(testDb.incidentNotes).insert(
            IncidentNotesCompanion(
              id: Value(id),
              sku: const Value('RE-V5RC-26-4487'),
              teamNumber: const Value('1114A'),
              matchId: const Value('Q 12'),
              severity: Value(severity),
              notes: Value('Note $id'),
              refereeName: const Value('Head Referee Jane'),
              deviceId: const Value('d1'),
              ruleCodesJson: Value(jsonEncode(rules)),
              createdAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );
        }

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            buildTestableScreen(child: const MatchScheduleScreen()),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Q 12'));
          await tester.pumpAndSettle();

          expect(find.text('Qualification 12'), findsOneWidget);

          // Case 1: Team with no notes logged (148A) -> Add Note centered vertically
          final card148 = find.descendant(
            of: find.byKey(const ValueKey('match_team_148A')),
            matching: find.byType(DecoratedBox),
          ).first;
          final addNote148 = find.byKey(const ValueKey('add_note_148A'));
          final noNotes148 = find.descendant(
            of: find.byKey(const ValueKey('match_team_148A')),
            matching: find.text('No notes for this match'),
          );
          final card148Rect = tester.getRect(card148);
          final addNote148Rect = tester.getRect(addNote148);
          final noNotes148Rect = tester.getRect(noNotes148);

          expect(addNote148Rect.width, greaterThanOrEqualTo(48.0));
          expect(addNote148Rect.height, greaterThanOrEqualTo(48.0));
          expect(
            (card148Rect.center.dy - addNote148Rect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
            reason: 'Add Note button for 148A should be centered vertically when no notes are logged',
          );
          expect(
            noNotes148Rect.right,
            lessThanOrEqualTo(addNote148Rect.left),
            reason: '"No notes for this match" should sit to the left of the centered Add Note button',
          );

          // Case 2: Team with 1 violation pill (2056A) -> fits beside Add Note, centered vertically
          final card2056 = find.descendant(
            of: find.byKey(const ValueKey('match_team_2056A')),
            matching: find.byType(DecoratedBox),
          ).first;
          final addNote2056 = find.byKey(const ValueKey('add_note_2056A'));
          final pill2056 = find.descendant(
            of: find.byKey(const ValueKey('match_team_2056A')),
            matching: find.text('Minor <SG1> ×1'),
          );
          final card2056Rect = tester.getRect(card2056);
          final addNote2056Rect = tester.getRect(addNote2056);
          final pill2056Rect = tester.getRect(pill2056);

          expect(addNote2056Rect.width, greaterThanOrEqualTo(48.0));
          expect(addNote2056Rect.height, greaterThanOrEqualTo(48.0));
          expect(
            (card2056Rect.center.dy - addNote2056Rect.center.dy).abs(),
            lessThanOrEqualTo(1.0),
            reason: 'Add Note button for 2056A should be centered vertically when 1 pill fits beside it',
          );
          expect(
            pill2056Rect.right,
            lessThanOrEqualTo(addNote2056Rect.left),
            reason: 'Single violation pill should sit to the left of the centered Add Note button',
          );

          // Case 3: Team with many violation pills (1114A) -> Add Note moves up, pills go underneath
          final card1114 = find.descendant(
            of: find.byKey(const ValueKey('match_team_1114A')),
            matching: find.byType(DecoratedBox),
          ).first;
          final addNote1114 = find.byKey(const ValueKey('add_note_1114A'));
          final card1114Rect = tester.getRect(card1114);
          final addNote1114Rect = tester.getRect(addNote1114);

          expect(addNote1114Rect.width, greaterThanOrEqualTo(48.0));
          expect(addNote1114Rect.height, greaterThanOrEqualTo(48.0));
          expect(
            (addNote1114Rect.top - (card1114Rect.top + 12.0)).abs(),
            lessThanOrEqualTo(1.0),
            reason: 'Add Note button for 1114A should move up to the top row when pills overflow',
          );
          expect(
            addNote1114Rect.center.dy,
            lessThan(card1114Rect.center.dy),
            reason: 'Add Note button for 1114A should be above the vertical center of the card',
          );

          final pillLabels1114 = [
            'Major <SG1> ×1',
            'Disabled <S1> ×1',
            'Minor <G4> ×1',
            'Minor <GG2> ×1',
          ];
          double maxPillRight = 0;
          for (final label in pillLabels1114) {
            final pillFinder = find.descendant(
              of: find.byKey(const ValueKey('match_team_1114A')),
              matching: find.text(label),
            );
            expect(pillFinder, findsOneWidget);
            final pillRect = tester.getRect(pillFinder);
            expect(
              pillRect.top,
              greaterThanOrEqualTo(addNote1114Rect.bottom),
              reason: 'Pill "$label" should be placed underneath the Add Note button',
            );
            if (pillRect.right > maxPillRight) {
              maxPillRight = pillRect.right;
            }
          }
          expect(
            maxPillRight,
            greaterThan(addNote1114Rect.left),
            reason: 'Violation pills underneath should use the full width beneath the Add Note button',
          );

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}
