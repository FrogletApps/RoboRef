import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/utils/escalation_utils.dart';
import 'package:roboref/core/utils/event_regions.dart';
import 'package:roboref/core/utils/server_info_sanitizer.dart';
import 'package:roboref/core/widgets/qr_image_view.dart';
import 'package:roboref/core/widgets/sheet_drag_handle.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_data/screens/event_import_sheet.dart';
import 'package:roboref/features/event_data/services/vex_events_client.dart';
import 'package:roboref/features/event_selection/screens/event_selection_screen.dart';
import 'package:roboref/features/event_selection/services/event_cache_service.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/event_selection/widgets/event_filters_bar.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/home/screens/share_screen.dart';
import 'package:roboref/features/incidents/models/note_edit_entry.dart';
import 'package:roboref/features/incidents/models/note_report_entry.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/incidents/widgets/escalation_recommendation_banner.dart';
import 'package:roboref/features/incidents/widgets/note_edit_history_sheet.dart';
import 'package:roboref/features/incidents/widgets/note_photo_strip.dart';
import 'package:roboref/features/incidents/widgets/note_photo_viewer_dialog.dart';
import 'package:roboref/features/matches/screens/match_schedule_screen.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/settings/screens/local_server_picker_screen.dart';
import 'package:roboref/features/settings/screens/privacy_policy_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_models.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';
import 'package:roboref/features/sharing/widgets/event_share_sheet.dart';
import 'package:roboref/features/sharing/widgets/user_reports_screen.dart';
import 'package:roboref/features/teams/screens/team_list_screen.dart';
import 'package:roboref/l10n/app_localizations.dart';

Uint8List _createSampleJpeg() {
  final image = img.Image(width: 24, height: 24);
  img.fill(image, color: img.ColorRgb8(30, 110, 200));
  return Uint8List.fromList(img.encodeJpg(image, quality: 75));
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

Directory _resolveLibDirectory() {
  final localLib = Directory('lib');
  if (localLib.existsSync()) return localLib;
  return Directory('app/lib');
}

/// Extracts balanced-parenthesis argument blocks starting after [pattern] in [source].
List<String> _extractBalancedCallArgs(String source, RegExp pattern) {
  final results = <String>[];
  for (final match in pattern.allMatches(source)) {
    final openParenIndex = match.end - 1;
    var depth = 0;
    var inSingleQuote = false;
    var inDoubleQuote = false;
    var escaped = false;
    var endIndex = -1;

    for (var i = openParenIndex; i < source.length; i++) {
      final ch = source[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        continue;
      }
      if (!inDoubleQuote && ch == "'") {
        inSingleQuote = !inSingleQuote;
        continue;
      }
      if (!inSingleQuote && ch == '"') {
        inDoubleQuote = !inDoubleQuote;
        continue;
      }
      if (inSingleQuote || inDoubleQuote) continue;

      if (ch == '(') {
        depth++;
      } else if (ch == ')') {
        depth--;
        if (depth == 0) {
          endIndex = i;
          break;
        }
      }
    }

    if (endIndex > openParenIndex) {
      results.add(source.substring(openParenIndex + 1, endIndex));
    }
  }
  return results;
}

/// Audits the live widget + semantics tree of the currently rendered screen/sheet
/// for screen reader invariants so future UI additions cannot silently regress.
Future<void> expectPassesScreenReaderTreeAudit(
  WidgetTester tester, {
  required String screenName,
}) async {
  // 1. Every interactive tap target must have a non-empty semantic label.
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

  // 2. Every rendered Image widget must either be decorative (excludeFromSemantics)
  //    or supply an explicit semanticLabel.
  for (final imageWidget in tester.widgetList<Image>(find.byType(Image))) {
    final hasLabel =
        imageWidget.semanticLabel != null && imageWidget.semanticLabel!.trim().isNotEmpty;
    expect(
      imageWidget.excludeFromSemantics || hasLabel,
      isTrue,
      reason:
          '$screenName renders an Image without excludeFromSemantics: true or semanticLabel',
    );
  }

  // 3. Every rendered QrImageView must expose isImage == true and 'QR code for ...'.
  for (final qrElement in find.byType(QrImageView).evaluate()) {
    final qrSemantics = tester.getSemantics(find.byWidget(qrElement.widget));
    expect(
      qrSemantics.getSemanticsData().flagsCollection.isImage,
      isTrue,
      reason: '$screenName QrImageView must be wrapped in Semantics(image: true)',
    );
    expect(
      qrSemantics.label.startsWith('QR code for '),
      isTrue,
      reason: '$screenName QrImageView must announce "QR code for <url>"',
    );
  }

  // 4. Walk the active semantics tree for nested duplicate toggle targets and raw '×<count>'.
  final rootNode =
      tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (rootNode != null) {
    final rawMultiplyRegex = RegExp(r'×\d+');

    void walk(SemanticsNode node, {required bool hasInteractiveAncestor}) {
      final data = node.getSemanticsData();
      final isTappable = data.hasAction(SemanticsAction.tap);
      final isToggle =
          data.flagsCollection.isChecked != ui.CheckedState.none ||
          data.flagsCollection.isToggled != ui.Tristate.none;

      expect(
        rawMultiplyRegex.hasMatch(data.label) || rawMultiplyRegex.hasMatch(data.tooltip),
        isFalse,
        reason:
            '$screenName exposed raw "×<count>" in semantics ("${data.label}" / "${data.tooltip}")',
      );

      if (hasInteractiveAncestor && isTappable && isToggle) {
        fail(
          '$screenName has a nested focusable toggle inside an already-tappable SemanticsNode ("${data.label}"). '
          'Use MergeSemantics + ExcludeFocus(child: IgnorePointer(...)).',
        );
      }

      node.visitChildren((child) {
        walk(
          child,
          hasInteractiveAncestor: hasInteractiveAncestor || isTappable,
        );
        return true;
      });
    }

    walk(rootNode, hasInteractiveAncestor: false);
  }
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

    await testDb.into(testDb.teams).insert(
      const TeamsCompanion(
        sku: Value('RE-V5RC-26-4487'),
        teamNumber: Value('1114A'),
        teamName: Value('Simbotics'),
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
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        createdAt: Value(nowMs),
        updatedAt: Value(nowMs),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-2'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 12'),
        severity: const Value('minor'),
        notes: const Value('Repeated minor'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        createdAt: Value(nowMs + 1000),
        updatedAt: Value(nowMs + 1000),
      ),
    );
    await testDb.into(testDb.incidentNotes).insert(
      IncidentNotesCompanion(
        id: const Value('note-3'),
        sku: const Value('RE-V5RC-26-4487'),
        teamNumber: const Value('1114A'),
        matchId: const Value('Q 12'),
        severity: const Value('minor'),
        notes: const Value('Second minor'),
        refereeName: const Value('Head Referee Jane'),
        deviceId: const Value('test-device-uuid'),
        ruleCodesJson: Value(jsonEncode(['<SG1>'])),
        createdAt: Value(nowMs + 2000),
        updatedAt: Value(nowMs + 2000),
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
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  // ===========================================================================
  // 1. STATIC CODEBASE GUARDRAILS (ENSURE FUTURE DEVELOPMENTS FOLLOW RULES)
  // ===========================================================================
  group('Codebase Screen Reader Guardrails (app/lib)', () {
    test('All Image constructors specify excludeFromSemantics: true or semanticLabel', () {
      final libDir = _resolveLibDirectory();
      final imageCallPattern = RegExp(r'\bImage\.(?:asset|memory|network)\s*\(');
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        final calls = _extractBalancedCallArgs(content, imageCallPattern);
        for (final args in calls) {
          final hasExclude = RegExp(r'\bexcludeFromSemantics\s*:\s*true\b').hasMatch(args);
          final hasLabel = RegExp(r'\bsemanticLabel\s*:').hasMatch(args);
          if (!hasExclude && !hasLabel) {
            violations.add(entity.path);
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Every Image.asset/memory/network in app/lib must set excludeFromSemantics: true or semanticLabel. Violations: $violations',
      );
    });

    test('All QrImageView widgets are wrapped in Semantics(image: true)', () {
      final libDir = _resolveLibDirectory();
      final qrPattern = RegExp(r'\bQrImageView\s*\(');
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.replaceAll('\\', '/').endsWith('/core/widgets/qr_image_view.dart')) {
          continue;
        }
        final content = entity.readAsStringSync();
        for (final match in qrPattern.allMatches(content)) {
          final lookbackStart = (match.start - 400).clamp(0, match.start);
          final prefix = content.substring(lookbackStart, match.start);
          final hasSemanticsImage =
              prefix.contains('Semantics(') && RegExp(r'\bimage\s*:\s*true\b').hasMatch(prefix);
          if (!hasSemanticsImage) {
            violations.add(entity.path);
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Every QrImageView in app/lib must be wrapped in Semantics(image: true, label: ...). Violations: $violations',
      );
    });

    test('All IconButton widgets define a tooltip', () {
      final libDir = _resolveLibDirectory();
      final iconBtnPattern = RegExp(r'\bIconButton\s*\(');
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        final calls = _extractBalancedCallArgs(content, iconBtnPattern);
        for (final args in calls) {
          if (!RegExp(r'\btooltip\s*:').hasMatch(args)) {
            violations.add(entity.path);
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Every IconButton in app/lib must provide a localized tooltip. Violations: $violations',
      );
    });
  });

  // ===========================================================================
  // 2. TARGETED FEATURE SEMANTICS TESTS (ISSUE #170 + POST-NOV-8 WIDGETS)
  // ===========================================================================
  group('Issue #170 & Newer Widgets Screen Reader Semantics', () {
    testWidgets('MatchScheduleScreen cards & violation pills announce spoken summaries without ×', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          buildTestableScreen(child: const MatchScheduleScreen()),
        );
        await tester.pumpAndSettle();

        final matchInkWell = find.ancestor(
          of: find.text('Q 12'),
          matching: find.byType(InkWell),
        ).first;
        final cardSem = tester.getSemantics(matchInkWell);
        expect(cardSem.getSemanticsData().flagsCollection.isButton, isTrue);
        expect(cardSem.label, contains('Match Q 12'));
        expect(cardSem.label, contains('Field 1'));
        expect(cardSem.label, contains('Red Alliance: 1114A, 2056A.'));
        expect(cardSem.label, contains('Blue Alliance: 148A, 217A.'));
        expect(cardSem.label, contains('Double tap to view team histories or add note.'));

        await tester.tap(find.text('Q 12'));
        await tester.pumpAndSettle();

        final team1114InkWell = find.descendant(
          of: find.byKey(const ValueKey('match_team_1114A')),
          matching: find.byType(InkWell),
        ).first;
        final teamCardSem = tester.getSemantics(team1114InkWell);
        expect(teamCardSem.getSemanticsData().flagsCollection.isButton, isTrue);
        expect(teamCardSem.label, contains('Red Alliance, Team 1114A'));
        expect(teamCardSem.hint, equals('Double tap to view team notes and schedule.'));

        expect(find.bySemanticsLabel('Minor <SG1> (2)'), findsOneWidget);
        expect(find.bySemanticsLabel('Major <SG1> (1)'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'×')), findsNothing);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('TeamListScreen floating rank badges & issue pills expose TTS-friendly semantics', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          buildTestableScreen(child: const TeamListScreen()),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Rank 1st'), findsOneWidget);
        expect(find.bySemanticsLabel('Rank 14th'), findsOneWidget);
        expect(find.bySemanticsLabel('Unranked'), findsOneWidget);

        expect(find.bySemanticsLabel('Major SG1 (1)'), findsOneWidget);
        expect(find.bySemanticsLabel('Minor SG1 (2)'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'×|\d+x')), findsNothing);

        await expectPassesScreenReaderTreeAudit(tester, screenName: 'TeamListScreen');
      } finally {
        handle.dispose();
      }
    });

    testWidgets('RegionPickerSheet (multi-select) and DivisionPickerSheet expose 1 tappable semantics node per row', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          buildTestableScreen(
            child: Scaffold(
              body: RegionPickerSheet(
                selectedRegions: const {'United States', 'Canada'},
                onRegionsApplied: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'United States');
        await tester.pumpAndSettle();

        final usaTile = find.widgetWithText(ListTile, 'United States');
        expect(usaTile, findsOneWidget);
        final usaSem = tester.getSemantics(usaTile);
        expect(
          usaSem.getSemanticsData().flagsCollection.isChecked,
          equals(ui.CheckedState.isTrue),
        );
        final usaTappableNodes = <SemanticsNode>[];
        void collectTappable(SemanticsNode node, List<SemanticsNode> out) {
          if (node.getSemanticsData().hasAction(SemanticsAction.tap)) {
            out.add(node);
          }
          node.visitChildren((c) {
            collectTappable(c, out);
            return true;
          });
        }
        final usaMerged = find.ancestor(
          of: usaTile,
          matching: find.byType(MergeSemantics),
        ).first;
        final usaRoot = tester.element(usaMerged).renderObject?.debugSemantics;
        expect(usaRoot, isNotNull);
        collectTappable(usaRoot!, usaTappableNodes);
        expect(usaTappableNodes.length, equals(1));

        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'RegionPickerSheet (multi-select)',
        );

        final usConfig = getRegionDivisionConfig('United States')!;
        await tester.pumpWidget(
          buildTestableScreen(
            child: Scaffold(
              body: DivisionPickerSheet(
                config: usConfig,
                selectedDivisions: const {'Texas'},
                onDivisionsApplied: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'Texas');
        await tester.pumpAndSettle();

        final texasTile = find.widgetWithText(ListTile, 'Texas');
        expect(texasTile, findsOneWidget);
        final texasSem = tester.getSemantics(texasTile);
        expect(
          texasSem.getSemanticsData().flagsCollection.isChecked,
          equals(ui.CheckedState.isTrue),
        );
        final texasTappableNodes = <SemanticsNode>[];
        final texasMerged = find.ancestor(
          of: texasTile,
          matching: find.byType(MergeSemantics),
        ).first;
        final texasRoot = tester.element(texasMerged).renderObject?.debugSemantics;
        expect(texasRoot, isNotNull);
        collectTappable(texasRoot!, texasTappableNodes);
        expect(texasTappableNodes.length, equals(1));

        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'DivisionPickerSheet',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('NotePhotoStrip & NotePhotoViewerDialog expose photo labels, tooltips, and live counter', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final jpeg = _createSampleJpeg();
        const noteId = 'photo-a11y-note';
        final note = IncidentNote(
          id: noteId,
          sku: 'RE-V5RC-26-4487',
          teamNumber: '1114A',
          matchId: 'Q 12',
          ruleCodesJson: jsonEncode(['<SG1>']),
          severity: 'minor',
          notes: 'Check photo semantics',
          refereeName: 'Head Referee Jane',
          deviceId: 'test-device-uuid',
          createdAt: nowMs,
          updatedAt: nowMs,
          editHistoryJson: '[]',
          photoIdsJson: jsonEncode(['p-ok', 'p-exp', 'p-pend']),
          reportsJson: '[]',
          forJudges: false,
          isDeleted: false,
          version: 1,
          isSynced: true,
        );
        final fakePhotos = [
          NotePhoto(
            id: 'p-ok',
            noteId: noteId,
            sku: 'RE-V5RC-26-4487',
            mimeType: 'image/jpeg',
            bytes: jpeg,
            sizeBytes: jpeg.lengthInBytes,
            createdAt: nowMs + 1,
            isDeleted: false,
            isSynced: true,
            serverExpired: false,
          ),
          NotePhoto(
            id: 'p-exp',
            noteId: noteId,
            sku: 'RE-V5RC-26-4487',
            mimeType: 'image/jpeg',
            bytes: null,
            sizeBytes: 0,
            createdAt: nowMs + 2,
            isDeleted: false,
            isSynced: true,
            serverExpired: true,
          ),
          NotePhoto(
            id: 'p-pend',
            noteId: noteId,
            sku: 'RE-V5RC-26-4487',
            mimeType: 'image/jpeg',
            bytes: null,
            sizeBytes: 0,
            createdAt: nowMs + 3,
            isDeleted: false,
            isSynced: true,
            serverExpired: false,
          ),
        ];

        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              notePhotosProvider(noteId).overrideWith((ref) => Stream.value(fakePhotos)),
            ],
            child: Scaffold(body: NotePhotoStrip(note: note)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Photo 1 of 3. Double tap to view.'), findsOneWidget);
        expect(find.bySemanticsLabel('Photo 2 of 3, expired'), findsOneWidget);
        expect(find.bySemanticsLabel('Photo 3 of 3, tap to load'), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'NotePhotoStrip');

        await tester.pumpWidget(
          buildTestableScreen(
            child: NotePhotoViewerDialog(
              photos: [jpeg, jpeg],
              initialIndex: 0,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final counterFinder = find.text('Photo 1 of 2');
        expect(counterFinder, findsOneWidget);
        expect(
          tester.getSemantics(counterFinder).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );
        expect(find.byTooltip('Next photo'), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'NotePhotoViewerDialog');
      } finally {
        handle.dispose();
      }
    });

    testWidgets('NoteEditHistorySheet field diffs announce spoken changed-from-to summary without arrow', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final editedNote = IncidentNote(
          id: 'edited-note-a11y',
          sku: 'RE-V5RC-26-4487',
          teamNumber: '1114A',
          matchId: 'Q 12',
          ruleCodesJson: jsonEncode(['<SG1>']),
          severity: 'major',
          notes: 'Updated notes',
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
                forJudges: NoteValueChange(from: false, to: true),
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
            child: Scaffold(body: NoteEditHistorySheet(note: editedNote)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Note Type: changed from Minor to Major'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('For Judges: changed from No to Yes'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp(r'→')), findsNothing);
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'NoteEditHistorySheet');
      } finally {
        handle.dispose();
      }
    });

    testWidgets('SettingsScreen connection status and sync error announce via liveRegion', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final state = SyncSettingsState(
          currentSku: 'RE-V5RC-26-4487',
          refereeName: 'Head Referee Jane',
          deviceId: 'test-device-uuid',
          serverUrl: 'https://test.roboref.app',
          connectionStatus: ServerConnectionStatus.connectedCloud,
          lastConnectionMessage: 'Connected to Cloud Server (42 ms)',
          lastConnectionSuccess: true,
          lastError: 'Sync timed out',
          serverVersion: '1.0.0',
        );
        const sharedState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.admin,
          adminRefereeName: 'Head Referee Jane',
        );

        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              syncSettingsProvider.overrideWith(() => _FakeSyncSettingsNotifier(state)),
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedState)),
            ],
            child: const SettingsScreen(
              showAppBar: true,
              isEventManagePage: true,
              eventSku: 'RE-V5RC-26-4487',
              overrideVersion: '2026.12.10+336',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final connMsg = find.text('Connected to Cloud Server (42 ms)');
        await tester.scrollUntilVisible(
          connMsg,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(connMsg, findsOneWidget);
        expect(
          tester.getSemantics(connMsg).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );

        final syncErr = find.text('Error: Sync timed out');
        await tester.scrollUntilVisible(
          syncErr,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(syncErr, findsOneWidget);
        expect(
          tester.getSemantics(syncErr).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );

        await expectPassesScreenReaderTreeAudit(tester, screenName: 'SettingsScreen');
      } finally {
        handle.dispose();
      }
    });

    testWidgets('SheetDragHandle excludes decorative container from semantics', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SheetDragHandle(),
                  Text('Sheet Title'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final handleFinder = find.byType(SheetDragHandle);
        expect(handleFinder, findsOneWidget);
        final exclude = find.descendant(
          of: handleFinder,
          matching: find.byType(ExcludeSemantics),
        );
        expect(exclude, findsOneWidget);
        expect(tester.widget<ExcludeSemantics>(exclude).excluding, isTrue);
      } finally {
        handle.dispose();
      }
    });
  });

  // ===========================================================================
  // 3. LIVE SEMANTICS TREE AUDIT ACROSS ALL PRIMARY SCREENS & MODAL SHEETS
  // ===========================================================================
  group('Screen Reader Tree Audit Across All Screens & Sheets', () {
    testWidgets('All primary screens and modal sheets pass screen reader tree invariants', (tester) async {
      final handle = tester.ensureSemantics();
      try {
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

        // 1. HomeScreen
        await tester.pumpWidget(buildTestableScreen(child: const HomeScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'HomeScreen');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(Duration.zero);

        // 2. EventSelectionScreen
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const EventSelectionScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventSelectionScreen');

        // 3. EventDateRangePickerSheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            child: Scaffold(
              body: EventDateRangePickerSheet(
                initialStartDate: DateTime(2026, 10, 24),
                onApplied: (_, __) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventDateRangePickerSheet');

        // 4. MatchScheduleScreen + Match Details Sheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const MatchScheduleScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'MatchScheduleScreen');
        await tester.tap(find.text('Q 12'));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'MatchDetailsSheet');
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('match_team_1114A')),
            matching: find.text('1114A'),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'TeamDetailsSheet (from MatchDetailsSheet)',
        );

        // 5. TeamListScreen + Team History Sheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const TeamListScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'TeamListScreen');
        await tester.tap(find.text('1114A'));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'TeamHistorySheet');
        await tester.tap(find.text('Schedule'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('Match Q 12')), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'TeamDetailsSheet (Schedule)');

        // 6. IncidentLoggerScreen + AddIncidentSheet + RuleSelectionSheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const IncidentLoggerScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'IncidentLoggerScreen');
        await tester.tap(find.text('Add Note'));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'AddIncidentSheet');
        final minorSegment = find.text('Minor');
        await tester.ensureVisible(minorSegment);
        await tester.tap(minorSegment);
        await tester.pumpAndSettle();
        final saveNoteBtn = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveNoteBtn);
        await tester.tap(saveNoteBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rule_validation_error')), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'AddIncidentSheet (Rule Required Validation)');
        final judgeToggle = find.byKey(const ValueKey('for_judges_toggle'));
        await tester.ensureVisible(judgeToggle);
        await tester.tap(judgeToggle);
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'AddIncidentSheet (For Judges On)');
        final showMoreRules = find.widgetWithText(OutlinedButton, 'Show More Rules');
        await tester.ensureVisible(showMoreRules);
        await tester.tap(showMoreRules);
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'RuleSelectionSheet');

        // 7. RulesScreen + Rule Details Sheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const RulesScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'RulesScreen');
        await tester.tap(find.text('<SG1>'));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'RuleDetailsSheet');

        // 8. ShareScreen & EventShareSheet
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const ShareScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'ShareScreen');

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedAdminState)),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventShareSheet');

        // 8b. EventShareSheet (Member with Hide button) & UserReportsScreen
        final sharedMemberState = EventShareState(
          sku: 'RE-V5RC-26-4487',
          isShared: true,
          shareId: 'ABC123',
          role: ShareRole.member,
          adminDeviceId: 'dev-host',
          adminRefereeName: 'Head Referee Jane',
          participants: [
            ShareParticipantModel(
              deviceId: 'dev-host',
              refereeName: 'Head Referee Jane',
              role: ShareRole.admin,
              joinedAt: 1000,
            ),
            ShareParticipantModel(
              deviceId: 'test-device-uuid',
              refereeName: 'Member Ref',
              role: ShareRole.member,
              joinedAt: 2000,
            ),
          ],
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedMemberState)),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventShareSheet (Member)');

        await testDb.into(testDb.incidentNotes).insert(
          IncidentNotesCompanion.insert(
            id: 'sr-reported-note',
            sku: 'RE-V5RC-26-4487',
            teamNumber: '1114A',
            matchId: const Value('Q 12'),
            ruleCodesJson: '["SG1"]',
            severity: 'minor',
            notes: 'Reported note for semantics audit',
            refereeName: 'Ref Alice',
            deviceId: 'dev-alice',
            createdAt: nowMs,
            updatedAt: nowMs + 1000,
            reportsJson: Value(
              encodeNoteReports([
                NoteReportEntry(
                  reportedBy: 'Ref Bob',
                  reportedByDeviceId: 'dev-bob',
                  reportedAt: nowMs + 1000,
                ),
              ]),
            ),
          ),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              shareControllerProvider.overrideWith(() => _FakeShareController(sharedAdminState)),
            ],
            child: const Scaffold(body: EventShareSheet(sku: 'RE-V5RC-26-4487')),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventShareSheet (Admin with User Reports)');

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            child: const UserReportsScreen(),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'UserReportsScreen');

        // 9. EventImportSheet, ChangeLogScreen, PrivacyPolicyScreen
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(child: const Scaffold(body: EventImportSheet())),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'EventImportSheet');

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(buildTestableScreen(child: const ChangeLogScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'ChangeLogScreen');

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(child: const PrivacyPolicyScreen()));
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(tester, screenName: 'PrivacyPolicyScreen');

        // 10. Escalation recommendation badge & banner semantics
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            child: const Scaffold(
              body: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EscalationRecommendationBadge(
                    status: TeamEscalationStatus(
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
                  ),
                  EscalationRecommendationBadge(
                    status: TeamEscalationStatus(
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
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final recNode = tester.getSemantics(
          find.byType(EscalationRecommendationBadge).at(0),
        );
        expect(
          recNode.label,
          'Escalation recommendation for SG10: 3 of 3 minor violations. Consider escalating to a Major Violation.',
        );
        expect(recNode.label, isNot(contains('/')));
        final appNode = tester.getSemantics(
          find.byType(EscalationRecommendationBadge).at(1),
        );
        expect(
          appNode.label,
          'Approaching escalation recommendation for SG8: 2 of 3 minor violations. One more minor violation reaches the recommendation.',
        );
        expect(appNode.label, isNot(contains('/')));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('AddIncidentSheet escalation recommendation banner uses liveRegion and SettingsScreen Escalate to DQ passes audit', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        for (var i = 0; i < 2; i++) {
          await testDb.into(testDb.incidentNotes).insert(
            IncidentNotesCompanion.insert(
              id: 'sr-esc-minor-$i',
              sku: 'RE-V5RC-26-4487',
              teamNumber: '7777A',
              matchId: Value('Q ${i + 1}'),
              ruleCodesJson: '["SG1"]',
              severity: 'minor',
              notes: 'Minor $i',
              refereeName: 'Ref Alice',
              deviceId: 'dev-alice',
              createdAt: nowMs + i,
              updatedAt: nowMs + i,
            ),
          );
        }

        await tester.pumpWidget(
          buildTestableScreen(
            child: const Scaffold(
              body: AddIncidentSheet(initialTeam: '7777A'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Minor'));
        await tester.tap(find.textContaining('<SG1>').first);
        await tester.pumpAndSettle();

        final bannerFinder = find.byKey(const ValueKey('add_incident_escalation_banner'));
        expect(bannerFinder, findsOneWidget);
        final bannerSemantics = tester.widget<Semantics>(
          find.descendant(
            of: bannerFinder,
            matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
          ).first,
        );
        expect(bannerSemantics.properties.liveRegion, isTrue);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'AddIncidentSheet (Escalation Banner)',
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(
            extraOverrides: [
              shareControllerProvider.overrideWith(
                () => _FakeShareController(
                  const EventShareState(
                    sku: 'RE-V5RC-26-4487',
                    isShared: true,
                    shareId: 'ABC123',
                    role: ShareRole.member,
                    adminRefereeName: 'Head Referee Jane',
                    escalateToDqThreshold: 4,
                  ),
                ),
              ),
            ],
            child: const SettingsScreen(
              showAppBar: true,
              isEventManagePage: true,
              eventSku: 'RE-V5RC-26-4487',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'SettingsScreen (Escalate to DQ Read-Only Member)',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('AddIncidentSheet multiple violation warning dialog passes screen reader audit', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await testDb.into(testDb.incidentNotes).insert(
          IncidentNotesCompanion.insert(
            id: 'sr-multi-violation-1',
            sku: 'RE-V5RC-26-4487',
            teamNumber: '2056A',
            matchId: const Value('Q 12'),
            ruleCodesJson: '["SG1"]',
            severity: 'minor',
            notes: 'Prior minor',
            refereeName: 'Ref Alice',
            deviceId: 'dev-alice',
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );

        await tester.pumpWidget(
          buildTestableScreen(
            child: const Scaffold(
              body: AddIncidentSheet(initialTeam: '2056A', initialMatch: 'Q 12'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Major'));
        await tester.tap(find.textContaining('<SG1>').first);
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('multiple_violation_warning_dialog')), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'AddIncidentSheet (Multiple Violation Warning Dialog)',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('AddIncidentSheet team-not-in-match warning dialog passes screen reader audit', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          buildTestableScreen(
            child: const Scaffold(
              body: AddIncidentSheet(
                initialTeam: '9999Z',
                initialMatch: 'Q 12',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const ValueKey('save_note_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('team_match_mismatch_warning_dialog')), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'AddIncidentSheet (Team Not in Match Warning Dialog)',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('LocalServerPickerScreen passes screen reader audit and announces custom URL validation error via liveRegion', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          buildTestableScreen(
            child: LocalServerPickerScreen(
              initialServerUrl: kLocalSyncServerUrl,
              onServerSelected: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('server_picker_option_custom')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('server_picker_continue_button')));
        await tester.pumpAndSettle();

        final errorFinder = find.text('Please enter a valid server URL');
        expect(errorFinder, findsOneWidget);
        expect(
          tester.getSemantics(errorFinder).getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );

        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'LocalServerPickerScreen',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
      'SettingsScreen Acceptable Use Agreement tile and read-only dialog pass screen reader audit',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            buildTestableScreen(
              child: const SettingsScreen(
                showAppBar: true,
                overrideIsWeb: false,
                overrideVersion: '2026.12.29+400',
              ),
            ),
          );
          await tester.pumpAndSettle();

          final tile = find.byKey(const ValueKey('settings_acceptable_use_tile'));
          await tester.scrollUntilVisible(
            tile,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tile, findsOneWidget);

          await expectPassesScreenReaderTreeAudit(
            tester,
            screenName: 'SettingsScreen (Acceptable Use tile)',
          );

          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('acceptable_use_agreement_dialog')), findsOneWidget);

          await expectPassesScreenReaderTreeAudit(
            tester,
            screenName: 'Acceptable Use Agreement Dialog (Read-Only)',
          );
        } finally {
          handle.dispose();
        }
      },
      variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}),
    );

    testWidgets('EventWorkspaceScreen passes screen reader audit across compact, collapsed rail, and extended rail layouts', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        tester.view.devicePixelRatio = 1.0;

        // Compact phone (< 600dp)
        tester.view.physicalSize = const Size(400, 800);
        await tester.pumpWidget(
          buildTestableScreen(child: const EventWorkspaceScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NavigationBar), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'EventWorkspaceScreen (Compact NavigationBar)',
        );

        // Tablet / foldable collapsed rail (600-1199dp)
        tester.view.physicalSize = const Size(800, 800);
        await tester.pumpAndSettle();
        expect(find.byType(NavigationRail), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'EventWorkspaceScreen (Collapsed NavigationRail 800dp)',
        );

        // Desktop extended rail (>= 1200dp)
        tester.view.physicalSize = const Size(1280, 800);
        await tester.pumpAndSettle();
        final railExpanded = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(railExpanded.extended, isTrue);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'EventWorkspaceScreen (Extended NavigationRail 1280dp)',
        );

        // Collapse extended rail via toggle button
        await tester.tap(find.byKey(const ValueKey('workspace_rail_toggle_button')));
        await tester.pumpAndSettle();
        final railCollapsed = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(railCollapsed.extended, isFalse);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'EventWorkspaceScreen (Toggled Collapsed NavigationRail 1280dp)',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('Master-detail 2-pane Matches, Teams, and Rules pass screen reader audit at 1280x800', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);

        // 1. MatchScheduleScreen 2-pane + inline drill-down
        await tester.pumpWidget(
          buildTestableScreen(child: const MatchScheduleScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
        final selectedMatchInkWell = find.ancestor(
          of: find.text('Q 12'),
          matching: find.byType(InkWell),
        ).first;
        expect(
          tester.getSemantics(selectedMatchInkWell).getSemanticsData().flagsCollection.isSelected,
          equals(ui.Tristate.isTrue),
        );
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'MatchScheduleScreen (2-pane)',
        );

        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('master_detail_detail_pane')),
            matching: find.byKey(const ValueKey('match_team_1114A')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('detail_pane_back_button')), findsOneWidget);
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'MatchScheduleScreen (2-pane Team Drill-Down)',
        );

        // 2. TeamListScreen 2-pane (217A sorts before 1114A naturally)
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(child: const TeamListScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
        final selectedTeamCard = find.byKey(const ValueKey('team_card_217A'));
        expect(
          tester.getSemantics(selectedTeamCard).getSemanticsData().flagsCollection.isSelected,
          equals(ui.Tristate.isTrue),
        );
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'TeamListScreen (2-pane)',
        );

        // 3. RulesScreen 2-pane
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(
          buildTestableScreen(child: const RulesScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('master_detail_row')), findsOneWidget);
        final selectedRuleCard = find.byKey(const ValueKey('rule_card_SG1'));
        expect(
          tester.getSemantics(selectedRuleCard).getSemanticsData().flagsCollection.isSelected,
          equals(ui.Tristate.isTrue),
        );
        await expectPassesScreenReaderTreeAudit(
          tester,
          screenName: 'RulesScreen (2-pane)',
        );
      } finally {
        handle.dispose();
      }
    });
  });
}
