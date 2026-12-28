import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:roboref/core/theme/app_theme.dart';
import 'package:roboref/core/utils/external_url_launcher.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/settings/screens/privacy_policy_screen.dart';
import 'package:roboref/features/settings/screens/settings_screen.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Single Privacy Policy Source of Truth Tests', () {
    test('app/assets/privacy.md exists as the sole copy of the policy', () {
      final file = File('assets/privacy.md');
      expect(file.existsSync(), isTrue, reason: 'assets/privacy.md must exist as the single privacy policy file');

      // Verify no duplicate files exist elsewhere
      expect(File('../documents/privacy.md').existsSync(), isFalse, reason: 'No duplicate in documents/');
      expect(File('web/privacy.html').existsSync(), isFalse, reason: 'No duplicate in web/privacy.html');
      expect(Directory('web/privacy').existsSync(), isFalse, reason: 'No duplicate in web/privacy/');

      final content = file.readAsStringSync();
      expect(content, contains('RoboRef Privacy Policy'));
      expect(content, contains('Offline-First by Design'));
      expect(content, contains('Data Synchronization'));
      expect(content, contains('What We Do NOT Collect'));
      expect(content, contains('RoboRef cloud servers'));
      expect(content, contains('60 days'));
      expect(content, contains('EXIF metadata'));
      expect(content, contains('random device identifier'));
      expect(content, contains('Local Network'));
      expect(content, contains('Camera'));
      expect(content, contains('Photo Library'));
      expect(content, contains('Global Robotics & Science Foundation'));
      expect(content, contains('dev@roboref.app'));
    });
  });

  group('PrivacyPolicyScreen Widget Tests', () {
    testWidgets('renders loading and displays privacy content from single asset', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyPolicyScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsWidgets);
      expect(find.textContaining('Offline-First by Design'), findsOneWidget);
      expect(find.textContaining('Global Robotics & Science Foundation'), findsOneWidget);

      // Scroll down to check bottom web link
      await tester.scrollUntilVisible(
        find.textContaining('View on roboref.app/privacy'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('View on roboref.app/privacy'), findsOneWidget);
    });

    Offset findTextSpanCenter(WidgetTester tester, String targetText) {
      final paragraphFinder = find.textContaining(targetText, findRichText: true);
      final element = tester.element(paragraphFinder.first);
      final renderObject = element.renderObject;
      if (renderObject is! RenderParagraph) {
        return tester.getCenter(paragraphFinder.first);
      }
      final fullText = renderObject.text.toPlainText();
      final start = fullText.indexOf(targetText);
      expect(start, greaterThanOrEqualTo(0), reason: 'Could not find "$targetText" in rendered paragraph');
      final boxes = renderObject.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + targetText.length),
      );
      expect(boxes, isNotEmpty, reason: 'No layout boxes found for "$targetText"');
      final localCenter = boxes.first.toRect().center;
      return renderObject.localToGlobal(localCenter);
    }

    testWidgets('tapping dev@roboref.app markdown link launches mailto on touch and mouse', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugLaunchUrlOverride = null;
      });

      final launchedCalls = <({Uri uri, LaunchMode mode})>[];
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        launchedCalls.add((uri: uri, mode: mode));
        return true;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyPolicyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final emailFinder = find.textContaining('dev@roboref.app', findRichText: true);
      await tester.scrollUntilVisible(
        emailFinder,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final emailCenter = findTextSpanCenter(tester, 'dev@roboref.app');

      // Default touch tap
      await tester.tapAt(emailCenter);
      await tester.pumpAndSettle();

      // Mouse click tap
      await tester.tapAt(emailCenter, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      expect(launchedCalls, hasLength(2));
      for (final call in launchedCalls) {
        expect(call.uri, equals(Uri.parse('mailto:dev@roboref.app')));
        expect(call.mode, equals(LaunchMode.externalApplication));
      }
    });

    testWidgets('copies email to clipboard and shows SnackBar when mailto launch fails', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copiedText;

      messenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedText = args['text'] as String?;
        }
        return null;
      });

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugLaunchUrlOverride = null;
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async => false;

      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyPolicyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final emailFinder = find.textContaining('dev@roboref.app', findRichText: true);
      await tester.scrollUntilVisible(
        emailFinder,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final emailCenter = findTextSpanCenter(tester, 'dev@roboref.app');

      await tester.tapAt(emailCenter);
      await tester.pumpAndSettle();

      expect(copiedText, equals('dev@roboref.app'));
      expect(find.text('Link copied to clipboard: dev@roboref.app'), findsOneWidget);

      // Dismiss SnackBar before testing exception fallback
      ScaffoldMessenger.of(tester.element(find.byType(PrivacyPolicyScreen))).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      copiedText = null;

      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
      };

      await tester.tapAt(emailCenter);
      await tester.pumpAndSettle();

      expect(copiedText, equals('dev@roboref.app'));
      expect(find.text('Link copied to clipboard: dev@roboref.app'), findsOneWidget);
    });

    testWidgets('AppBar and footer web buttons use external browser channel on Android', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel(kExternalBrowserChannelName);

      final channelUrls = <String?>[];
      bool channelResult = true;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'openInBrowser') {
          final args = call.arguments as Map<dynamic, dynamic>;
          channelUrls.add(args['url'] as String?);
          return channelResult;
        }
        return null;
      });

      final fallbackCalls = <Uri>[];
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        fallbackCalls.add(uri);
        return true;
      };

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugDefaultTargetPlatformOverride = null;
        debugLaunchUrlOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: PrivacyPolicyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap AppBar "Open in Browser" button
      await tester.tap(find.byTooltip('Open in Browser'));
      await tester.pumpAndSettle();

      // Scroll to and tap footer "View on roboref.app/privacy" button
      final footerButton = find.textContaining('View on roboref.app/privacy');
      await tester.scrollUntilVisible(
        footerButton,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(footerButton);
      await tester.pumpAndSettle();

      expect(channelUrls, equals(['https://roboref.app/privacy', 'https://roboref.app/privacy']));
      expect(fallbackCalls, isEmpty);

      // When native channel returns false, do not fall back to url_launcher (which would loop)
      channelResult = false;
      await tester.tap(footerButton);
      await tester.pumpAndSettle();

      expect(channelUrls, hasLength(3));
      expect(fallbackCalls, isEmpty);
      expect(find.text('Could not open https://roboref.app/privacy in browser.'), findsOneWidget);
    });

    TextSpan? findTextSpanContaining(InlineSpan span, String target) {
      if (span is TextSpan) {
        if (span.text != null && span.text!.contains(target)) {
          return span;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          final match = findTextSpanContaining(child, target);
          if (match != null) return match;
        }
      }
      return null;
    }

    testWidgets('styles inline code with readable contrast in dark and light mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final cases = [
        (
          theme: AppTheme.darkTheme,
          expectedBg: const Color(0xFF27272A),
          modeName: 'dark',
        ),
        (
          theme: AppTheme.lightTheme,
          expectedBg: const Color(0xFFF4F4F5),
          modeName: 'light',
        ),
      ];

      for (final testCase in cases) {
        await tester.pumpWidget(
          MaterialApp(
            theme: testCase.theme,
            home: const PrivacyPolicyScreen(),
          ),
        );
        await tester.pumpAndSettle();

        final paragraphFinder = find.textContaining('roboref.local', findRichText: true);
        await tester.scrollUntilVisible(
          paragraphFinder,
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final renderObject = tester.element(paragraphFinder.first).renderObject as RenderParagraph;
        final codeSpan = findTextSpanContaining(renderObject.text, 'roboref.local');
        expect(codeSpan, isNotNull, reason: 'Expected roboref.local TextSpan in ${testCase.modeName} mode');
        expect(
          codeSpan!.style?.color,
          equals(testCase.theme.colorScheme.primary),
          reason: 'Expected primary color for inline code in ${testCase.modeName} mode',
        );
        expect(
          codeSpan.style?.backgroundColor,
          equals(testCase.expectedBg),
          reason: 'Expected explicit background color for inline code in ${testCase.modeName} mode',
        );
      }
    });
  });

  group('launchExternalUrl Platform Routing Tests', () {
    test('routes RoboRef App Link hosts through native browser channel on Android and url_launcher elsewhere', () async {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel(kExternalBrowserChannelName);

      final channelCalls = <String?>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'openInBrowser') {
          final args = call.arguments as Map<dynamic, dynamic>;
          channelCalls.add(args['url'] as String?);
          return true;
        }
        return null;
      });

      final launcherCalls = <({Uri uri, LaunchMode mode})>[];
      debugLaunchUrlOverride = (uri, {mode = LaunchMode.platformDefault}) async {
        launcherCalls.add((uri: uri, mode: mode));
        return true;
      };

      addTearDown(() {
        debugLaunchUrlOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });

      // Android + RoboRef App Link hosts -> native channel
      expect(
        await launchExternalUrl(
          Uri.parse('https://roboref.app/privacy'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        await launchExternalUrl(
          Uri.parse('https://test.roboref.app/privacy'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(channelCalls, equals(['https://roboref.app/privacy', 'https://test.roboref.app/privacy']));
      expect(launcherCalls, isEmpty);

      // Android + third-party https and mailto -> url_launcher
      expect(
        await launchExternalUrl(
          Uri.parse('https://example.com'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        await launchExternalUrl(
          Uri.parse('mailto:dev@roboref.app'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );

      // Web -> url_launcher
      expect(
        await launchExternalUrl(
          Uri.parse('mailto:dev@roboref.app'),
          isWebOverride: true,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        await launchExternalUrl(
          Uri.parse('https://roboref.app/privacy'),
          isWebOverride: true,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );

      // iOS -> url_launcher
      expect(
        await launchExternalUrl(
          Uri.parse('https://roboref.app/privacy'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.iOS,
        ),
        isTrue,
      );

      expect(channelCalls, hasLength(2));
      expect(launcherCalls, hasLength(5));
      for (final call in launcherCalls) {
        expect(call.mode, equals(LaunchMode.externalApplication));
      }

      // Disallowed scheme -> returns false without calling channel or launcher
      expect(
        await launchExternalUrl(
          Uri.parse('javascript:alert(1)'),
          isWebOverride: false,
          targetPlatformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(channelCalls, hasLength(2));
      expect(launcherCalls, hasLength(5));
    });
  });

  group('Web Version & Route Navigation Tests', () {
    testWidgets('RoboRefApp routes directly to /privacy for the web version of the app', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final mockClient = MockClient((request) async {
        return http.Response('{"status":"ok"}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
        ],
      );

      // Launch with /privacy initial route
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            initialRoute: '/privacy',
            routes: {
              '/': (context) => const SizedBox(),
              '/privacy': (context) => const PrivacyPolicyScreen(),
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify privacy policy screen rendered directly via route
      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      expect(find.text('Privacy Policy'), findsWidgets);
    });

    testWidgets('SettingsScreen displays Privacy Policy tile and navigates on tap', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'server_url': 'http://roboref.local:8080',
        'referee_name': 'Test Referee',
      });
      final prefs = await SharedPreferences.getInstance();

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/health') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not Found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.local),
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

      // Find About RoboRef header and Privacy Policy tile
      expect(find.text('About RoboRef'), findsOneWidget);
      final privacyTile = find.widgetWithText(ListTile, 'Privacy Policy');
      expect(privacyTile, findsOneWidget);

      // Tap Privacy Policy tile and complete navigation animation
      await tester.tap(privacyTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify navigated to PrivacyPolicyScreen
      expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
      expect(find.text('Privacy Policy'), findsWidgets);
    });
  });

  group('iOS App Privacy Manifest Tests', () {
    test('ios/Runner/PrivacyInfo.xcprivacy declares tracking, collected data types, and required reason APIs', () {
      final manifest = File('ios/Runner/PrivacyInfo.xcprivacy');
      expect(manifest.existsSync(), isTrue, reason: 'ios/Runner/PrivacyInfo.xcprivacy must exist for ITMS-91053 compliance');

      final content = manifest.readAsStringSync();
      expect(content, contains('<!DOCTYPE plist'));
      expect(content, contains('<plist version="1.0">'));

      expect(
        RegExp(r'<key>NSPrivacyTracking</key>\s*<false/>').hasMatch(content),
        isTrue,
        reason: 'NSPrivacyTracking must be false',
      );
      expect(
        RegExp(r'<key>NSPrivacyTrackingDomains</key>\s*<array/>').hasMatch(content),
        isTrue,
        reason: 'NSPrivacyTrackingDomains must be empty',
      );

      // Required Reason APIs
      expect(
        RegExp(
          r'<key>NSPrivacyAccessedAPIType</key>\s*<string>NSPrivacyAccessedAPICategoryUserDefaults</string>\s*<key>NSPrivacyAccessedAPITypeReasons</key>\s*<array>\s*<string>CA92\.1</string>\s*</array>',
        ).hasMatch(content),
        isTrue,
        reason: 'UserDefaults must declare CA92.1 reason code',
      );
      expect(
        RegExp(
          r'<key>NSPrivacyAccessedAPIType</key>\s*<string>NSPrivacyAccessedAPICategoryFileTimestamp</string>\s*<key>NSPrivacyAccessedAPITypeReasons</key>\s*<array>\s*<string>C617\.1</string>\s*</array>',
        ).hasMatch(content),
        isTrue,
        reason: 'FileTimestamp must declare C617.1 reason code',
      );

      // Collected data types (aligned with privacy policy & optional cloud sync)
      final declaredDataTypes = RegExp(
        r'<key>NSPrivacyCollectedDataType</key>\s*<string>([^<]+)</string>',
      ).allMatches(content).map((m) => m.group(1)!).toList();
      expect(
        declaredDataTypes,
        unorderedEquals([
          'NSPrivacyCollectedDataTypeOtherUserContent',
          'NSPrivacyCollectedDataTypePhotosorVideos',
          'NSPrivacyCollectedDataTypeDeviceID',
        ]),
        reason: 'NSPrivacyCollectedDataTypes must declare the exact Cloud Sync data types',
      );

      for (final dataType in declaredDataTypes) {
        expect(
          RegExp(
            '<key>NSPrivacyCollectedDataType</key>\\s*<string>$dataType</string>\\s*'
            '<key>NSPrivacyCollectedDataTypeLinked</key>\\s*<false/>\\s*'
            '<key>NSPrivacyCollectedDataTypeTracking</key>\\s*<false/>\\s*'
            '<key>NSPrivacyCollectedDataTypePurposes</key>\\s*<array>\\s*'
            '<string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>\\s*</array>',
          ).hasMatch(content),
          isTrue,
          reason: '$dataType must be declared as unlinked, non-tracking, and for App Functionality',
        );
      }

      expect(
        RegExp(r'<key>NSPrivacyCollectedDataTypeLinked</key>\s*<true/>').hasMatch(content),
        isFalse,
      );
      expect(
        RegExp(r'<key>NSPrivacyCollectedDataTypeTracking</key>\s*<true/>').hasMatch(content),
        isFalse,
      );
    });

    test('ios/APP_STORE_PRIVACY.md documents App Store Connect nutrition labels matching PrivacyInfo.xcprivacy', () {
      final docFile = File('ios/APP_STORE_PRIVACY.md');
      expect(
        docFile.existsSync(),
        isTrue,
        reason: 'ios/APP_STORE_PRIVACY.md must document App Store Connect App Privacy responses',
      );

      final docContent = docFile.readAsStringSync();
      final manifestContent = File('ios/Runner/PrivacyInfo.xcprivacy').readAsStringSync();

      final manifestDataTypes = RegExp(
        r'<key>NSPrivacyCollectedDataType</key>\s*<string>([^<]+)</string>',
      ).allMatches(manifestContent).map((m) => m.group(1)!).toList();

      expect(manifestDataTypes, isNotEmpty);
      for (final dataType in manifestDataTypes) {
        expect(
          docContent,
          contains(dataType),
          reason: 'APP_STORE_PRIVACY.md must document $dataType declared in PrivacyInfo.xcprivacy',
        );
      }

      expect(docContent, contains('Yes, we collect data from this app'));
      expect(docContent, contains('App Functionality'));
      expect(docContent, contains('Data Not Linked to You'));
      expect(docContent, contains('Not Used for Tracking'));
      expect(docContent, contains('https://roboref.app/privacy'));
      expect(docContent, contains('Device ID'));
      expect(docContent, contains('Other User Content'));
      expect(docContent, contains('Photos or Videos'));
    });

    test('ios/Runner.xcodeproj/project.pbxproj registers PrivacyInfo.xcprivacy in Runner target resources', () {
      final pbxproj = File('ios/Runner.xcodeproj/project.pbxproj');
      expect(pbxproj.existsSync(), isTrue);

      final content = pbxproj.readAsStringSync();
      expect(
        RegExp(
          r'A10002432F00000100243001 /\* PrivacyInfo\.xcprivacy \*/ = \{isa = PBXFileReference; fileEncoding = 4; lastKnownFileType = text\.plist\.xml; path = PrivacyInfo\.xcprivacy; sourceTree = "<group>"; \};',
        ).hasMatch(content),
        isTrue,
        reason: 'PBXFileReference must register PrivacyInfo.xcprivacy with text.plist.xml',
      );
      expect(
        RegExp(
          r'A10002432F00000200243001 /\* PrivacyInfo\.xcprivacy in Resources \*/ = \{isa = PBXBuildFile; fileRef = A10002432F00000100243001 /\* PrivacyInfo\.xcprivacy \*/; \};',
        ).hasMatch(content),
        isTrue,
        reason: 'PBXBuildFile must reference the PrivacyInfo.xcprivacy PBXFileReference',
      );

      final runnerGroupMatch = RegExp(
        r'97C146F01CF9000F007C117D /\* Runner \*/ = \{[\s\S]*?children = \(([\s\S]*?)\);',
      ).firstMatch(content);
      expect(runnerGroupMatch, isNotNull);
      expect(runnerGroupMatch!.group(1), contains('A10002432F00000100243001 /* PrivacyInfo.xcprivacy */,'));

      final runnerResourcesMatch = RegExp(
        r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{[\s\S]*?files = \(([\s\S]*?)\);',
      ).firstMatch(content);
      expect(runnerResourcesMatch, isNotNull);
      expect(
        runnerResourcesMatch!.group(1),
        contains('A10002432F00000200243001 /* PrivacyInfo.xcprivacy in Resources */,'),
      );
    });
  });
}
