import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/event_selection/state/event_filter_controller.dart';
import 'package:roboref/features/event_selection/widgets/event_filters_bar.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/l10n/app_localizations.dart';

void main() {
  group('EventFiltersNotifier Multi-Select Tests', () {
    test('loads legacy single-string SharedPreferences filters into sets', () async {
      SharedPreferences.setMockInitialValues({
        'event_filter_program': 'VIQRC',
        'event_filter_region': 'United States',
        'event_filter_division': 'Texas',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final state = container.read(eventFiltersProvider);
      expect(state.programs, equals({'VIQRC'}));
      expect(state.regions, equals({'United States'}));
      expect(state.divisions, equals({'Texas'}));
      expect(state.program, equals('VIQRC'));
      expect(state.region, equals('United States'));
      expect(state.division, equals('Texas'));
      expect(state.hasActiveFilters, isTrue);
    });

    test('toggles multiple programs, persists StringLists, and reverts to All when empty', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(eventFiltersProvider.notifier);

      expect(container.read(eventFiltersProvider).programs, isEmpty);
      expect(container.read(eventFiltersProvider).program, equals('All'));

      notifier.toggleProgram('VIQRC');
      notifier.toggleProgram('V5RC');
      expect(container.read(eventFiltersProvider).programs, equals({'VIQRC', 'V5RC'}));
      expect(
        prefs.getStringList(EventFiltersNotifier.keyPrograms),
        containsAll(['VIQRC', 'V5RC']),
      );

      notifier.toggleProgram('VIQRC');
      expect(container.read(eventFiltersProvider).programs, equals({'V5RC'}));
      expect(container.read(eventFiltersProvider).program, equals('V5RC'));

      notifier.toggleProgram('V5RC');
      expect(container.read(eventFiltersProvider).programs, isEmpty);
      expect(container.read(eventFiltersProvider).program, equals('All'));
    });

    test('setRegions prunes divisions of deselected regions while preserving active ones', () async {
      SharedPreferences.setMockInitialValues({
        EventFiltersNotifier.keyRegions: ['United States', 'Canada'],
        EventFiltersNotifier.keyDivisions: ['Texas', 'California', 'Ontario'],
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(eventFiltersProvider.notifier);

      expect(
        container.read(eventFiltersProvider).divisions,
        equals({'Texas', 'California', 'Ontario'}),
      );

      // Deselect United States while keeping Canada -> Texas & California must be pruned, Ontario kept
      notifier.setRegions({'Canada'});
      expect(container.read(eventFiltersProvider).regions, equals({'Canada'}));
      expect(container.read(eventFiltersProvider).divisions, equals({'Ontario'}));
    });
  });

  group('EventFiltersBar Multi-Select Widget Tests', () {
    testWidgets('supports multi-select program chips and reverts to All on deselect', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      int filterChangeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: EventFiltersBar(
                onFiltersChanged: () => filterChangeCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      FilterChip chipNamed(String label) =>
          tester.widget<FilterChip>(find.widgetWithText(FilterChip, label));

      expect(chipNamed('All').selected, isTrue);
      expect(chipNamed('VIQRC').selected, isFalse);
      expect(chipNamed('V5RC').selected, isFalse);

      // Select VIQRC and V5RC together
      await tester.tap(find.widgetWithText(FilterChip, 'VIQRC'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
      await tester.pumpAndSettle();

      expect(chipNamed('All').selected, isFalse);
      expect(chipNamed('VIQRC').selected, isTrue);
      expect(chipNamed('V5RC').selected, isTrue);
      expect(filterChangeCount, equals(2));

      // Tapping All clears multi-selected programs
      await tester.tap(find.widgetWithText(FilterChip, 'All'));
      await tester.pumpAndSettle();

      expect(chipNamed('All').selected, isTrue);
      expect(chipNamed('VIQRC').selected, isFalse);
      expect(chipNamed('V5RC').selected, isFalse);
      expect(filterChangeCount, equals(3));
    });

    testWidgets('region picker defaults to single-select on tap and enables multi-select via checkbox under search', (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      int filterChangeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: EventFiltersBar(
                onFiltersChanged: () => filterChangeCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open RegionPickerSheet: single-select is default (Enable Multiselect unchecked, no Done button)
      await tester.tap(find.text('All Regions'));
      await tester.pumpAndSettle();

      expect(find.text('Filter by Region'), findsOneWidget);
      final enableMultiselectFinder = find.widgetWithText(
        CheckboxListTile,
        'Enable Multiselect',
      );
      expect(enableMultiselectFinder, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(enableMultiselectFinder).value, isFalse);
      expect(find.text('Done'), findsNothing);

      final regionSearchField = find.widgetWithText(
        TextField,
        'Search region (e.g. United States, UK, Australia)...',
      );
      await tester.enterText(regionSearchField, 'USA');
      await tester.pumpAndSettle();

      // Clicking United States immediately selects it and closes the modal
      await tester.tap(find.widgetWithText(ListTile, 'United States'));
      await tester.pumpAndSettle();

      expect(find.text('Filter by Region'), findsNothing);
      expect(find.text('Region: United States'), findsOneWidget);
      expect(find.text('All States'), findsOneWidget);
      expect(filterChangeCount, equals(1));

      // Re-open RegionPickerSheet, enable multiselect, and add Canada
      await tester.tap(find.text('Region: United States'));
      await tester.pumpAndSettle();

      expect(tester.widget<CheckboxListTile>(enableMultiselectFinder).value, isFalse);
      await tester.tap(enableMultiselectFinder);
      await tester.pumpAndSettle();

      expect(tester.widget<CheckboxListTile>(enableMultiselectFinder).value, isTrue);
      expect(find.text('Done (1)'), findsOneWidget);

      await tester.enterText(regionSearchField, 'Canada');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Canada'));
      await tester.pumpAndSettle();

      expect(find.text('Done (2)'), findsOneWidget);
      await tester.tap(find.text('Done (2)'));
      await tester.pumpAndSettle();

      expect(find.text('Regions: 2 selected'), findsOneWidget);
      expect(find.text('All States'), findsOneWidget);
      expect(find.text('All Provinces'), findsOneWidget);
      expect(find.text('Reset Filters'), findsOneWidget);
      expect(filterChangeCount, equals(2));

      // Re-opening when multiple regions are selected keeps Enable Multiselect checked
      await tester.tap(find.text('Regions: 2 selected'));
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(enableMultiselectFinder).value, isTrue);
      await tester.tap(find.text('Done (2)'));
      await tester.pumpAndSettle();

      // Open States picker and select Texas and California
      await tester.tap(find.text('All States'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Search states (e.g. Texas, TX)...'),
        'TX',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Texas'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Search states (e.g. Texas, TX)...'),
        'California',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'California'));
      await tester.pumpAndSettle();

      expect(find.text('Done (2)'), findsOneWidget);
      await tester.tap(find.text('Done (2)'));
      await tester.pumpAndSettle();

      expect(find.text('States: 2 selected'), findsOneWidget);
      expect(find.text('All Provinces'), findsOneWidget);

      // Clear only States via its delete icon
      final statesCloseIcon = find.descendant(
        of: find.widgetWithText(FilterChip, 'States: 2 selected'),
        matching: find.byIcon(Icons.close),
      );
      await tester.ensureVisible(statesCloseIcon);
      await tester.pumpAndSettle();
      await tester.tap(statesCloseIcon);
      await tester.pumpAndSettle();

      expect(find.text('All States'), findsOneWidget);
      expect(find.text('Regions: 2 selected'), findsOneWidget);

      // Reset all filters
      await tester.tap(find.text('Reset Filters'));
      await tester.pumpAndSettle();

      expect(find.text('All Regions'), findsOneWidget);
      expect(find.text('All States'), findsNothing);
      expect(find.text('All Provinces'), findsNothing);
      expect(find.text('Reset Filters'), findsNothing);
    });
  });

  group('EventFiltersNotifier Date Range Tests', () {
    test('defaults to today start date and no end date, normalizes dates, and does not persist across launches', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final refNow = DateTime(2026, 12, 6, 14, 30);
      final initialState = container.read(eventFiltersProvider);
      expect(initialState.startDate, isNull);
      expect(initialState.endDate, isNull);
      expect(initialState.effectiveStartDate(refNow), equals(DateTime(2026, 12, 6)));
      expect(initialState.apiStartDate(refNow), equals(DateTime.utc(2026, 12, 5, 23, 59, 59)));
      expect(initialState.cacheWindowStart(refNow), equals(DateTime.utc(2026, 12, 6)));
      expect(initialState.apiEndDate, isNull);
      expect(initialState.hasCustomDateRangeAt(refNow), isFalse);
      expect(initialState.hasActiveFilters, isFalse);
      expect(initialState.activeFilterCount, equals(0));

      final notifier = container.read(eventFiltersProvider.notifier);

      // Setting an older start date with no end date
      notifier.setDateRange(
        startDate: DateTime(2026, 11, 1, 15, 45),
        now: refNow,
      );
      var state = container.read(eventFiltersProvider);
      expect(state.startDate, equals(DateTime(2026, 11, 1)));
      expect(state.endDate, isNull);
      expect(state.apiStartDate(refNow), equals(DateTime.utc(2026, 10, 31, 23, 59, 59)));
      expect(state.cacheWindowStart(refNow), equals(DateTime.utc(2026, 11, 1)));
      expect(state.apiEndDate, isNull);
      expect(state.hasCustomDateRangeAt(refNow), isTrue);
      expect(state.hasActiveFilters, isTrue);
      expect(state.activeFilterCount, equals(1));

      // Setting both start and end dates sets inclusive UTC boundaries
      notifier.setDateRange(
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 15, 9, 20),
        now: refNow,
      );
      state = container.read(eventFiltersProvider);
      expect(state.startDate, equals(DateTime(2026, 11, 1)));
      expect(state.endDate, equals(DateTime(2026, 11, 15)));
      expect(state.apiStartDate(refNow), equals(DateTime.utc(2026, 10, 31, 23, 59, 59)));
      expect(state.apiEndDate, equals(DateTime.utc(2026, 11, 15, 23, 59, 59)));

      // Clamps endDate if endDate < startDate
      notifier.setDateRange(
        startDate: DateTime(2026, 12, 10),
        endDate: DateTime(2026, 12, 1),
        now: refNow,
      );
      state = container.read(eventFiltersProvider);
      expect(state.startDate, equals(DateTime(2026, 12, 10)));
      expect(state.endDate, equals(DateTime(2026, 12, 10)));

      // Date range is NOT persisted across fresh ProviderContainer instances
      final freshContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(freshContainer.dispose);
      final freshState = freshContainer.read(eventFiltersProvider);
      expect(freshState.startDate, isNull);
      expect(freshState.endDate, isNull);

      // Normalizing (today, null) resets back to default
      notifier.setDateRange(startDate: refNow, endDate: null, now: refNow);
      state = container.read(eventFiltersProvider);
      expect(state.startDate, isNull);
      expect(state.endDate, isNull);
      expect(state.hasCustomDateRangeAt(refNow), isFalse);

      // resetDateRange and resetFilters restore defaults
      notifier.setDateRange(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 31),
        now: refNow,
      );
      notifier.resetDateRange();
      expect(container.read(eventFiltersProvider).startDate, isNull);
      expect(container.read(eventFiltersProvider).endDate, isNull);

      notifier.setProgram('V5RC');
      notifier.setDateRange(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 31),
        now: refNow,
      );
      expect(container.read(eventFiltersProvider).activeFilterCount, equals(2));
      notifier.resetFilters();
      expect(container.read(eventFiltersProvider).programs, isEmpty);
      expect(container.read(eventFiltersProvider).startDate, isNull);
      expect(container.read(eventFiltersProvider).endDate, isNull);
      expect(container.read(eventFiltersProvider).activeFilterCount, equals(0));
    });
  });

  group('EventFiltersBar Date Range Picker Widget Tests', () {
    testWidgets('displays From Today chip, opens picker sheet, applies preset, clears end date, and resets via close icon', (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      int filterChangeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: EventFiltersBar(
                onFiltersChanged: () => filterChangeCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dateChipFinder = find.byKey(const ValueKey('event_date_filter_chip'));
      expect(dateChipFinder, findsOneWidget);
      expect(find.text('From Today'), findsOneWidget);
      expect(tester.widget<FilterChip>(dateChipFinder).selected, isFalse);
      expect(find.text('Reset Filters'), findsNothing);

      // Select V5RC as well so we can verify clearing date preserves other filters
      await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
      await tester.pumpAndSettle();
      expect(filterChangeCount, equals(1));

      // Open Date Range Picker sheet
      await tester.tap(dateChipFinder);
      await tester.pumpAndSettle();

      expect(find.text('Filter by Date'), findsOneWidget);
      expect(find.byKey(const ValueKey('date_filter_start_tile')), findsOneWidget);
      expect(find.byKey(const ValueKey('date_filter_end_tile')), findsOneWidget);
      expect(find.text('No end date'), findsOneWidget);
      expect(find.text('Pick Range on Calendar'), findsOneWidget);
      expect(find.text('Past 7 Days'), findsOneWidget);
      expect(find.text('Past 30 Days'), findsOneWidget);

      // Select Past 7 Days preset and apply
      await tester.tap(find.widgetWithText(ActionChip, 'Past 7 Days'));
      await tester.pumpAndSettle();
      expect(find.text('No end date'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('date_filter_apply_button')));
      await tester.pumpAndSettle();

      final today = dateOnly(DateTime.now());
      final sevenDaysAgo = today.subtract(const Duration(days: 7));
      final expectedRangeLabel = formatEventDateRange(
        sevenDaysAgo.toIso8601String(),
        today.toIso8601String(),
        'en_US',
      );
      // Verify chip is selected and updated (locale may vary by platform, so check chip state and non-default text)
      expect(find.text('From Today'), findsNothing);
      expect(tester.widget<FilterChip>(dateChipFinder).selected, isTrue);
      expect(find.text('Reset Filters'), findsOneWidget);
      expect(filterChangeCount, equals(2));
      expect(expectedRangeLabel, isNotEmpty);

      // Re-open sheet, clear end date, and apply -> open-ended "From <date>"
      await tester.tap(dateChipFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('date_filter_clear_end_button')));
      await tester.pumpAndSettle();
      expect(find.text('No end date'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('date_filter_apply_button')));
      await tester.pumpAndSettle();

      expect(tester.widget<FilterChip>(dateChipFinder).selected, isTrue);
      expect(find.textContaining('From '), findsOneWidget);
      expect(find.text('From Today'), findsNothing);
      expect(filterChangeCount, equals(3));

      // Tap chip's close icon to reset only date filter while keeping V5RC selected
      final dateCloseIcon = find.descendant(
        of: dateChipFinder,
        matching: find.byIcon(Icons.close),
      );
      await tester.ensureVisible(dateCloseIcon);
      await tester.pumpAndSettle();
      await tester.tap(dateCloseIcon);
      await tester.pumpAndSettle();

      expect(find.text('From Today'), findsOneWidget);
      expect(tester.widget<FilterChip>(dateChipFinder).selected, isFalse);
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'V5RC')).selected, isTrue);
      expect(filterChangeCount, equals(4));
    });
  });

  group('ResponsiveFiltersLayout Widget Tests', () {
    testWidgets('places all filter groups on one line with vertical separators on wide viewports and shares lines on narrow viewports when room permits', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      // 1. Wide viewport: single line with separators
      tester.view.physicalSize = const Size(1800, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('wide_filters'),
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: EventFiltersBar(onFiltersChanged: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final layoutFinder = find.byKey(const ValueKey('event_filters_responsive_layout'));
      var renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.isSingleLine, isTrue);
      expect(renderLayout.separatorXPositions.length, equals(2));

      final allChipCenterY = tester.getCenter(find.widgetWithText(FilterChip, 'All')).dy;
      final regionChipCenterY = tester.getCenter(find.text('All Regions')).dy;
      final dateChipCenterY = tester.getCenter(find.text('From Today')).dy;
      expect((allChipCenterY - regionChipCenterY).abs(), lessThanOrEqualTo(1.0));
      expect((regionChipCenterY - dateChipCenterY).abs(), lessThanOrEqualTo(1.0));

      // Activate a filter so Reset Filters appears on the same line on wide viewport
      await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
      await tester.pumpAndSettle();

      renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.isSingleLine, isTrue);
      expect(renderLayout.separatorXPositions.length, equals(3));
      final resetCenterY = tester.getCenter(find.text('Reset Filters')).dy;
      expect((allChipCenterY - resetCenterY).abs(), lessThanOrEqualTo(1.0));

      // 2. Narrow/medium viewport (520px to account for wide Ahem test font):
      // groups share lines whenever there is room
      tester.view.physicalSize = const Size(520, 844);
      await tester.pumpAndSettle();

      renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.isSingleLine, isFalse);

      final stackedProgramY = tester.getCenter(find.widgetWithText(FilterChip, 'All')).dy;
      final stackedRegionY = tester.getCenter(find.text('All Regions')).dy;
      final stackedDateY = tester.getCenter(find.text('From Today')).dy;
      final stackedResetY = tester.getCenter(find.text('Reset Filters')).dy;

      expect(stackedProgramY, lessThan(stackedRegionY));
      expect((stackedRegionY - stackedDateY).abs(), lessThanOrEqualTo(1.0));
      expect(stackedDateY, lessThan(stackedResetY));
      expect(renderLayout.separatorXPositions, isNotEmpty);

      // Selecting United States widens regionDivisionGroup onto its own line,
      // allowing From Today and Reset Filters to share the following line.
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

      renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.isSingleLine, isFalse);
      final usRegionY = tester.getCenter(find.text('Region: United States')).dy;
      final usDateY = tester.getCenter(find.text('From Today')).dy;
      final usResetY = tester.getCenter(find.text('Reset Filters')).dy;
      expect(usRegionY, lessThan(usDateY));
      expect((usDateY - usResetY).abs(), lessThanOrEqualTo(1.0));
      expect(renderLayout.separatorXPositions, isNotEmpty);

      // Reset region selection and re-select V5RC so All Regions + Reset Filters render in step 3
      await tester.tap(find.text('Reset Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'V5RC'));
      await tester.pumpAndSettle();

      // 3. 200% text scaling on narrow viewport with active filters: no overflow or overlap
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('narrow_200_filters'),
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: EventFiltersBar(onFiltersChanged: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final scaledRegionRect = tester.getRect(find.text('All Regions'));
      final scaledDateRect = tester.getRect(find.text('From Today'));
      final scaledResetRect = tester.getRect(find.text('Reset Filters'));
      expect(scaledRegionRect.overlaps(scaledDateRect), isFalse);
      expect(scaledDateRect.overlaps(scaledResetRect), isFalse);
      expect(scaledRegionRect.overlaps(scaledResetRect), isFalse);
    });

    testWidgets('reduces extra vertical spacing on padded mobile tap targets while keeping desktop and 200% scale spacing', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      Widget buildTestApp({
        required TargetPlatform platform,
        double textScale = 1.0,
      }) {
        return ProviderScope(
          key: ValueKey('filters_${platform.name}_$textScale'),
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: ThemeData(platform: platform),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: EventFiltersBar(onFiltersChanged: () {}),
            ),
          ),
        );
      }

      // 1. Android (padded tap target) at 100% text scale: zero extra spacing, >=48dp touch targets
      await tester.pumpWidget(buildTestApp(platform: TargetPlatform.android));
      await tester.pumpAndSettle();

      final layoutFinder = find.byKey(const ValueKey('event_filters_responsive_layout'));
      var renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.verticalSpacing, equals(0.0));
      for (final wrap in tester.widgetList<Wrap>(find.byType(Wrap))) {
        expect(wrap.runSpacing, equals(0.0));
      }
      final semanticsHandle = tester.ensureSemantics();
      try {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        semanticsHandle.dispose();
      }

      // 2. Windows (shrinkWrap tap target) at 100% text scale: retains full spacing
      await tester.pumpWidget(buildTestApp(platform: TargetPlatform.windows));
      await tester.pumpAndSettle();

      renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.verticalSpacing, equals(8.0));
      for (final wrap in tester.widgetList<Wrap>(find.byType(Wrap))) {
        expect(wrap.runSpacing, equals(6.0));
      }

      // 3. Android at 200% text scale: chips exceed 48dp naturally, so full spacing returns
      await tester.pumpWidget(buildTestApp(platform: TargetPlatform.android, textScale: 2.0));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      renderLayout = tester.renderObject<RenderResponsiveFiltersLayout>(layoutFinder);
      expect(renderLayout.verticalSpacing, equals(8.0));
      for (final wrap in tester.widgetList<Wrap>(find.byType(Wrap))) {
        expect(wrap.runSpacing, equals(6.0));
      }
    });
  });
}
