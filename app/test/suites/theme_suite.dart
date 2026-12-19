import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/theme/theme_controller.dart';
import 'package:roboref/core/theme/web_theme_sync.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeModeNotifier Unit Tests', () {
    test('defaults to ThemeMode.system when no preference is saved', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), equals(ThemeMode.system));
    });

    test('loads saved light theme mode from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'light'});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), equals(ThemeMode.light));
    });

    test('loads saved dark theme mode from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), equals(ThemeMode.dark));
    });

    test('setThemeMode updates state and persists to SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), equals(ThemeMode.system));

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
      expect(container.read(themeModeProvider), equals(ThemeMode.light));
      expect(prefs.getString('theme_mode'), equals('light'));

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), equals(ThemeMode.dark));
      expect(prefs.getString('theme_mode'), equals('dark'));

      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system);
      expect(container.read(themeModeProvider), equals(ThemeMode.system));
      expect(prefs.getString('theme_mode'), equals('system'));
    });
  });

  group('Theme Switcher Widget Tests', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'http://roboref.local:8080',
        'current_sku': 'RE-V5RC-24-1234',
        'referee_name': 'Test Referee',
      });
      prefs = await SharedPreferences.getInstance();
    });

    testWidgets('renders Appearance section and allows switching themes in SettingsScreen', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Appearance header and SegmentedButton options exist
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Device'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      // Verify initial default is system/Device
      expect(container.read(themeModeProvider), equals(ThemeMode.system));

      // Tap Light option
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), equals(ThemeMode.light));
      expect(prefs.getString('theme_mode'), equals('light'));

      // Tap Dark option
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), equals(ThemeMode.dark));
      expect(prefs.getString('theme_mode'), equals('dark'));

      // Tap Device option
      await tester.tap(find.text('Device'));
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), equals(ThemeMode.system));
      expect(prefs.getString('theme_mode'), equals('system'));

      container.dispose();
    });

    testWidgets('RoboRefApp reacts to themeModeProvider updates', (tester) async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      final materialAppFinder = find.byType(MaterialApp);
      expect(materialAppFinder, findsOneWidget);
      MaterialApp app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.system));

      // Update provider to light mode
      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();

      app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.light));

      // Update provider to dark mode
      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();

      app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.dark));

      container.dispose();
    });

    testWidgets('RoboRefApp reacts to platform brightness changes under ThemeMode.system', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(() {
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RoboRefApp(),
        ),
      );
      await tester.pumpAndSettle();

      final materialAppFinder = find.byType(MaterialApp);
      MaterialApp app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.system));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.system));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      app = tester.widget(materialAppFinder);
      expect(app.themeMode, equals(ThemeMode.system));
    });
  });

  group('Web Theme Background Color & Metadata', () {
    test('AppTheme background constants and brightness helpers match expected colors', () {
      expect(AppTheme.lightBackground, equals(const Color(0xFFF8FAF8)));
      expect(AppTheme.darkBackground, equals(const Color(0xFF121212)));
      expect(AppTheme.lightTheme.scaffoldBackgroundColor, equals(AppTheme.lightBackground));
      expect(AppTheme.lightTheme.appBarTheme.backgroundColor, equals(AppTheme.lightBackground));
      expect(
        AppTheme.lightTheme.appBarTheme.backgroundColor,
        equals(AppTheme.lightTheme.scaffoldBackgroundColor),
      );
      expect(
        AppTheme.lightTheme.appBarTheme.foregroundColor,
        equals(AppTheme.lightAppBarForeground),
      );
      expect(
        AppTheme.lightTheme.appBarTheme.iconTheme?.color,
        equals(AppTheme.lightAppBarForeground),
      );
      expect(
        AppTheme.lightTheme.appBarTheme.titleTextStyle?.color,
        equals(AppTheme.lightAppBarForeground),
      );
      expect(AppTheme.darkTheme.scaffoldBackgroundColor, equals(AppTheme.darkBackground));
      expect(AppTheme.darkTheme.appBarTheme.backgroundColor, equals(AppTheme.darkBackground));
      expect(
        AppTheme.backgroundColorForBrightness(Brightness.light),
        equals(AppTheme.lightBackground),
      );
      expect(
        AppTheme.backgroundColorForBrightness(Brightness.dark),
        equals(AppTheme.darkBackground),
      );
      expect(AppTheme.backgroundHexForBrightness(Brightness.light), equals('#F8FAF8'));
      expect(AppTheme.backgroundHexForBrightness(Brightness.dark), equals('#121212'));
    });

    test('resolveEffectiveBrightness resolves all ThemeMode combinations', () {
      expect(resolveEffectiveBrightness(ThemeMode.light, Brightness.dark), equals(Brightness.light));
      expect(resolveEffectiveBrightness(ThemeMode.light, Brightness.light), equals(Brightness.light));
      expect(resolveEffectiveBrightness(ThemeMode.dark, Brightness.light), equals(Brightness.dark));
      expect(resolveEffectiveBrightness(ThemeMode.dark, Brightness.dark), equals(Brightness.dark));
      expect(resolveEffectiveBrightness(ThemeMode.system, Brightness.light), equals(Brightness.light));
      expect(resolveEffectiveBrightness(ThemeMode.system, Brightness.dark), equals(Brightness.dark));
    });

    test('buildWebThemeVisualConfig maps themeMode and effectiveBrightness accurately', () {
      expect(
        buildWebThemeVisualConfig(
          themeMode: ThemeMode.system,
          effectiveBrightness: Brightness.light,
        ),
        equals(
          const WebThemeVisualConfig(
            backgroundHex: '#F8FAF8',
            colorScheme: 'light',
            appleStatusBarStyle: 'default',
            dataTheme: null,
          ),
        ),
      );

      expect(
        buildWebThemeVisualConfig(
          themeMode: ThemeMode.system,
          effectiveBrightness: Brightness.dark,
        ),
        equals(
          const WebThemeVisualConfig(
            backgroundHex: '#121212',
            colorScheme: 'dark',
            appleStatusBarStyle: 'black',
            dataTheme: null,
          ),
        ),
      );

      expect(
        buildWebThemeVisualConfig(
          themeMode: ThemeMode.light,
          effectiveBrightness: Brightness.light,
        ),
        equals(
          const WebThemeVisualConfig(
            backgroundHex: '#F8FAF8',
            colorScheme: 'light',
            appleStatusBarStyle: 'default',
            dataTheme: 'light',
          ),
        ),
      );

      expect(
        buildWebThemeVisualConfig(
          themeMode: ThemeMode.dark,
          effectiveBrightness: Brightness.dark,
        ),
        equals(
          const WebThemeVisualConfig(
            backgroundHex: '#121212',
            colorScheme: 'dark',
            appleStatusBarStyle: 'black',
            dataTheme: 'dark',
          ),
        ),
      );
    });

    test('web/index.html configures light/dark theme-color and color-scheme without brand green', () {
      final file = File('web/index.html');
      final indexHtml = file.existsSync()
          ? file.readAsStringSync()
          : File('app/web/index.html').readAsStringSync();

      final themeColorMetaTags = RegExp(
        r'<meta[^>]*name\s*=\s*["\x27]theme-color["\x27][^>]*>',
        caseSensitive: false,
      ).allMatches(indexHtml).map((m) => m.group(0)!).toList();

      expect(themeColorMetaTags, isNotEmpty);
      for (final tag in themeColorMetaTags) {
        expect(
          tag.toLowerCase().contains('#00731f'),
          isFalse,
          reason: 'theme-color meta tag must not use brand green (#00731F): $tag',
        );
      }

      expect(
        themeColorMetaTags.any(
          (tag) =>
              tag.toLowerCase().contains('content="#f8faf8"') &&
              tag.toLowerCase().contains('(prefers-color-scheme: light)'),
        ),
        isTrue,
        reason: 'web/index.html must include light mode theme-color #F8FAF8',
      );
      expect(
        themeColorMetaTags.any(
          (tag) =>
              tag.toLowerCase().contains('content="#121212"') &&
              tag.toLowerCase().contains('(prefers-color-scheme: dark)'),
        ),
        isTrue,
        reason: 'web/index.html must include dark mode theme-color #121212',
      );
      expect(
        RegExp(
          r'<meta[^>]*name\s*=\s*["\x27]color-scheme["\x27][^>]*content\s*=\s*["\x27]light dark["\x27][^>]*>',
          caseSensitive: false,
        ).hasMatch(indexHtml),
        isTrue,
        reason: 'web/index.html must declare <meta name="color-scheme" content="light dark">',
      );
    });
  });
}
