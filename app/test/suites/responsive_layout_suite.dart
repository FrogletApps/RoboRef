import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/core/widgets/responsive_content_container.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/incidents/models/note_report_entry.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/screens/privacy_policy_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/user_reports_screen.dart';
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

class _FakeAssetBundle extends CachingAssetBundle {
  final Map<String, String> assets;
  _FakeAssetBundle(this.assets);

  @override
  Future<ByteData> load(String key) async {
    final value = assets[key];
    if (value == null) {
      throw FlutterError('Unable to load asset: $key');
    }
    final bytes = utf8.encode(value);
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase testDb;
  late SharedPreferences prefs;
  late MockClient mockHttpClient;
  const skuA = 'RE-V5RC-26-4487';
  const skuB = 'RE-VIQRC-26-1002';
  const skuC = 'RE-V5RC-26-3003';
  final nowMs = DateTime(2026, 12, 20, 10, 0).millisecondsSinceEpoch;

  setUp(() async {
    HomeScreen.resetDeepLinkCheckForTesting();
    SharedPreferences.setMockInitialValues({
      'current_sku': skuA,
      'referee_name': 'Head Referee Jane',
      'device_id': 'dev-admin',
      'server_url': 'https://test.roboref.app',
    });
    prefs = await SharedPreferences.getInstance();
    testDb = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));

    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: skuA,
        name: 'Regional Robotics Championship',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2026-12-20T08:00:00Z',
        endDate: '2026-12-21T17:00:00Z',
        venue: const Value('Convention Center'),
        city: const Value('Austin'),
        region: const Value('Texas'),
        isShared: const Value(true),
        shareId: const Value('SHR317'),
        shareRole: const Value('admin'),
        adminDeviceId: const Value('dev-admin'),
        adminRefereeName: const Value('Head Referee Jane'),
        updatedAt: nowMs,
      ),
    );
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: skuB,
        name: 'Winter Qualifier Tournament',
        program: 'VIQRC',
        season: '2026-2027',
        startDate: '2026-12-28T08:00:00Z',
        endDate: '2026-12-28T17:00:00Z',
        venue: const Value('Oak Ridge HS'),
        city: const Value('Dallas'),
        region: const Value('Texas'),
        isShared: const Value(false),
        updatedAt: nowMs - 1000,
      ),
    );
    await testDb.upsertEvent(
      EventsCompanion.insert(
        sku: skuC,
        name: 'Spring Signature Classic',
        program: 'V5RC',
        season: '2026-2027',
        startDate: '2027-01-10T08:00:00Z',
        endDate: '2027-01-11T17:00:00Z',
        venue: const Value('State Arena'),
        city: const Value('Houston'),
        region: const Value('Texas'),
        isShared: const Value(false),
        updatedAt: nowMs - 2000,
      ),
    );

    mockHttpClient = MockClient((request) async {
      if (request.url.path.endsWith('/api/health')) {
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id': 1,
              'sku': skuA,
              'name': 'Regional Robotics Championship',
              'program': {'code': 'V5RC'},
              'start': '2026-12-20T00:00:00Z',
              'end': '2026-12-21T00:00:00Z',
              'location': {
                'venue': 'Convention Center',
                'city': 'Austin',
                'region': 'Texas',
                'country': 'United States',
              },
            },
            {
              'id': 2,
              'sku': skuB,
              'name': 'Winter Qualifier Tournament',
              'program': {'code': 'VIQRC'},
              'start': '2026-12-28T00:00:00Z',
              'end': '2026-12-28T00:00:00Z',
              'location': {
                'venue': 'Oak Ridge HS',
                'city': 'Dallas',
                'region': 'Texas',
                'country': 'United States',
              },
            },
            {
              'id': 3,
              'sku': skuC,
              'name': 'Spring Signature Classic',
              'program': {'code': 'V5RC'},
              'start': '2027-01-10T00:00:00Z',
              'end': '2027-01-11T00:00:00Z',
              'location': {
                'venue': 'State Arena',
                'city': 'Houston',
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

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget buildApp(
    Widget child, {
    List<Override> extraOverrides = const [],
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(testDb),
        syncSettingsHttpClientProvider.overrideWithValue(mockHttpClient),
        syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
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
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, widget) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: widget!,
        ),
        home: child,
      ),
    );
  }

  void expectCenteredWithin(Rect rect, double viewportWidth, double maxWidth) {
    expect(rect.width, lessThanOrEqualTo(maxWidth + 0.5));
    expect((rect.center.dx - viewportWidth / 2).abs(), lessThanOrEqualTo(1.5));
  }

  group('ResponsiveContentContainer.listPadding', () {
    test('returns exact basePadding on compact and narrow viewports', () {
      const base = EdgeInsets.symmetric(horizontal: 16, vertical: 20);
      for (final width in [360.0, 390.0, 599.0]) {
        expect(
          ResponsiveContentContainer.listPadding(
            width,
            maxContentWidth: ResponsiveMaxWidths.prose,
            basePadding: base,
          ),
          equals(base),
        );
      }
      // At 700dp with 680dp max width, (700 - 680)/2 = 10 < 16 base left/right padding
      expect(
        ResponsiveContentContainer.listPadding(
          700.0,
          maxContentWidth: ResponsiveMaxWidths.prose,
          basePadding: base,
        ),
        equals(base),
      );
    });

    test('computes symmetric horizontal padding on wide viewports', () {
      const base = EdgeInsets.symmetric(horizontal: 16, vertical: 20);
      final pad1280 = ResponsiveContentContainer.listPadding(
        1280.0,
        maxContentWidth: ResponsiveMaxWidths.prose,
        basePadding: base,
      );
      expect(pad1280, equals(const EdgeInsets.fromLTRB(300, 20, 300, 20)));

      final pad1600 = ResponsiveContentContainer.listPadding(
        1600.0,
        maxContentWidth: ResponsiveMaxWidths.form,
        basePadding: const EdgeInsets.all(16),
      );
      expect(pad1600, equals(const EdgeInsets.fromLTRB(440, 16, 440, 16)));
    });
  });

  group('Compact Viewport Preservation (390x844)', () {
    testWidgets('HomeScreen, EventSelectionScreen, and SettingsScreen stay full-width single column', (tester) async {
      setViewport(tester, const Size(390, 844));

      await tester.pumpWidget(buildApp(const HomeScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final homeAddRect = tester.getRect(find.widgetWithText(ElevatedButton, 'Add a new event'));
      expect(homeAddRect.width, closeTo(390 - 32, 1.0));
      final homeCard1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
      final homeCard2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
      expect(homeCard2.top, greaterThanOrEqualTo(homeCard1.bottom));

      await tester.pumpWidget(buildApp(const EventSelectionScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final esCard1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
      final esCard2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
      expect(esCard2.top, greaterThanOrEqualTo(esCard1.bottom));

      await tester.pumpWidget(buildApp(const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final refNameRect = tester.getRect(find.widgetWithText(TextField, 'Referee Display Name'));
      expect(refNameRect.width, closeTo(390 - 32, 1.0));
    });

    testWidgets('PrivacyPolicyScreen, ChangeLogScreen, IncidentLoggerScreen, and UserReportsScreen preserve compact padding', (tester) async {
      setViewport(tester, const Size(390, 844));

      await tester.pumpWidget(buildApp(const PrivacyPolicyScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(MarkdownBody)).width, closeTo(390 - 32, 1.0));

      final changelogBundle = _FakeAssetBundle({
        'assets/changeLog.md': '# Change Log\n\n## 2026.12.26+525\n\n- **Test Entry**: Long description text for wrapping verification.\n',
      });
      await tester.pumpWidget(buildApp(ChangeLogScreen(assetBundle: changelogBundle)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(TextField)).width, closeTo(390 - 32, 1.0));

      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'note-compact-1',
          sku: skuA,
          teamNumber: '1114A',
          ruleCodesJson: '[]',
          severity: 'general',
          notes: 'Compact note text',
          refereeName: 'Head Referee Jane',
          deviceId: 'dev-admin',
          createdAt: nowMs,
          updatedAt: nowMs,
          reportsJson: Value(
            encodeNoteReports([
              NoteReportEntry(
                reportedBy: 'Ref Bob',
                reportedByDeviceId: 'dev-bob',
                reportedAt: nowMs,
              ),
            ]),
          ),
        ),
      );

      await tester.pumpWidget(buildApp(const IncidentLoggerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(TextField)).width, closeTo(390 - 24, 1.0));

      await tester.pumpWidget(buildApp(const UserReportsScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final reportCard = find.byKey(const ValueKey('user_report_card_note-compact-1'));
      expect(tester.getRect(reportCard).width, closeTo(390 - 24, 1.0));
    });
  });

  group('Prose, Settings & Reports Max-Widths (1280x800 and 1600x900)', () {
    for (final size in [const Size(1280, 800), const Size(1600, 900)]) {
      testWidgets('PrivacyPolicyScreen bounds MarkdownBody with full-bleed Scrollbar at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        setViewport(tester, size);

        await tester.pumpWidget(buildApp(const PrivacyPolicyScreen()));
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expect(tester.getRect(find.byType(Scrollbar)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.byType(MarkdownBody)),
          size.width,
          ResponsiveMaxWidths.prose,
        );

        // Drag-scrolling works from the outer left margin
        final controller = tester.widget<ListView>(find.byType(ListView)).controller;
        final initialOffset = tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
        expect(controller, isNull);
        await tester.dragFrom(Offset(40, size.height / 2), const Offset(0, -300));
        await tester.pumpAndSettle();
        final newOffset = tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
        expect(newOffset, greaterThan(initialOffset));
      });

      testWidgets('ChangeLogScreen bounds search & cards with full-bleed RefreshIndicator at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        setViewport(tester, size);
        final bundle = _FakeAssetBundle({
          'assets/changeLog.md': '''
# Change Log

## 2026.12.26+525

- **Wide Screen Check**: RoboRef keeps release notes readable on tablets, foldables, and desktops without stretching text across the entire screen.
''',
        });

        await tester.pumpWidget(buildApp(ChangeLogScreen(assetBundle: bundle)));
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(RefreshIndicator)).width, closeTo(size.width, 0.5));
        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.byType(TextField)),
          size.width,
          ResponsiveMaxWidths.prose,
        );
        expectCenteredWithin(
          tester.getRect(find.byType(Card).first),
          size.width,
          ResponsiveMaxWidths.prose,
        );

        // Pull-to-refresh gesture triggers from outer margin
        await tester.dragFrom(const Offset(40, 200), const Offset(0, 300));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('SettingsScreen bounds controls in standalone and Manage modes at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        setViewport(tester, size);

        await tester.pumpWidget(buildApp(const SettingsScreen()));
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.widgetWithText(TextField, 'Referee Display Name')),
          size.width,
          ResponsiveMaxWidths.form,
        );
        final themeSegmented = find.byType(SegmentedButton<ThemeMode>);
        await tester.scrollUntilVisible(
          themeSegmented,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expectCenteredWithin(
          tester.getRect(themeSegmented),
          size.width,
          ResponsiveMaxWidths.form,
        );

        final adminShareState = EventShareState(
          sku: skuA,
          isShared: true,
          shareId: 'SHR317',
          role: ShareRole.admin,
          adminDeviceId: 'dev-admin',
          adminRefereeName: 'Head Referee Jane',
          participants: [
            ShareParticipantModel(
              deviceId: 'dev-admin',
              refereeName: 'Head Referee Jane',
              role: ShareRole.admin,
              joinedAt: nowMs,
            ),
          ],
        );

        await tester.pumpWidget(
          buildApp(
            const SettingsScreen(showAppBar: false, isEventManagePage: true, eventSku: skuA),
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(adminShareState)),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.byKey(const ValueKey('manage_connected_event_card'))),
          size.width,
          ResponsiveMaxWidths.form,
        );
        expectCenteredWithin(
          tester.getRect(find.widgetWithText(TextField, 'Referee Display Name')),
          size.width,
          ResponsiveMaxWidths.form,
        );
        expectCenteredWithin(
          tester.getRect(find.byType(DropdownButtonFormField<int>)),
          size.width,
          ResponsiveMaxWidths.form,
        );
        final syncDropdown = find.byType(DropdownButtonFormField<SyncServerPreset>);
        await tester.scrollUntilVisible(
          syncDropdown,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expectCenteredWithin(
          tester.getRect(syncDropdown),
          size.width,
          ResponsiveMaxWidths.form,
        );
      });

      testWidgets('UserReportsScreen bounds report cards at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        setViewport(tester, size);
        await testDb.into(testDb.incidentNotes).insert(
          IncidentNotesCompanion.insert(
            id: 'note-report-wide',
            sku: skuA,
            teamNumber: '254A',
            ruleCodesJson: '[]',
            severity: 'minor',
            notes: 'Reported note body for width test',
            refereeName: 'Ref Alice',
            deviceId: 'dev-alice',
            createdAt: nowMs,
            updatedAt: nowMs,
            reportsJson: Value(
              encodeNoteReports([
                NoteReportEntry(
                  reportedBy: 'Ref Bob',
                  reportedByDeviceId: 'dev-bob',
                  reportedAt: nowMs,
                ),
              ]),
            ),
          ),
        );

        await tester.pumpWidget(buildApp(const UserReportsScreen()));
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.byKey(const ValueKey('user_report_card_note-report-wide'))),
          size.width,
          ResponsiveMaxWidths.form,
        );
      });
    }
  });

  group('Multi-Column Grids & Bounded Headers', () {
    testWidgets('HomeScreen uses single column at 800dp and 2 columns at 840dp, 1280dp, 1600dp with bounded actions', (tester) async {
      // 800dp: single column
      setViewport(tester, const Size(800, 1000));
      await tester.pumpWidget(buildApp(const HomeScreen()));
      await tester.pumpAndSettle();

      expectCenteredWithin(
        tester.getRect(find.widgetWithText(ElevatedButton, 'Add a new event')),
        800,
        ResponsiveMaxWidths.homeActions,
      );
      var card1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
      var card2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
      expect(card2.top, greaterThanOrEqualTo(card1.bottom));

      for (final size in [const Size(840, 1000), const Size(1280, 800), const Size(1600, 900)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(RefreshIndicator)).width, closeTo(size.width, 0.5));
        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.widgetWithText(ElevatedButton, 'Add a new event')),
          size.width,
          ResponsiveMaxWidths.homeActions,
        );

        card1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
        card2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
        final card3 = tester.getRect(find.ancestor(of: find.text(skuC), matching: find.byType(Card)));
        expect(card1.top, closeTo(card2.top, 0.5));
        expect(card2.left, greaterThan(card1.right));
        expect(card3.top, greaterThanOrEqualTo(card1.bottom));
        expect(card2.right - card1.left, lessThanOrEqualTo(ResponsiveMaxWidths.twoColumnGrid + 0.5));
      }

      // Pull-to-refresh works from outer margin at 1600x900
      await tester.dragFrom(const Offset(40, 200), const Offset(0, 300));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen handles 2.0x text scale at 1280x800 without overflow', (tester) async {
      setViewport(tester, const Size(1280, 800));
      await tester.pumpWidget(
        buildApp(
          const HomeScreen(),
          textScaler: const TextScaler.linear(2.0),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('EventSelectionScreen uses single column at 800dp and 2 columns at 840dp, 1280dp, 1600dp with bounded search field', (tester) async {
      setViewport(tester, const Size(800, 1000));
      await tester.pumpWidget(buildApp(const EventSelectionScreen()));
      await tester.pumpAndSettle();

      // Expand search bar to check width constraint
      await tester.tap(find.byKey(const ValueKey('toggle_search_event_selection')));
      await tester.pumpAndSettle();
      expectCenteredWithin(
        tester.getRect(find.byType(TextField)),
        800,
        ResponsiveMaxWidths.form,
      );
      var card1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
      var card2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
      expect(card2.top, greaterThanOrEqualTo(card1.bottom));

      for (final size in [const Size(840, 1000), const Size(1280, 800), const Size(1600, 900)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();

        expect(tester.getRect(find.byType(RefreshIndicator)).width, closeTo(size.width, 0.5));
        expect(tester.getRect(find.byType(ListView)).width, closeTo(size.width, 0.5));
        expectCenteredWithin(
          tester.getRect(find.byType(TextField)),
          size.width,
          ResponsiveMaxWidths.form,
        );

        card1 = tester.getRect(find.ancestor(of: find.text(skuA), matching: find.byType(Card)));
        card2 = tester.getRect(find.ancestor(of: find.text(skuB), matching: find.byType(Card)));
        expect(card1.top, closeTo(card2.top, 0.5));
        expect(card2.left, greaterThan(card1.right));
        expect(card2.right - card1.left, lessThanOrEqualTo(ResponsiveMaxWidths.twoColumnGrid + 0.5));
      }
    });

    testWidgets('IncidentLoggerScreen uses single column at 840dp and 2 columns at 900dp, 1280dp, 1600dp including photo strip', (tester) async {
      await testDb.into(testDb.notePhotos).insert(
        NotePhotosCompanion.insert(
          id: 'photo-wide-1',
          noteId: 'note-wide-1',
          sku: skuA,
          mimeType: const Value('image/png'),
          bytes: Value(_kTinyPng),
          createdAt: nowMs,
        ),
      );
      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'note-wide-1',
          sku: skuA,
          teamNumber: '1114A',
          ruleCodesJson: '[]',
          severity: 'general',
          notes: 'First wide note with photo attachment',
          refereeName: 'Head Referee Jane',
          deviceId: 'dev-admin',
          createdAt: nowMs,
          updatedAt: nowMs,
          photoIdsJson: Value(jsonEncode(['photo-wide-1'])),
        ),
      );
      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'note-wide-2',
          sku: skuA,
          teamNumber: '2056A',
          ruleCodesJson: '[]',
          severity: 'minor',
          notes: 'Second wide note',
          refereeName: 'Head Referee Jane',
          deviceId: 'dev-admin',
          createdAt: nowMs - 1000,
          updatedAt: nowMs - 1000,
        ),
      );
      await testDb.into(testDb.incidentNotes).insert(
        IncidentNotesCompanion.insert(
          id: 'note-wide-3',
          sku: skuA,
          teamNumber: '254A',
          ruleCodesJson: '[]',
          severity: 'major',
          notes: 'Third wide note',
          refereeName: 'Head Referee Jane',
          deviceId: 'dev-admin',
          createdAt: nowMs - 2000,
          updatedAt: nowMs - 2000,
        ),
      );

      // 840dp: still single column (< 900dp)
      setViewport(tester, const Size(840, 1000));
      await tester.pumpWidget(buildApp(const IncidentLoggerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expectCenteredWithin(
        tester.getRect(find.byType(TextField)),
        840,
        ResponsiveMaxWidths.form,
      );
      var card1 = tester.getRect(find.ancestor(of: find.text('1114A'), matching: find.byType(Card)));
      var card2 = tester.getRect(find.ancestor(of: find.text('2056A'), matching: find.byType(Card)));
      expect(card2.top, greaterThanOrEqualTo(card1.bottom));

      // 900dp, 1280dp, 1600dp: 2 columns
      for (final size in [const Size(900, 1000), const Size(1280, 800), const Size(1600, 900)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(tester.getRect(find.byType(RefreshIndicator)).width, closeTo(size.width, 0.5));
        expect(tester.getRect(find.byKey(const ValueKey('note_photo_thumb_photo-wide-1'))), isNotNull);
        expectCenteredWithin(
          tester.getRect(find.byType(TextField)),
          size.width,
          ResponsiveMaxWidths.form,
        );

        card1 = tester.getRect(find.ancestor(of: find.text('1114A'), matching: find.byType(Card)));
        card2 = tester.getRect(find.ancestor(of: find.text('2056A'), matching: find.byType(Card)));
        final card3 = tester.getRect(find.ancestor(of: find.text('254A'), matching: find.byType(Card)));
        expect(card1.top, closeTo(card2.top, 0.5));
        expect(card2.left, greaterThan(card1.right));
        expect(card3.top, greaterThanOrEqualTo(card1.bottom));
        expect(card2.right - card1.left, lessThanOrEqualTo(ResponsiveMaxWidths.twoColumnGrid + 0.5));
      }
    });
  });
}
