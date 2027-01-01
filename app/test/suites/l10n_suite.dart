import 'dart:convert';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/core/l10n/l10n.dart';
import 'package:roboref/core/utils/match_utils.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/rules/data/default_rules.dart';
import 'package:roboref/features/rules/models/rule_model.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/main.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  final Map<String, String> assets;

  _FakeAssetBundle(this.assets);

  @override
  Future<ByteData> load(String key) async {
    final value = assets[key];
    if (value == null) {
      throw FlutterError('Unable to load asset: $key');
    }
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));
  }
}

void main() {
  group('Internationalization (i18n) & Localization Tests', () {
    test('parseLocaleCode and localeToOptionCode round-trip', () {
      expect(parseLocaleCode(null), isNull);
      expect(parseLocaleCode(''), isNull);
      expect(parseLocaleCode('system'), isNull);
      expect(parseLocaleCode('en'), const Locale('en'));
      expect(parseLocaleCode('en_GB'), const Locale('en', 'GB'));

      expect(localeToOptionCode(null), 'system');
      expect(localeToOptionCode(const Locale('en')), 'en');
      expect(localeToOptionCode(const Locale('en', 'GB')), 'en_GB');
    });

    test('LocaleController persists and restores selected locale in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(localeProvider), isNull);

      container.read(localeProvider.notifier).setLocale(const Locale('en'));
      expect(container.read(localeProvider), const Locale('en'));
      expect(prefs.getString(LocaleNotifier.key), 'en');

      container.read(localeProvider.notifier).setLocaleByCode('system');
      expect(container.read(localeProvider), isNull);
      expect(prefs.getString(LocaleNotifier.key), 'system');
    });

    test('ICU pluralization and parameterized strings format accurately', () {
      final l10n = lookupL10n(const Locale('en'));

      expect(l10n.teamListNoteCount(0), 'No notes logged');
      expect(l10n.teamListNoteCount(1), '1 note(s)');
      expect(l10n.teamListNoteCount(4), '4 note(s)');

      expect(l10n.ruleSelectionSubtitle('V5RC', 'High Stakes', 1), 'V5RC High Stakes (1 rule)');
      expect(l10n.ruleSelectionSubtitle('V5RC', 'High Stakes', 42), 'V5RC High Stakes (42 rules)');

      expect(
        l10n.eventShareConflictDescription('RE-V5RC-26-1000', 'Alice', 1),
        'A shared session for RE-V5RC-26-1000 is already active on the network, hosted by Alice with 1 participant.',
      );
      expect(
        l10n.eventShareConflictDescription('RE-V5RC-26-1000', 'Alice', 3),
        'A shared session for RE-V5RC-26-1000 is already active on the network, hosted by Alice with 3 participants.',
      );
      expect(
        l10n.eventShareConflictTitleMultiple,
        'Existing Share Sessions Found',
      );
      expect(
        l10n.eventShareConflictDescriptionMultiple('RE-V5RC-26-1000', 2),
        '2 shared sessions for RE-V5RC-26-1000 are already active on the network:',
      );
      expect(l10n.eventShareConflictParticipantCount(1), '1 participant');
      expect(l10n.eventShareConflictParticipantCount(4), '4 participants');
      expect(
        l10n.eventShareConflictEnterCodePromptMultiple,
        'Enter the share code from one of the hosts to join:',
      );
      expect(
        l10n.errorCouldNotJoinShareSession,
        'Could not join share session. Check the share code and your internet connection, or try updating to the latest version of RoboRef.',
      );
    });

    testWidgets('context.l10n resolves in bare MaterialApp (fallback) and with delegates', (tester) async {
      late String bareTitle;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              bareTitle = context.l10n.appTitle;
              return Text(bareTitle);
            },
          ),
        ),
      );
      expect(bareTitle, 'RoboRef');

      late String delegateTitle;
      late String formattedMatch;
      late String severityBadge;
      late String ruleGroupLabel;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              delegateTitle = context.l10n.appTitle;
              formattedMatch = localizeMatchName(context, 'Q15');
              severityBadge = localizeSeverity(context, 'major', uppercaseBadge: true);
              ruleGroupLabel = localizeRuleGroup(context, 'Specific Game Rules');
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(delegateTitle, 'RoboRef');
      expect(formattedMatch, 'Qualification 15');
      expect(severityBadge, 'MAJOR');
      expect(ruleGroupLabel, 'Specific Game Rules');
    });

    test('registerLocalizedRuleset hook overrides ruleset for registered locale and falls back to English', () {
      const customSpanishRuleset = GameRuleset(
        program: 'V5RC',
        season: '2026-2027',
        gameTitle: 'Juego de Prueba',
        manualUrl: 'https://link.vex.com/docs/26-27/v5rc-game-manual',
        qaUrl: 'https://www.robotevents.com/V5RC/2026-2027/QA',
        rules: [
          RuleModel(
            code: '<G1>',
            title: 'Tratar a todos con respeto.',
            group: 'General Game Rules',
            description: 'Todos los participantes deben comportarse con respeto.',
          ),
        ],
      );

      registerLocalizedRuleset(
        locale: const Locale('es'),
        program: 'V5RC',
        season: '2026-2027',
        ruleset: customSpanishRuleset,
      );

      final esRuleset = getGameRuleset('V5RC', '2026-2027', locale: const Locale('es', 'MX'));
      expect(esRuleset.gameTitle, 'Juego de Prueba');
      expect(esRuleset.rules.first.title, 'Tratar a todos con respeto.');

      final frFallbackRuleset = getGameRuleset('V5RC', '2026-2027', locale: const Locale('fr'));
      expect(frFallbackRuleset.program, 'V5RC');
      expect(frFallbackRuleset.gameTitle, isNot('Juego de Prueba'));
    });

    testWidgets('SettingsScreen hides Language dropdown when language toggle is disabled even if event data import is enabled', (tester) async {
      SharedPreferences.setMockInitialValues({
        'experimental_features_enabled': true,
        'debug_show_language_toggle': false,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Language'), findsNothing);
      expect(find.byKey(const ValueKey('language_dropdown_system')), findsNothing);
    });

    testWidgets('SettingsScreen hides Language dropdown in production even if language toggle pref is true', (tester) async {
      SharedPreferences.setMockInitialValues({
        'debug_show_language_toggle': true,
      });
      final prodPrefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prodPrefs),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Language'), findsNothing);
      expect(find.byKey(const ValueKey('language_dropdown_system')), findsNothing);
    });

    testWidgets('SettingsScreen displays Language dropdown under Appearance when language toggle enabled and updates localeProvider', (tester) async {
      SharedPreferences.setMockInitialValues({
        'debug_show_language_toggle': true,
      });
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final languageDropdown = find.byKey(const ValueKey('language_dropdown_system'));
      await tester.scrollUntilVisible(
        languageDropdown,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Language'), findsOneWidget);
      expect(find.text('System Default'), findsOneWidget);

      await tester.tap(languageDropdown);
      await tester.pumpAndSettle();

      expect(find.text('English'), findsWidgets);
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();

      expect(prefs.getString(LocaleNotifier.key), 'en');
      expect(find.byKey(const ValueKey('language_dropdown_en')), findsOneWidget);
    });

    test('appSupportedLocales only includes locales supported by AppLocalizations', () {
      expect(appSupportedLocales, isNotEmpty);
      expect(appSupportedLocales.first, const Locale('en'));
      for (final locale in appSupportedLocales) {
        expect(
          AppLocalizations.delegate.isSupported(locale),
          isTrue,
          reason: '$locale must be backed by AppLocalizations translations',
        );
      }
      expect(appSupportedLocales.any((l) => l.languageCode == 'ar'), isFalse);
      expect(appSupportedLocales.any((l) => l.languageCode == 'es'), isFalse);
      expect(appSupportedLocales.any((l) => l.languageCode == 'fr'), isFalse);
    });

    test('resolveAppLocale falls back to en for untranslated locales while preserving Intl.defaultLocale', () {
      final previousDefaultLocale = Intl.defaultLocale;
      addTearDown(() => Intl.defaultLocale = previousDefaultLocale);

      expect(resolveAppLocale(const Locale('ar'), appSupportedLocales), const Locale('en'));
      expect(Intl.defaultLocale, 'ar');

      expect(resolveAppLocale(const Locale('ar', 'EG'), appSupportedLocales), const Locale('en'));
      expect(Intl.defaultLocale, 'ar_EG');

      expect(resolveAppLocale(const Locale('es'), appSupportedLocales), const Locale('en'));
      expect(Intl.defaultLocale, 'es');

      expect(resolveAppLocale(const Locale('es', 'MX'), appSupportedLocales), const Locale('en'));
      expect(Intl.defaultLocale, 'es_MX');

      expect(resolveAppLocale(const Locale('en', 'GB'), appSupportedLocales), const Locale('en', 'GB'));
      expect(Intl.defaultLocale, 'en_GB');

      expect(resolveAppLocale(const Locale('en', 'IE'), appSupportedLocales), const Locale('en'));
      expect(Intl.defaultLocale, 'en_IE');

      expect(resolveAppLocale(null, appSupportedLocales), const Locale('en'));
    });

    testWidgets('RoboRefApp stays LTR and English UI on RTL Arabic device locale while preserving Arabic formatting', (tester) async {
      final previousDefaultLocale = Intl.defaultLocale;
      await initializeDateFormatting('ar');
      tester.platformDispatcher.localeTestValue = const Locale('ar');
      tester.platformDispatcher.localesTestValue = const [Locale('ar')];
      addTearDown(() {
        tester.platformDispatcher.clearLocaleTestValue();
        tester.platformDispatcher.clearLocalesTestValue();
        Intl.defaultLocale = previousDefaultLocale;
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Scaffold).first);
      expect(Localizations.localeOf(context), const Locale('en'));
      expect(Directionality.of(context), TextDirection.ltr);
      expect(MaterialLocalizations.of(context).backButtonTooltip, 'Back');
      expect(MaterialLocalizations.of(context).copyButtonLabel, 'Copy');
      expect(CupertinoLocalizations.of(context).copyButtonLabel, 'Copy');
      expect(Localizations.of<AppLocalizations>(context, AppLocalizations), isNotNull);
      expect(Intl.defaultLocale, 'ar');
      expect(getUserLocale(context), 'ar');
      expect(getUserLocale(), 'ar');

      const sampleIso = '2026-04-25T08:00:00Z';
      expect(
        formatEventDate(sampleIso, getUserLocale(context)),
        DateFormat.yMMMd('ar').format(DateTime.parse(sampleIso)),
      );
    });

    testWidgets('RoboRefApp stays LTR and English UI on Spanish device locale while preserving Spanish formatting', (tester) async {
      final previousDefaultLocale = Intl.defaultLocale;
      await initializeDateFormatting('es_ES');
      tester.platformDispatcher.localeTestValue = const Locale('es', 'ES');
      tester.platformDispatcher.localesTestValue = const [Locale('es', 'ES')];
      addTearDown(() {
        tester.platformDispatcher.clearLocaleTestValue();
        tester.platformDispatcher.clearLocalesTestValue();
        Intl.defaultLocale = previousDefaultLocale;
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Scaffold).first);
      expect(Localizations.localeOf(context), const Locale('en'));
      expect(Directionality.of(context), TextDirection.ltr);
      expect(MaterialLocalizations.of(context).backButtonTooltip, 'Back');
      expect(MaterialLocalizations.of(context).copyButtonLabel, 'Copy');
      expect(CupertinoLocalizations.of(context).copyButtonLabel, 'Copy');
      expect(Localizations.of<AppLocalizations>(context, AppLocalizations), isNotNull);
      expect(Intl.defaultLocale, 'es_ES');
      expect(getUserLocale(context), 'es_ES');

      const sampleIso = '2026-04-25T08:00:00Z';
      expect(
        formatEventDate(sampleIso, getUserLocale(context)),
        DateFormat.yMMMd('es_ES').format(DateTime.parse(sampleIso)),
      );
      expect(
        NumberFormat.decimalPattern().format(1234.5),
        NumberFormat.decimalPattern('es_ES').format(1234.5),
      );
    });

    test('isLikelyHtmlDocument distinguishes HTML fallbacks from Markdown', () {
      expect(isLikelyHtmlDocument('<!DOCTYPE html><html><body>hi</body></html>'), isTrue);
      expect(isLikelyHtmlDocument('\uFEFF  <!doctype html><html lang="en"></html>'), isTrue);
      expect(isLikelyHtmlDocument('<HTML><head></head></html>'), isTrue);
      expect(isLikelyHtmlDocument('<head><title>App</title></head>'), isTrue);
      expect(isLikelyHtmlDocument('<body><div id="app"></div></body>'), isTrue);
      expect(isLikelyHtmlDocument('<!-- banner -->\n<!DOCTYPE html><html></html>'), isTrue);

      expect(isLikelyHtmlDocument(''), isFalse);
      expect(isLikelyHtmlDocument('   \n\t '), isFalse);
      expect(isLikelyHtmlDocument('# Change Log\n\n- **Rule <G1>**: Treat everyone with respect.'), isFalse);
      expect(isLikelyHtmlDocument('<!-- internal note without document tags -->\n- Item'), isFalse);
      expect(isLikelyHtmlDocument('- **Notes**: Mentioning `<html>` inline in backticks.'), isFalse);
    });

    test('loadLocalizedAssetString skips HTML fallback candidates and rejects HTML base asset', () async {
      final fallbackBundle = _FakeAssetBundle({
        'assets/privacy_fr.md': '<!DOCTYPE html><html><body>SPA fallback</body></html>',
        'assets/privacy.md': '# Privacy Policy\n\nBase content.',
      });

      final loaded = await loadLocalizedAssetString(
        'assets/privacy.md',
        locale: const Locale('fr'),
        bundle: fallbackBundle,
      );
      expect(loaded, '# Privacy Policy\n\nBase content.');

      final htmlBaseBundle = _FakeAssetBundle({
        'assets/privacy.md': '<!DOCTYPE html><html><body>SPA fallback</body></html>',
      });

      await expectLater(
        loadLocalizedAssetString(
          'assets/privacy.md',
          bundle: htmlBaseBundle,
        ),
        throwsA(isA<FlutterError>()),
      );
    });
  });
}
