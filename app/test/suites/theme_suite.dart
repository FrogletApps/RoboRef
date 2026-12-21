import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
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

  group('iOS Launch Screen Assets & Storyboard', () {
    File resolveIosFile(String relativePath) {
      final direct = File('ios/$relativePath');
      return direct.existsSync() ? direct : File('app/ios/$relativePath');
    }

    int parseSrgbComponent(dynamic raw) {
      final str = raw.toString().trim();
      if (str.startsWith('0x') || str.startsWith('0X')) {
        return int.parse(str.substring(2), radix: 16);
      }
      final value = double.parse(str);
      return (value <= 1.0 ? value * 255 : value).round();
    }

    test('LaunchImage.imageset maps 1x/2x/3x to opaque properly sized RGB PNGs', () {
      const imagesetBase = 'Runner/Assets.xcassets/LaunchImage.imageset';
      final contentsFile = resolveIosFile('$imagesetBase/Contents.json');
      expect(contentsFile.existsSync(), isTrue);

      final contents = jsonDecode(contentsFile.readAsStringSync()) as Map<String, dynamic>;
      final images = (contents['images'] as List).cast<Map<String, dynamic>>();

      const expected = <String, ({String filename, int size})>{
        '1x': (filename: 'LaunchImage.png', size: 120),
        '2x': (filename: 'LaunchImage@2x.png', size: 240),
        '3x': (filename: 'LaunchImage@3x.png', size: 360),
      };
      const pngSignature = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

      for (final entry in expected.entries) {
        final match = images.firstWhere(
          (img) => img['scale'] == entry.key && img['idiom'] == 'universal',
          orElse: () => fail('Missing universal ${entry.key} entry in LaunchImage Contents.json'),
        );
        expect(match['filename'], equals(entry.value.filename));

        final pngFile = resolveIosFile('$imagesetBase/${entry.value.filename}');
        expect(pngFile.existsSync(), isTrue, reason: 'Missing ${pngFile.path}');

        final bytes = pngFile.readAsBytesSync();
        expect(bytes.length, greaterThan(33), reason: '${entry.value.filename} is too small');
        expect(
          bytes.sublist(0, 8),
          equals(pngSignature),
          reason: '${entry.value.filename} must have valid PNG magic signature',
        );

        final data = ByteData.sublistView(Uint8List.fromList(bytes));
        final width = data.getUint32(16, Endian.big);
        final height = data.getUint32(20, Endian.big);
        final bitDepth = bytes[24];
        final colorType = bytes[25];

        expect(width, equals(entry.value.size), reason: '${entry.value.filename} width');
        expect(height, equals(entry.value.size), reason: '${entry.value.filename} height');
        expect(bitDepth, equals(8), reason: '${entry.value.filename} bit depth');
        expect(
          colorType,
          equals(2),
          reason: '${entry.value.filename} must be opaque RGB (color type 2, no alpha)',
        );
      }
    });

    test('LaunchBackground.colorset defines Light and Dark sRGB colors matching AppTheme', () {
      final contentsFile = resolveIosFile(
        'Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json',
      );
      expect(contentsFile.existsSync(), isTrue);

      final contents = jsonDecode(contentsFile.readAsStringSync()) as Map<String, dynamic>;
      final colors = (contents['colors'] as List).cast<Map<String, dynamic>>();

      Map<String, dynamic> findEntry({required bool dark}) {
        return colors.firstWhere(
          (entry) {
            if (entry['idiom'] != 'universal') return false;
            final appearances = (entry['appearances'] as List?)?.cast<Map<String, dynamic>>();
            if (!dark) {
              return appearances == null || appearances.isEmpty;
            }
            return appearances != null &&
                appearances.any((a) => a['appearance'] == 'luminosity' && a['value'] == 'dark');
          },
          orElse: () => fail(
            'Missing universal ${dark ? 'dark' : 'light (any appearance)'} entry in LaunchBackground.colorset',
          ),
        );
      }

      void expectMatchesAppThemeColor(Map<String, dynamic> entry, Color expected, String label) {
        final color = entry['color'] as Map<String, dynamic>;
        expect(color['color-space'], equals('srgb'), reason: '$label color-space');
        final components = color['components'] as Map<String, dynamic>;
        final r = parseSrgbComponent(components['red']);
        final g = parseSrgbComponent(components['green']);
        final b = parseSrgbComponent(components['blue']);
        final alpha = double.parse(components['alpha'].toString());

        expect(r, equals((expected.r * 255).round()), reason: '$label red component');
        expect(g, equals((expected.g * 255).round()), reason: '$label green component');
        expect(b, equals((expected.b * 255).round()), reason: '$label blue component');
        expect(alpha, closeTo(1.0, 0.001), reason: '$label alpha component');
      }

      expectMatchesAppThemeColor(findEntry(dark: false), AppTheme.lightBackground, 'light');
      expectMatchesAppThemeColor(findEntry(dark: true), AppTheme.darkBackground, 'dark');
    });

    test('LaunchScreen.storyboard uses LaunchBackground named color and opaque LaunchImage', () {
      final storyboardFile = resolveIosFile('Runner/Base.lproj/LaunchScreen.storyboard');
      expect(storyboardFile.existsSync(), isTrue);

      final xml = storyboardFile.readAsStringSync();
      expect(
        xml.contains('<color key="backgroundColor" name="LaunchBackground"/>'),
        isTrue,
        reason: 'LaunchScreen.storyboard must set backgroundColor to named color LaunchBackground',
      );
      expect(
        xml.contains('<namedColor name="LaunchBackground">'),
        isTrue,
        reason: 'LaunchScreen.storyboard must declare namedColor LaunchBackground in resources',
      );
      expect(
        xml.contains('<image name="LaunchImage" width="120" height="120"/>'),
        isTrue,
        reason: 'LaunchScreen.storyboard must declare LaunchImage at 120x120',
      );
      expect(
        xml.contains('<capability name="Named colors"'),
        isTrue,
        reason: 'LaunchScreen.storyboard must declare the Named colors capability',
      );
      expect(
        RegExp(r'<imageView[^>]*opaque="YES"[^>]*image="LaunchImage"').hasMatch(xml),
        isTrue,
        reason: 'LaunchScreen.storyboard must render LaunchImage with opaque="YES"',
      );
      expect(
        RegExp(
          r'<color[^>]*key="backgroundColor"[^>]*red="1"[^>]*green="1"[^>]*blue="1"',
        ).hasMatch(xml),
        isFalse,
        reason: 'LaunchScreen.storyboard must not use hardcoded white backgroundColor',
      );
    });
  });
}
