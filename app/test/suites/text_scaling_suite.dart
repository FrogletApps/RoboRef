import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/home/screens/home_screen.dart';
import 'package:roboref/features/home/screens/share_screen.dart';
import 'package:roboref/features/incidents/screens/incident_logger_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase testDb;
  late SharedPreferences prefs;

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
  });

  tearDown(() async {
    await testDb.close();
  });

  Widget buildTestableScreen({
    required Widget child,
    ThemeData? theme,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(testDb),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.lightTheme,
        builder: (context, widget) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: widget!,
          );
        },
        home: child,
      ),
    );
  }

  void configureViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('HomeScreen text scaling & reflow', () {
    testWidgets('brand title uses Text.rich inside AppBar, scales with textScaler, and renders without overflow at 200% with events', (tester) async {
      configureViewport(tester, const Size(390, 844));
      final nowMs = DateTime(2026, 10, 24, 10, 30).millisecondsSinceEpoch;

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

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: TextScaler.noScaling,
          child: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.byWidgetPredicate(
        (w) => w is Text && w.textSpan != null && w.textSpan!.toPlainText() == 'RoboRef.app',
      );
      final unscaledTitleHeight = tester.getSize(titleFinder).height;
      // Text.rich wraps an internal RichText whose Text widget has textSpan != null
      final textWidget = tester.widget<Text>(titleFinder);
      expect(textWidget.textSpan, isNotNull);

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(2.0),
          child: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final scaledTitleHeight = tester.getSize(titleFinder).height;
      expect(scaledTitleHeight, greaterThan(unscaledTitleHeight * 1.2));

      // Brand title should live inside the shared AppBar without overflow
      final appBarFinder = find.ancestor(
        of: titleFinder,
        matching: find.byType(AppBar),
      );
      expect(appBarFinder, findsOneWidget);
    });

    testWidgets('empty welcome card renders without overflow at 200% text scale', (tester) async {
      configureViewport(tester, const Size(390, 844));

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(2.0),
          child: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Welcome to RoboRef!'), findsOneWidget);
    });
  });

  group('ShareScreen text scaling & reflow', () {
    testWidgets('brand title uses Text.rich, scales at 200%, and renders without overflow at 390dp and 360dp', (tester) async {
      configureViewport(tester, const Size(390, 844));

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: TextScaler.noScaling,
          child: const ShareScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.textSpan != null && w.textSpan!.toPlainText() == 'RoboRef.app',
        ),
        findsOneWidget,
      );
      final titleFinder = find.textContaining('RoboRef', findRichText: true).first;
      final unscaledHeight = tester.getSize(titleFinder).height;

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(2.0),
          child: const ShareScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final scaledHeight = tester.getSize(titleFinder).height;
      expect(scaledHeight, greaterThan(unscaledHeight * 1.4));

      // Also verify 360x800 narrow viewport at 200% text scale
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('AddIncidentSheet responsive Note Type selector', () {
    testWidgets('uses SegmentedButton at normal width/scale and at boundary (380dp, 1.2x)', (tester) async {
      configureViewport(tester, const Size(420, 844));

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: TextScaler.noScaling,
          child: const Scaffold(body: AddIncidentSheet()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<String>), findsOneWidget);
      expect(find.byKey(const ValueKey('note_type_choice_chips')), findsNothing);
      expect(tester.takeException(), isNull);

      // Boundary: exactly 380dp width and 1.2x scale stays on SegmentedButton
      tester.view.physicalSize = const Size(380, 844);
      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(1.2),
          child: const Scaffold(body: AddIncidentSheet()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<String>), findsOneWidget);
      expect(find.byKey(const ValueKey('note_type_choice_chips')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('switches to Wrap of ChoiceChips when textScale > 1.2 (1.3x and 2.0x) without overflow', (tester) async {
      configureViewport(tester, const Size(390, 844));

      for (final scale in [1.3, 2.0]) {
        await tester.pumpWidget(
          buildTestableScreen(
            textScaler: TextScaler.linear(scale),
            child: const Scaffold(body: AddIncidentSheet()),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SegmentedButton<String>), findsNothing);
        final wrapFinder = find.byKey(const ValueKey('note_type_choice_chips'));
        expect(wrapFinder, findsOneWidget);
        expect(
          find.descendant(of: wrapFinder, matching: find.byType(ChoiceChip)),
          findsNWidgets(5),
        );
        // Must not squeeze labels via FittedBox
        expect(
          find.descendant(of: wrapFinder, matching: find.byType(FittedBox)),
          findsNothing,
        );
      }
    });

    testWidgets('switches to Wrap of ChoiceChips when screen width < 380dp at 1.0x scale', (tester) async {
      configureViewport(tester, const Size(360, 800));

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: TextScaler.noScaling,
          child: const Scaffold(body: AddIncidentSheet()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SegmentedButton<String>), findsNothing);
      final wrapFinder = find.byKey(const ValueKey('note_type_choice_chips'));
      expect(wrapFinder, findsOneWidget);
      expect(
        find.descendant(of: wrapFinder, matching: find.byType(ChoiceChip)),
        findsNWidgets(5),
      );
    });

    testWidgets('tapping ChoiceChips selects severity, keeps selected chip active, and persists to DB', (tester) async {
      configureViewport(tester, const Size(360, 800));

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(1.5),
          child: const Scaffold(body: AddIncidentSheet(initialTeam: '1114A')),
        ),
      );
      await tester.pumpAndSettle();

      final wrapFinder = find.byKey(const ValueKey('note_type_choice_chips'));
      expect(wrapFinder, findsOneWidget);

      // Default is General
      expect(
        tester.widget<ChoiceChip>(
          find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'General')),
        ).selected,
        isTrue,
      );

      // Tapping already-selected General chip keeps it selected
      await tester.tap(find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'General')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChoiceChip>(
          find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'General')),
        ).selected,
        isTrue,
      );

      // Select Major
      final majorChip = find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'Major'));
      await tester.ensureVisible(majorChip);
      await tester.tap(majorChip);
      await tester.pumpAndSettle();

      expect(
        tester.widget<ChoiceChip>(majorChip).selected,
        isTrue,
      );
      expect(
        tester.widget<ChoiceChip>(
          find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'General')),
        ).selected,
        isFalse,
      );

      // Select a rule violation (required for Major/Minor notes)
      final firstRuleChip = find.byType(FilterChip).first;
      await tester.ensureVisible(firstRuleChip);
      await tester.tap(firstRuleChip);
      await tester.pumpAndSettle();

      // Save note and verify severity persisted to Drift DB
      final saveBtn = find.byKey(const ValueKey('save_note_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      final notes = await testDb.select(testDb.incidentNotes).get();
      expect(notes.length, 1);
      expect(notes.first.teamNumber, '1114A');
      expect(notes.first.severity, 'major');
      expect((jsonDecode(notes.first.ruleCodesJson) as List), isNotEmpty);
    });

    testWidgets('editing an existing note pre-selects its severity ChoiceChip', (tester) async {
      configureViewport(tester, const Size(360, 800));
      final nowMs = DateTime(2026, 10, 24, 10, 30).millisecondsSinceEpoch;

      final existingNote = IncidentNote(
        id: 'existing-1',
        sku: 'RE-V5RC-26-4487',
        teamNumber: '2056A',
        matchId: 'Q12',
        ruleCodesJson: '[]',
        severity: 'inspection',
        notes: 'Inspection follow-up',
        refereeName: 'Head Referee Jane',
        deviceId: 'test-device-uuid',
        createdAt: nowMs,
        updatedAt: nowMs,
        editHistoryJson: '[]',
        photoIdsJson: '[]',
        reportsJson: '[]',
        forJudges: false,
        isDeleted: false,
        version: 1,
        isSynced: true,
      );

      await tester.pumpWidget(
        buildTestableScreen(
          textScaler: const TextScaler.linear(1.5),
          child: Scaffold(body: AddIncidentSheet(existingNote: existingNote)),
        ),
      );
      await tester.pumpAndSettle();

      final wrapFinder = find.byKey(const ValueKey('note_type_choice_chips'));
      final inspectionChip = tester.widget<ChoiceChip>(
        find.descendant(of: wrapFinder, matching: find.widgetWithText(ChoiceChip, 'Inspection')),
      );
      expect(inspectionChip.selected, isTrue);
    });

    for (final entry in {
      'Light Theme': AppTheme.lightTheme,
      'Dark Theme': AppTheme.darkTheme,
    }.entries) {
      testWidgets('ChoiceChip Note Type selector meets accessibility guidelines (${entry.key})', (tester) async {
        configureViewport(tester, const Size(360, 800));
        final SemanticsHandle handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            buildTestableScreen(
              theme: entry.value,
              textScaler: const TextScaler.linear(1.5),
              child: const Scaffold(body: AddIncidentSheet()),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          handle.dispose();
        }
      });
    }
  });
}
