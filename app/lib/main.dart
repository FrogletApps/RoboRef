import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/l10n/l10n.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/theme/web_theme_sync.dart';
import 'core/utils/sku_utils.dart';
import 'features/settings/state/sync_settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();

  // Guard against unhandled platform errors stalling the pipeline
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('Uncaught Flutter Error: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught Platform Error: $error\n$stack');
    return true;
  };

  try {
    await initializeDateFormatting().timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('initializeDateFormatting timed out or encountered an issue: $e');
  }

  try {
    final platformLocale = WidgetsBinding.instance.platformDispatcher.locale;
    final resolvedLocale = platformLocale.countryCode != null && platformLocale.countryCode!.isNotEmpty
        ? '${platformLocale.languageCode}_${platformLocale.countryCode}'
        : platformLocale.languageCode;
    Intl.defaultLocale = resolvedLocale;
  } catch (_) {
    Intl.defaultLocale = 'en_US';
  }

  // Resilient SharedPreferences initialization with a 4-second timeout and fallback
  late final SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance().timeout(
      const Duration(seconds: 4),
    );
  } catch (e) {
    debugPrint('SharedPreferences.getInstance initial attempt failed or timed out ($e), attempting emergency fallback');
    try {
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      prefs = await SharedPreferences.getInstance();
    }
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const RoboRefApp(),
    ),
  );
}

class RoboRefApp extends ConsumerStatefulWidget {
  final String? initialRoute;

  const RoboRefApp({
    super.key,
    this.initialRoute,
  });

  @override
  ConsumerState<RoboRefApp> createState() => _RoboRefAppState();
}

class _RoboRefAppState extends ConsumerState<RoboRefApp>
    with WidgetsBindingObserver {
  late final AppRouterDelegate _routerDelegate;
  late final RouterConfig<ParsedAppRoute> _routerConfig;
  ThemeMode? _lastSyncedThemeMode;
  Brightness? _lastSyncedBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routerDelegate = AppRouterDelegate();
    _routerConfig = AppRouter.createConfig(
      initialPath: widget.initialRoute,
      delegate: _routerDelegate,
    );
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routerDelegate.dispose();
    super.dispose();
  }

  void _syncWebThemeIfNeeded(
    ThemeMode themeMode,
    Brightness effectiveBrightness,
  ) {
    if (_lastSyncedThemeMode == themeMode &&
        _lastSyncedBrightness == effectiveBrightness) {
      return;
    }
    _lastSyncedThemeMode = themeMode;
    _lastSyncedBrightness = effectiveBrightness;
    syncWebTheme(
      themeMode: themeMode,
      effectiveBrightness: effectiveBrightness,
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final selectedLocale = ref.watch(localeProvider);
    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final effectiveBrightness =
        resolveEffectiveBrightness(themeMode, platformBrightness);
    _syncWebThemeIfNeeded(themeMode, effectiveBrightness);

    return MaterialApp.router(
      title: getAppTitle(),
      onGenerateTitle: (ctx) => getLocalizedAppTitle(ctx),
      debugShowCheckedModeBanner: false,
      color: kIsWeb
          ? AppTheme.backgroundColorForBrightness(effectiveBrightness)
          : null,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: selectedLocale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en', 'GB'),
        Locale('en', 'US'),
        Locale('en', 'AU'),
        Locale('en', 'CA'),
        Locale('en', 'NZ'),
        Locale('en'),
        Locale('es'),
        Locale('fr'),
        Locale('de'),
        Locale('zh'),
        Locale('ja'),
        Locale('ko'),
        Locale('ar'),
        Locale('pt'),
        Locale('it'),
        Locale('ru'),
        Locale('hi'),
        Locale('vi'),
        Locale('th'),
      ],
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        if (deviceLocale != null) {
          final resolvedLocale = deviceLocale.countryCode != null && deviceLocale.countryCode!.isNotEmpty
              ? '${deviceLocale.languageCode}_${deviceLocale.countryCode}'
              : deviceLocale.languageCode;
          Intl.defaultLocale = resolvedLocale;
          return deviceLocale;
        }
        return supportedLocales.first;
      },
      routerConfig: _routerConfig,
    );
  }
}
