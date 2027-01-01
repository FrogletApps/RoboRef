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
import 'features/settings/screens/local_server_picker_screen.dart';
import 'features/settings/state/sync_settings_controller.dart';

/// Supported UI locales backed by actual ARB translations in `lib/l10n/`.
///
/// Only locales whose language is supported by [AppLocalizations] belong here
/// so system widgets (`GlobalMaterialLocalizations`, `GlobalCupertinoLocalizations`,
/// `GlobalWidgetsLocalizations`) never switch languages or flip to RTL while
/// app copy remains in English.
const List<Locale> appSupportedLocales = [
  Locale('en'),
  Locale('en', 'GB'),
  Locale('en', 'US'),
  Locale('en', 'AU'),
  Locale('en', 'CA'),
  Locale('en', 'NZ'),
];

/// Resolves the UI [Locale] while preserving the device's regional formatting
/// locale via [Intl.defaultLocale].
///
/// Falls back to the first supported locale backed by [AppLocalizations] (e.g.
/// `Locale('en')`) when [deviceLocale] is `null` or does not have translations.
Locale resolveAppLocale(
  Locale? deviceLocale,
  Iterable<Locale> supportedLocales,
) {
  if (deviceLocale != null && deviceLocale.languageCode.isNotEmpty) {
    final resolvedFormattingLocale =
        deviceLocale.countryCode != null && deviceLocale.countryCode!.isNotEmpty
            ? '${deviceLocale.languageCode}_${deviceLocale.countryCode}'
            : deviceLocale.languageCode;
    Intl.defaultLocale = resolvedFormattingLocale;

    if (AppLocalizations.delegate.isSupported(deviceLocale)) {
      final deviceCountry = deviceLocale.countryCode ?? '';

      // Pass 1: exact language + country match
      for (final supported in supportedLocales) {
        if (AppLocalizations.delegate.isSupported(supported) &&
            supported.languageCode == deviceLocale.languageCode &&
            (supported.countryCode ?? '') == deviceCountry) {
          return supported;
        }
      }

      // Pass 2: language-only match (e.g. en_IE -> en)
      for (final supported in supportedLocales) {
        if (AppLocalizations.delegate.isSupported(supported) &&
            supported.languageCode == deviceLocale.languageCode &&
            (supported.countryCode == null || supported.countryCode!.isEmpty)) {
          return supported;
        }
      }

      // Pass 3: any supported locale with the same language
      for (final supported in supportedLocales) {
        if (AppLocalizations.delegate.isSupported(supported) &&
            supported.languageCode == deviceLocale.languageCode) {
          return supported;
        }
      }
    }
  }

  for (final supported in supportedLocales) {
    if (AppLocalizations.delegate.isSupported(supported)) {
      return supported;
    }
  }
  return AppLocalizations.supportedLocales.first;
}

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
        localServerPickerOnLaunchProvider.overrideWithValue(true),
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
  bool _hasPickedLocalServer = false;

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

    ref.listen<bool>(
      syncSettingsProvider.select((s) => s.emulateLiveEnabled),
      (previous, next) {
        if (previous == true && !next && !_hasPickedLocalServer) {
          setState(() => _hasPickedLocalServer = true);
        }
      },
    );

    final effectiveEnv = ref.watch(effectiveAppEnvironmentProvider);
    final pickerEnabled = ref.watch(localServerPickerOnLaunchProvider);
    final showLocalServerPicker =
        pickerEnabled && effectiveEnv == AppEnvironment.local && !_hasPickedLocalServer;

    return MaterialApp.router(
      title: getAppTitle(effectiveEnv),
      onGenerateTitle: (ctx) => getLocalizedAppTitle(ctx, effectiveEnv),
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
      supportedLocales: appSupportedLocales,
      localeResolutionCallback: resolveAppLocale,
      routerConfig: _routerConfig,
      builder: showLocalServerPicker
          ? (context, child) {
              final currentServerUrl = ref.read(syncSettingsProvider).serverUrl;
              return Navigator(
                pages: [
                  MaterialPage<void>(
                    key: const ValueKey('local_server_picker_page'),
                    child: LocalServerPickerScreen(
                      initialServerUrl: currentServerUrl,
                      onServerSelected: (selectedUrl) {
                        ref.read(syncSettingsProvider.notifier).setServerUrl(
                              selectedUrl,
                              clearEventOverrides: true,
                            );
                        setState(() => _hasPickedLocalServer = true);
                      },
                    ),
                  ),
                ],
                onDidRemovePage: (_) {},
              );
            }
          : null,
    );
  }
}
