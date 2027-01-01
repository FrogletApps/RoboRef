import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/home/screens/changelog_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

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

class _ManifestAssetBundle extends CachingAssetBundle {
  final Map<String, String> assets;
  final Set<String> manifestKeys;
  final List<String> loadedKeys = [];

  _ManifestAssetBundle({
    required this.assets,
    required this.manifestKeys,
  });

  @override
  Future<ByteData> load(String key) async {
    loadedKeys.add(key);
    if (key == 'AssetManifest.bin') {
      final manifest = <Object?, Object?>{
        for (final assetKey in manifestKeys)
          assetKey: <Map<Object?, Object?>>[
            <Object?, Object?>{'asset': assetKey},
          ],
      };
      return const StandardMessageCodec().encodeMessage(manifest)!;
    }
    final value = assets[key];
    if (value == null) {
      throw FlutterError('Unable to load asset: $key');
    }
    final bytes = utf8.encode(value);
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

String getPubspecVersion() {
  final pubspecFile = File('pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    throw StateError('pubspec.yaml not found at ${Directory.current.path}');
  }
  final content = pubspecFile.readAsStringSync();
  final match = RegExp(r'^version:\s*([^\s]+)', multiLine: true).firstMatch(content);
  if (match == null) {
    throw StateError('Could not find version in pubspec.yaml');
  }
  return match.group(1)!.trim();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final currentVersion = getPubspecVersion();
  final calVerRegex = RegExp(r'^\d{4}\.\d{1,2}\.\d{1,2}\+\d+$');

  String extractFirstBulletText(ChangeLogRelease release) {
    final boldMatch = RegExp(r'^[-*]\s+\*\*([^*]+)\*\*', multiLine: true)
        .firstMatch(release.markdownContent);
    if (boldMatch != null) {
      return boldMatch.group(1)!.trim();
    }
    for (final rawLine in release.markdownContent.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        return trimmed.substring(2).trim();
      }
    }
    return release.markdownContent.trim().split('\n').first.trim();
  }

  void expectValidChangelogReleases(List<ChangeLogRelease> releases) {
    expect(releases.isNotEmpty, isTrue, reason: 'Changelog must contain at least one release');
    expect(
      releases.first.isUnreleased || calVerRegex.hasMatch(releases.first.title),
      isTrue,
      reason:
          'Top changelog heading ("${releases.first.title}") must be "Unreleased" or match CalVer YYYY.M.D+build.',
    );

    final stampedReleases = releases.where((r) => !r.isUnreleased).toList();
    expect(
      stampedReleases.isNotEmpty,
      isTrue,
      reason: 'Changelog must contain at least one stamped CalVer release.',
    );

    for (var i = 1; i < releases.length; i++) {
      expect(
        releases[i].isUnreleased,
        isFalse,
        reason: 'Only the top changelog section may be marked Unreleased (found at index $i).',
      );
    }

    for (final release in stampedReleases) {
      expect(
        calVerRegex.hasMatch(release.title),
        isTrue,
        reason: 'Stamped release heading ("${release.title}") must match CalVer YYYY.M.D+build.',
      );
    }
  }

  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'RoboRef',
      packageName: 'app.roboref',
      version: currentVersion.split('+').first,
      buildNumber: currentVersion.contains('+') ? currentVersion.split('+').last : '',
      buildSignature: '',
    );
  });

  group('ChangeLog Parsing & Version Alignment', () {
    test('parses markdown into structured releases', () {
      const sample = '''
# Change Log

## 2026.8.23+1

- **Clean-Slate Rebuild**: Complete ground-up rebuild using Flutter.
- **Venue LAN Sync Priority (`roboref.local`)**: Default connection.
- Simple bullet without bold title.

## 2026.8.20+1

- **Initial Commit**: Project initialized.
''';

      final releases = parseChangeLogReleases(sample);
      expect(releases.length, 2);
      expect(releases[0].title, '2026.8.23+1');
      expect(releases[0].itemCount, 3);
      expect(releases[0].markdownContent.contains('Clean-Slate Rebuild'), isTrue);
      expect(releases[0].markdownContent.contains('roboref.local'), isTrue);

      expect(releases[1].title, '2026.8.20+1');
      expect(releases[1].itemCount, 1);
      expect(releases[1].markdownContent.contains('Initial Commit'), isTrue);
    });

    test('changelog headings follow optional leading Unreleased plus CalVer format', () async {
      final raw = await loadChangeLogMarkdown();
      final releases = parseChangeLogReleases(raw);

      expectValidChangelogReleases(releases);
    });

    test('app/assets/changeLog.md exists and parses valid releases', () {
      final assetFile = File('assets/changeLog.md');
      expect(assetFile.existsSync(), isTrue, reason: 'assets/changeLog.md must exist as the single changelog file');
      final content = assetFile.readAsStringSync();
      final releases = parseChangeLogReleases(content);

      expectValidChangelogReleases(releases);
    });
  });

  group('ChangeLogScreen Widget Tests', () {
    testWidgets('renders release history with top changelog release first', (tester) async {
      tester.view.physicalSize = const Size(800, 6400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final expectedReleases = await tester.runAsync(() => loadChangeLogReleases());
      expect(expectedReleases, isNotNull);
      expect(expectedReleases!.isNotEmpty, isTrue);
      final topRelease = expectedReleases.first;
      final firstStamped = expectedReleases.firstWhere((r) => !r.isUnreleased);
      final topTopic = extractFirstBulletText(topRelease);

      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // 1. Check AppBar
      expect(find.text('Change Log'), findsOneWidget);

      // 2. Check Release History header and verify top release heading (and first stamped release)
      expect(find.text('Release History'), findsOneWidget);
      expect(find.text(topRelease.title), findsOneWidget);
      if (firstStamped.title != topRelease.title) {
        expect(find.text(firstStamped.title), findsOneWidget);
      }

      // 3. Check markdown content from the top release is present
      expect(find.textContaining(topTopic, findRichText: true), findsWidgets);
    });

    testWidgets('filters items when search query is entered', (tester) async {
      tester.view.physicalSize = const Size(800, 6400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final expectedReleases = await tester.runAsync(() => loadChangeLogReleases());
      expect(expectedReleases, isNotNull);
      expect(expectedReleases!.isNotEmpty, isTrue);
      final topRelease = expectedReleases.first;
      final topTopic = extractFirstBulletText(topRelease);

      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Search for specific keyword
      await tester.enterText(find.byType(TextField), 'Theme Improvements');
      await tester.pumpAndSettle();

      expect(find.textContaining('Theme Improvements', findRichText: true), findsWidgets);

      // Search for something non-existent
      await tester.enterText(find.byType(TextField), 'xyznonexistent123');
      await tester.pumpAndSettle();

      expect(find.textContaining('No changelog entries found'), findsOneWidget);
      expect(find.text('Clear search'), findsOneWidget);

      // Clear search
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();

      expect(find.text(topRelease.title), findsOneWidget);
      expect(find.textContaining(topTopic, findRichText: true), findsWidgets);
    });

    testWidgets('renders error view on failed asset load and allows retry', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ChangeLogScreen(
            changelogAssetPath: 'invalid/path/nonexistent.md',
          ),
        ),
      );

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(find.text('Unable to load change log'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('Unreleased Changelog Fragments', () {
    test('parseUnreleasedChangeLog returns null for blank input and parses bullets', () {
      expect(parseUnreleasedChangeLog('   \n\n  '), isNull);
      expect(parseUnreleasedChangeLog('# Unreleased\n\n## Pending\n'), isNull);

      final parsed = parseUnreleasedChangeLog(
        '- **Local Preview**: Shows pending entries.\n- **Search Support**: Filters unreleased items.\n',
      );
      expect(parsed, isNotNull);
      expect(parsed!.title, 'Unreleased');
      expect(parsed.isUnreleased, isTrue);
      expect(parsed.itemCount, 2);
      expect(parsed.markdownContent, contains('Local Preview'));
    });

    test('loadChangeLogReleases prepends Unreleased section when staged asset exists', () async {
      const releasedMarkdown = '# Change Log\n\n## 2026.12.19+395\n\n- **Released**: Shipped item.\n';
      const unreleasedMarkdown = '- **Pending Feature**: Not yet released.\n';

      final withUnreleased = _FakeAssetBundle({
        'assets/changeLog.md': releasedMarkdown,
        kDefaultUnreleasedChangeLogAssetPath: unreleasedMarkdown,
      });

      final releases = await loadChangeLogReleases(bundle: withUnreleased);
      expect(releases.length, 2);
      expect(releases.first.title, 'Unreleased');
      expect(releases.first.isUnreleased, isTrue);
      expect(releases.first.markdownContent, contains('Pending Feature'));
      expect(releases[1].title, '2026.12.19+395');
      expect(releases[1].isUnreleased, isFalse);

      final withoutUnreleased = _FakeAssetBundle({
        'assets/changeLog.md': releasedMarkdown,
      });

      final releasedOnly = await loadChangeLogReleases(bundle: withoutUnreleased);
      expect(releasedOnly.length, 1);
      expect(releasedOnly.first.title, '2026.12.19+395');
      expect(releasedOnly.first.isUnreleased, isFalse);
    });

    testWidgets('renders Unreleased card and Pending badge when staged asset is present', (tester) async {
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '# Change Log\n\n## 2026.12.19+395\n\n- **Shipped Item**: Already live.\n',
        kDefaultUnreleasedChangeLogAssetPath: '- **Draft Change**: Visible locally.\n',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(assetBundle: bundle),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('2026.12.19+395'), findsOneWidget);
      expect(find.textContaining('Draft Change', findRichText: true), findsWidgets);

      final unreleasedY = tester.getTopLeft(find.text('Unreleased')).dy;
      final releasedY = tester.getTopLeft(find.text('2026.12.19+395')).dy;
      expect(unreleasedY, lessThan(releasedY));

      // Search filters unreleased entries while preserving Pending badge
      await tester.enterText(find.byType(TextField), 'Draft Change');
      await tester.pumpAndSettle();
      expect(find.text('Unreleased'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('2026.12.19+395'), findsNothing);
    });

    testWidgets('omits Unreleased card and Pending badge when staged asset is absent', (tester) async {
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '# Change Log\n\n## 2026.12.19+395\n\n- **Shipped Item**: Already live.\n',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(assetBundle: bundle),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('2026.12.19+395'), findsOneWidget);
    });

    test('loadChangeLogReleases omits staged unreleased fragments in production environment', () async {
      const releasedMarkdown = '# Change Log\n\n## 2026.12.19+395\n\n- **Released**: Shipped item.\n';
      const unreleasedMarkdown = '- **Pending Feature**: Not yet released.\n';
      const customUnreleasedPath = 'assets/custom/unreleased.md';

      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': releasedMarkdown,
        kDefaultUnreleasedChangeLogAssetPath: unreleasedMarkdown,
        customUnreleasedPath: unreleasedMarkdown,
      });

      final prodReleases = await loadChangeLogReleases(
        bundle: bundle,
        environment: AppEnvironment.production,
      );
      expect(prodReleases.length, 1);
      expect(prodReleases.first.title, '2026.12.19+395');
      expect(prodReleases.first.isUnreleased, isFalse);

      final prodExplicitOverride = await loadChangeLogReleases(
        bundle: bundle,
        unreleasedOverridePath: customUnreleasedPath,
        environment: AppEnvironment.production,
      );
      expect(prodExplicitOverride.length, 1);
      expect(prodExplicitOverride.first.title, '2026.12.19+395');
      expect(prodExplicitOverride.first.isUnreleased, isFalse);

      final localReleases = await loadChangeLogReleases(
        bundle: bundle,
        environment: AppEnvironment.local,
      );
      expect(localReleases.length, 2);
      expect(localReleases.first.isUnreleased, isTrue);

      final testReleases = await loadChangeLogReleases(
        bundle: bundle,
        environment: AppEnvironment.test,
      );
      expect(testReleases.length, 2);
      expect(testReleases.first.isUnreleased, isTrue);
    });

    testWidgets('hides Unreleased card in production even when staged asset exists', (tester) async {
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '# Change Log\n\n## 2026.12.19+395\n\n- **Shipped Item**: Already live.\n',
        kDefaultUnreleasedChangeLogAssetPath: '- **Draft Change**: Should not show in prod.\n',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(
            key: const ValueKey('prod'),
            assetBundle: bundle,
            environment: AppEnvironment.production,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(find.textContaining('Draft Change', findRichText: true), findsNothing);
      expect(find.text('2026.12.19+395'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(
            key: const ValueKey('test'),
            assetBundle: bundle,
            environment: AppEnvironment.test,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.textContaining('Draft Change', findRichText: true), findsWidgets);
    });

    test('parseChangeLogReleases marks ## Unreleased sections as unreleased', () {
      const sample = '''
# Change Log

## unreleased

- **Queued Change**: Waiting for live build.

## 2026.12.20+450

- **Stamped Release**: Live now.
''';

      final releases = parseChangeLogReleases(sample);
      expect(releases.length, 2);
      expect(releases[0].title, 'Unreleased');
      expect(releases[0].isUnreleased, isTrue);
      expect(releases[0].itemCount, 1);
      expect(releases[0].markdownContent, contains('Queued Change'));
      expect(releases[1].title, '2026.12.20+450');
      expect(releases[1].isUnreleased, isFalse);
    });

    test('loadChangeLogReleases shows, merges, and filters ## Unreleased from changeLog.md by environment', () async {
      const changelogWithUnreleased = '''
# Change Log

## Unreleased

- **Merged Item**: From changeLog.md.

## 2026.12.20+450

- **Shipped Item**: Already live.
''';
      const stagedFragment = '- **Local Draft**: From staged asset.\n';

      final bundleWithBoth = _FakeAssetBundle({
        'assets/changeLog.md': changelogWithUnreleased,
        kDefaultUnreleasedChangeLogAssetPath: stagedFragment,
      });

      final localReleases = await loadChangeLogReleases(
        bundle: bundleWithBoth,
        environment: AppEnvironment.local,
      );
      expect(localReleases.length, 2);
      expect(localReleases.first.title, 'Unreleased');
      expect(localReleases.first.isUnreleased, isTrue);
      expect(localReleases.first.itemCount, 2);
      expect(localReleases.first.markdownContent, contains('Merged Item'));
      expect(localReleases.first.markdownContent, contains('Local Draft'));
      expect(localReleases[1].title, '2026.12.20+450');
      expect(localReleases[1].isUnreleased, isFalse);

      final testReleases = await loadChangeLogReleases(
        bundle: _FakeAssetBundle({
          'assets/changeLog.md': changelogWithUnreleased,
        }),
        environment: AppEnvironment.test,
      );
      expect(testReleases.length, 2);
      expect(testReleases.first.isUnreleased, isTrue);
      expect(testReleases.first.markdownContent, contains('Merged Item'));

      final prodReleases = await loadChangeLogReleases(
        bundle: bundleWithBoth,
        environment: AppEnvironment.production,
      );
      expect(prodReleases.length, 1);
      expect(prodReleases.first.title, '2026.12.20+450');
      expect(prodReleases.first.isUnreleased, isFalse);
      expect(prodReleases.first.markdownContent, contains('Shipped Item'));
    });

    testWidgets('renders ## Unreleased from changeLog.md in test and hides it in production', (tester) async {
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '''
# Change Log

## Unreleased

- **Queued Entry**: From changeLog.md.

## 2026.12.20+450

- **Shipped Entry**: Already live.
''',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(
            key: const ValueKey('test-inline-unreleased'),
            assetBundle: bundle,
            environment: AppEnvironment.test,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.textContaining('Queued Entry', findRichText: true), findsWidgets);
      expect(find.text('2026.12.20+450'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(
            key: const ValueKey('prod-inline-unreleased'),
            assetBundle: bundle,
            environment: AppEnvironment.production,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(find.textContaining('Queued Entry', findRichText: true), findsNothing);
      expect(find.text('2026.12.20+450'), findsOneWidget);
    });

    test('parseUnreleasedChangeLog returns null for HTML SPA fallback payload', () {
      const htmlFallback = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <!--
    The path provided below has to start and end with a slash "/" in order for
    it to work correctly.

    For more details:
    * https://developer.mozilla.org/en-US/docs/Web/HTML/Element/base

    This is a placeholder for base href that will be replaced by the value of
    the `--base-href` argument provided to `flutter build`.
  -->
  <base href="/">
  <noscript><style>#roboref-splash{display:none!important;} html,body{overflow:auto;}</style></noscript>
</head>
<body></body>
</html>
''';

      expect(parseUnreleasedChangeLog(htmlFallback), isNull);
    });

    test('loadUnreleasedChangeLogMarkdown and loadChangeLogReleases ignore HTML SPA fallback', () async {
      const htmlFallback = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <!--
    The path provided below has to start and end with a slash "/" in order for
    it to work correctly.
    the `--base-href` argument provided to `flutter build`.
  -->
  <noscript><style>#roboref-splash{display:none!important;}</style></noscript>
</head>
<body></body>
</html>
''';
      const changelogWithUnreleased = '''
# Change Log

## Unreleased

- **Privacy Policy**: Fixed links in the in-app privacy policy not opening.

## 2026.12.27+534

- **Shipped Item**: Already live.
''';

      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': changelogWithUnreleased,
        kDefaultUnreleasedChangeLogAssetPath: htmlFallback,
      });

      final loaded = await loadUnreleasedChangeLogMarkdown(bundle: bundle);
      expect(loaded, isNull);

      final releases = await loadChangeLogReleases(
        bundle: bundle,
        environment: AppEnvironment.test,
      );
      expect(releases.length, 2);
      expect(releases.first.isUnreleased, isTrue);
      expect(releases.first.markdownContent, contains('Privacy Policy'));
      expect(releases.first.markdownContent, isNot(contains('--base-href')));
      expect(releases.first.markdownContent, isNot(contains('The path provided below')));
      expect(releases.first.markdownContent, isNot(contains('noscript')));
    });

    test('loadUnreleasedChangeLogMarkdown skips load when AssetManifest omits asset and loads when present', () async {
      const stagedContent = '- **Draft Feature**: Present in manifest.\n';

      final omittedBundle = _ManifestAssetBundle(
        assets: {
          kDefaultUnreleasedChangeLogAssetPath: stagedContent,
        },
        manifestKeys: {'assets/changeLog.md'},
      );

      expect(await loadUnreleasedChangeLogMarkdown(bundle: omittedBundle), isNull);
      expect(omittedBundle.loadedKeys, isNot(contains(kDefaultUnreleasedChangeLogAssetPath)));

      final includedBundle = _ManifestAssetBundle(
        assets: {
          kDefaultUnreleasedChangeLogAssetPath: stagedContent,
        },
        manifestKeys: {'assets/changeLog.md', kDefaultUnreleasedChangeLogAssetPath},
      );

      expect(await loadUnreleasedChangeLogMarkdown(bundle: includedBundle), stagedContent);
      expect(includedBundle.loadedKeys, contains(kDefaultUnreleasedChangeLogAssetPath));
    });

    testWidgets('ChangeLogScreen ignores HTML SPA fallback in test environment', (tester) async {
      const htmlFallback = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <!--
    The path provided below has to start and end with a slash "/" in order for
    it to work correctly.
    the `--base-href` argument provided to `flutter build`.
  -->
  <noscript><style>#roboref-splash{display:none!important;}</style></noscript>
</head>
<body></body>
</html>
''';
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '''
# Change Log

## Unreleased

- **Queued Entry**: From changeLog.md.

## 2026.12.27+534

- **Shipped Entry**: Already live.
''',
        kDefaultUnreleasedChangeLogAssetPath: htmlFallback,
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeLogScreen(
            assetBundle: bundle,
            environment: AppEnvironment.test,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.textContaining('Queued Entry', findRichText: true), findsWidgets);
      expect(find.textContaining('--base-href', findRichText: true), findsNothing);
      expect(find.textContaining('The path provided below', findRichText: true), findsNothing);
      expect(find.textContaining('noscript', findRichText: true), findsNothing);
    });

    testWidgets('ChangeLogScreen hides Unreleased section when Emulate Live is enabled in test env', (tester) async {
      SharedPreferences.setMockInitialValues({'debug_emulate_live': true});
      final prefs = await SharedPreferences.getInstance();
      final bundle = _FakeAssetBundle({
        'assets/changeLog.md': '''
# Change Log

## Unreleased

- **Queued Entry**: From changeLog.md.

## 2026.12.27+534

- **Shipped Entry**: Already live.
''',
        kDefaultUnreleasedChangeLogAssetPath: '- **Staged Entry**: Should be hidden.',
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.test),
          ],
          child: MaterialApp(
            home: ChangeLogScreen(assetBundle: bundle),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unreleased'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(find.textContaining('Queued Entry', findRichText: true), findsNothing);
      expect(find.textContaining('Staged Entry', findRichText: true), findsNothing);
      expect(find.textContaining('Shipped Entry', findRichText: true), findsWidgets);
    });
  });
}
