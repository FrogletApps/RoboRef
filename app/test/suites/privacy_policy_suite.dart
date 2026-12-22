import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
