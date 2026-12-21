import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/features/event_selection/state/event_controller.dart';
import 'package:roboref/features/rules/data/default_rules.dart';
import 'package:roboref/features/rules/models/rule_model.dart';
import 'package:roboref/features/rules/screens/rules_screen.dart';
import 'package:roboref/features/rules/state/rules_disclaimer_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  group('Game Rules Data Tests', () {
    test('getGameRuleset returns valid rules for all programs', () {
      final v5rc = getGameRuleset('V5RC', '2026-2027');
      expect(v5rc.program, equals('V5RC'));
      expect(v5rc.rules.isNotEmpty, isTrue);
      expect(v5rc.rules.any((r) => r.code == '<G1>'), isTrue);
      expect(v5rc.rules.any((r) => r.code == '<SG1>'), isTrue);
      expect(v5rc.rules.any((r) => r.code == '<GG2>'), isTrue);
      expect(v5rc.rules.any((r) => r.code == '<S1>'), isTrue);
      expect(v5rc.rules.any((r) => r.code == '<R1>'), isTrue);
      expect(v5rc.version, equals('Version 2.2'));
      expect(v5rc.manualUrl, equals('https://manuals.vex.com/v5/override/v2.2/game/'));
      expect(v5rc.findRule('SG1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/game/#sg1'));
      expect(v5rc.findRule('SC1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/game/#sc1'));
      expect(v5rc.findRule('GG1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/game/#gg1'));
      expect(v5rc.findRule('G1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/game/#g1'));
      expect(v5rc.findRule('S1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/game/#s1'));
      expect(v5rc.findRule('R1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/robot/#r1'));
      expect(v5rc.findRule('RSC1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/skills/#rsc1'));
      expect(v5rc.findRule('T1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/event/#t1'));
      expect(v5rc.findRule('VUG1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/vex-u/#vug1'));
      expect(v5rc.findRule('VUR1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/vex-u/#vur1'));
      expect(v5rc.findRule('VURS1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/vex-u/#vurs1'));
      expect(v5rc.findRule('VUT1')?.link, equals('https://manuals.vex.com/v5/override/v2.2/vex-u/#vut1'));
      for (final r in v5rc.rules) {
        expect(r.link, startsWith('https://manuals.vex.com/'));
        expect(r.link, endsWith('#${r.cleanCode.toLowerCase()}'));
      }
      expect(v5rc.findRule('GG2')?.title, equals("A Team's Robot should attend every Match"));
      expect(v5rc.findRule('SG1')?.title, equals('Starting a Match'));
      expect(v5rc.findRule('SG13')?.title, equals('Load Zones are protected'));
      expect(v5rc.findRule('G5')?.title, equals('There is a difference between accidentally and willfully violating a Robot rule'));
      expect(v5rc.findRule('G6'), isNull);
      expect(v5rc.findRule('VUT6')?.title, equals('VURC Tournaments have fewer Teams in Elimination Matches'));
      expect(v5rc.findRule('VUT7'), isNull);

      final viqrc = getGameRuleset('VIQRC', '2026-2027');
      expect(viqrc.program, equals('VIQRC'));
      expect(viqrc.version, equals('Version 2.2'));
      expect(viqrc.manualUrl, equals('https://manuals.vex.com/iq/level-up/v2.2/game/'));
      expect(viqrc.findRule('SC1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/game/#sc1'));
      expect(viqrc.findRule('SG1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/game/#sg1'));
      expect(viqrc.findRule('S1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/game/#s1'));
      expect(viqrc.findRule('G1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/game/#g1'));
      expect(viqrc.findRule('GG1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/game/#gg1'));
      expect(viqrc.findRule('RSC3')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/skills/#rsc3'));
      expect(viqrc.findRule('R1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/robot/#r1'));
      expect(viqrc.findRule('T1')?.link, equals('https://manuals.vex.com/iq/level-up/v2.2/event/#t1'));
      for (final r in viqrc.rules) {
        expect(r.link, startsWith('https://manuals.vex.com/'));
        expect(r.link, endsWith('#${r.cleanCode.toLowerCase()}'));
      }
      expect(viqrc.rules.isNotEmpty, isTrue);
      expect(viqrc.rules.any((r) => r.code == '<GG2>'), isTrue);
      expect(viqrc.findRule('G5')?.title, equals('There is a difference between accidentally and willfully violating a Robot rule'));
      expect(viqrc.findRule('G6'), isNull);

      final vexu = getGameRuleset('VEX U', '2026-2027');
      expect(vexu.program, equals('VEX U'));
      expect(vexu.version, equals('Version 2.2'));
      expect(vexu.manualUrl, equals('https://manuals.vex.com/v5/override/v2.2/game/'));
      expect(vexu.rules.any((r) => r.code == '<VUG1>'), isTrue);

      final vexai = getGameRuleset('VEX AI', '2026-2027');
      expect(vexai.program, equals('VEX AI'));
      expect(vexai.version, equals('Version 2.2'));
      expect(vexai.manualUrl, equals('https://manuals.vex.com/v5/override/v2.2/game/'));
      expect(vexai.rules.isNotEmpty, isTrue);
      expect(vexai.rules.any((r) => r.code == '<SG1>'), isTrue);
    });

    test('older game manual seasons remain unchanged', () {
      for (final season in ['2025-2026', '2024-2025', '2023-2024']) {
        expect(
          getGameRuleset('V5RC', season).manualUrl,
          equals('https://www.vexrobotics.com/v5rc-manual'),
        );
        expect(
          getGameRuleset('VIQRC', season).manualUrl,
          equals('https://www.vexrobotics.com/viqrc-manual'),
        );
      }
    });

    test('defaultCommonRuleCodes are configured per season and program', () {
      final v5rc26 = getGameRuleset('V5RC', '2026-2027');
      expect(
        v5rc26.defaultCommonRuleCodes,
        equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']),
      );
      for (final code in v5rc26.defaultCommonRuleCodes) {
        expect(v5rc26.findRule(code), isNotNull, reason: 'V5RC 2026-2027 should contain $code');
      }

      final viqrc26 = getGameRuleset('VIQRC', '2026-2027');
      expect(
        viqrc26.defaultCommonRuleCodes,
        equals(['GG11', 'SG6', 'SG7', 'GG4', 'GG12', 'SG4']),
      );
      for (final code in viqrc26.defaultCommonRuleCodes) {
        expect(viqrc26.findRule(code), isNotNull, reason: 'VIQRC 2026-2027 should contain $code');
      }

      // VEX U and VEX AI inherit V5RC defaults for 2026-2027
      final vexu26 = getGameRuleset('VEX U', '2026-2027');
      final vexai26 = getGameRuleset('VEX AI', '2026-2027');
      expect(vexu26.defaultCommonRuleCodes, equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']));
      expect(vexai26.defaultCommonRuleCodes, equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']));
      for (final code in vexu26.defaultCommonRuleCodes) {
        expect(vexu26.findRule(code), isNotNull);
        expect(vexai26.findRule(code), isNotNull);
      }

      // Program aliases and verbose season strings normalize accurately
      expect(
        getGameRuleset('V5', 'V5RC 2026-2027: Override').defaultCommonRuleCodes,
        equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']),
      );
      expect(
        getGameRuleset('IQ', 'VIQRC 2026-2027: Level Up').defaultCommonRuleCodes,
        equals(['GG11', 'SG6', 'SG7', 'GG4', 'GG12', 'SG4']),
      );
      expect(
        getGameRuleset('VURC', '2026-2027').defaultCommonRuleCodes,
        equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']),
      );
      expect(
        getGameRuleset('VAIRC', '2026-2027').defaultCommonRuleCodes,
        equals(['SG10', 'SG9', 'SG11', 'SG13', 'GG17', 'GG16']),
      );
      expect(
        getGameRuleset('V5RC', 'V5RC 2025-2026: Push Back').defaultCommonRuleCodes,
        equals(kFallbackDefaultCommonRuleCodes),
      );

      // Older seasons fall back to kFallbackDefaultCommonRuleCodes
      for (final season in ['2025-2026', '2024-2025', '2023-2024']) {
        expect(
          getGameRuleset('V5RC', season).defaultCommonRuleCodes,
          equals(kFallbackDefaultCommonRuleCodes),
        );
        expect(
          getGameRuleset('VIQRC', season).defaultCommonRuleCodes,
          equals(kFallbackDefaultCommonRuleCodes),
        );
      }

      // Every configured entry resolves to a valid rule in its ruleset
      for (final seasonEntry in kDefaultCommonRuleCodesBySeasonAndProgram.entries) {
        for (final programEntry in seasonEntry.value.entries) {
          final ruleset = getGameRuleset(programEntry.key, seasonEntry.key);
          for (final code in programEntry.value) {
            expect(
              ruleset.findRule(code),
              isNotNull,
              reason: '${programEntry.key} ${seasonEntry.key} should contain $code',
            );
          }
        }
      }

      // copyWith preserves all fields and overrides defaultCommonRuleCodes
      final copied = v5rc26.copyWith(defaultCommonRuleCodes: const ['G1', 'G2']);
      expect(copied.gameTitle, equals(v5rc26.gameTitle));
      expect(copied.season, equals(v5rc26.season));
      expect(copied.program, equals(v5rc26.program));
      expect(copied.version, equals(v5rc26.version));
      expect(copied.manualUrl, equals(v5rc26.manualUrl));
      expect(copied.qaUrl, equals(v5rc26.qaUrl));
      expect(copied.rules, equals(v5rc26.rules));
      expect(copied.defaultCommonRuleCodes, equals(['G1', 'G2']));
    });
  });

  group('RulesScreen Widget Tests', () {
    testWidgets('renders rules screen, category chips, and filters by search query', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-8909',
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: RulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check Game Rules Summary header and version
      expect(find.text('Game Rules Summary'), findsOneWidget);
      expect(find.text('Version 2.2'), findsOneWidget);

      // Check external links bar
      expect(find.text('V5RC Manual'), findsOneWidget);
      expect(find.text('Official Q&A'), findsOneWidget);

      // Check Disclaimer banner at the bottom
      expect(
        find.text('DISCLAIMER:  These are a summary of the official rules and are only for reference - check the game manual before you make a ruling.'),
        findsOneWidget,
      );

      // Check Category Chips
      expect(find.widgetWithText(FilterChip, 'All'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'General Rules'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Specific Game Rules'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Safety Rules'), findsOneWidget);

      final colorScheme = Theme.of(tester.element(find.byType(RulesScreen))).colorScheme;
      final allChip = tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'All'));
      expect(allChip.selectedColor, colorScheme.primaryContainer);
      expect(allChip.backgroundColor, colorScheme.surfaceContainerHighest.withValues(alpha: 0.6));
      expect(allChip.labelStyle?.fontSize, 12);

      // Verify rules list displays rule SG1 (first in list)
      expect(find.text('<SG1>'), findsOneWidget);

      // Tap Specific Game Rules chip
      await tester.tap(find.widgetWithText(FilterChip, 'Specific Game Rules'));
      await tester.pumpAndSettle();
      expect(find.text('<SG1>'), findsOneWidget);

      // Tap All chip to reset
      await tester.tap(find.widgetWithText(FilterChip, 'All'));
      await tester.pumpAndSettle();

      // Search for specific rule code e.g. GG2 (A Team's Robot should attend every Match)
      await tester.enterText(find.byType(TextField), 'GG2');
      await tester.pumpAndSettle();

      expect(find.text('<GG2>'), findsOneWidget);
      expect(find.text("A Team's Robot should attend every Match"), findsOneWidget);
      expect(find.text('<G1>'), findsNothing);

      // Tap rule card to open bottom sheet detail view
      await tester.tap(find.text('<GG2>'));
      await tester.pumpAndSettle();

      expect(find.text('View in Manual'), findsOneWidget);
      expect(find.text('Search Q&A'), findsOneWidget);

      // Close bottom sheet
      await tester.tap(find.byType(ElevatedButton).last); // Or tap back / barrier
      await tester.pumpAndSettle();
    });

    testWidgets('rule cards use the same trailing chevron icon style and placement as Teams', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-8909',
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            activeEventProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const MaterialApp(
            home: RulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final colorScheme = Theme.of(tester.element(find.byType(RulesScreen))).colorScheme;
      final cards = find.byType(Card);
      expect(cards, findsWidgets);

      final firstCard = cards.first;
      final chevronFinder = find.descendant(
        of: firstCard,
        matching: find.byIcon(Icons.chevron_right),
      );
      expect(chevronFinder, findsOneWidget);

      final chevronIcon = tester.widget<Icon>(chevronFinder);
      expect(chevronIcon.size, isNull);
      expect(chevronIcon.color, equals(colorScheme.onSurfaceVariant));

      final excludeSemanticsFinder = find.ancestor(
        of: chevronFinder,
        matching: find.byType(ExcludeSemantics),
      );
      expect(excludeSemanticsFinder, findsWidgets);

      final outerRowFinder = find.ancestor(
        of: chevronFinder,
        matching: find.byType(Row),
      );
      expect(outerRowFinder, findsOneWidget);
      final outerRow = tester.widget<Row>(outerRowFinder);
      expect(outerRow.crossAxisAlignment, CrossAxisAlignment.center);
      expect(outerRow.children.length, 3);
      expect(outerRow.children.first, isA<Expanded>());
      expect(outerRow.children.last, isA<ExcludeSemantics>());
    });
  });

  group('Rules Disclaimer Tests', () {
    test('RulesDisclaimerNotifier initializes empty and loads dismissed SKUs from prefs', () async {
      SharedPreferences.setMockInitialValues({
        'rules_disclaimer_dismissed_skus': ['RE-V5RC-26-1111', 'RE-VIQRC-26-2222'],
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(rulesDisclaimerProvider.notifier);

      expect(notifier.isDismissed('RE-V5RC-26-1111'), isTrue);
      expect(notifier.isDismissed('re-v5rc-26-1111'), isTrue);
      expect(notifier.isDismissed('RE-VIQRC-26-2222'), isTrue);
      expect(notifier.isDismissed('RE-OTHER-SKU'), isFalse);
    });

    test('RulesDisclaimerNotifier dismiss and reset work and persist to prefs', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(rulesDisclaimerProvider.notifier);

      expect(notifier.isDismissed('RE-EVENT-1'), isFalse);
      await notifier.dismiss('RE-EVENT-1');
      expect(notifier.isDismissed('RE-EVENT-1'), isTrue);
      expect(prefs.getStringList('rules_disclaimer_dismissed_skus'), contains('RE-EVENT-1'));

      await notifier.reset('RE-EVENT-1');
      expect(notifier.isDismissed('RE-EVENT-1'), isFalse);
      expect(prefs.getStringList('rules_disclaimer_dismissed_skus')?.contains('RE-EVENT-1') ?? false, isFalse);
    });

    testWidgets('RulesScreen allows dismissing disclaimer, persists for current event, and displays for new event', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'EVENT-ALPHA',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          activeEventProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: RulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final disclaimerFinder = find.textContaining('DISCLAIMER:');
      final dismissButtonFinder = find.byTooltip('Dismiss disclaimer');

      // Disclaimer and dismiss button should initially be visible
      expect(disclaimerFinder, findsOneWidget);
      expect(dismissButtonFinder, findsOneWidget);

      // Tap the dismiss button
      await tester.tap(dismissButtonFinder);
      await tester.pumpAndSettle();

      // Disclaimer should now be dismissed
      expect(disclaimerFinder, findsNothing);
      expect(dismissButtonFinder, findsNothing);
      expect(prefs.getStringList('rules_disclaimer_dismissed_skus'), contains('EVENT-ALPHA'));

      // Switch to a new event
      container.read(syncSettingsProvider.notifier).setSku('EVENT-BETA');
      await tester.pumpAndSettle();

      // Disclaimer should now show again for the new event
      expect(disclaimerFinder, findsOneWidget);
      expect(dismissButtonFinder, findsOneWidget);

      // Dismiss disclaimer for the new event
      await tester.tap(dismissButtonFinder);
      await tester.pumpAndSettle();
      expect(disclaimerFinder, findsNothing);
      expect(prefs.getStringList('rules_disclaimer_dismissed_skus'), containsAll(['EVENT-ALPHA', 'EVENT-BETA']));

      // Switch back to EVENT-ALPHA
      container.read(syncSettingsProvider.notifier).setSku('EVENT-ALPHA');
      await tester.pumpAndSettle();

      // Should remain dismissed for EVENT-ALPHA
      expect(disclaimerFinder, findsNothing);
    });
  });
}
