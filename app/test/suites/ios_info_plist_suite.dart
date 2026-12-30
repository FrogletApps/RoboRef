import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roboref/core/utils/sku_utils.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

String? _extractPlistStringValue(String plistContent, String key) {
  final pattern = RegExp(
    '<key>${RegExp.escape(key)}</key>\\s*<string>([\\s\\S]*?)</string>',
  );
  return pattern.firstMatch(plistContent)?.group(1)?.trim();
}

bool _isRfc1918Host(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  final octets = parts.map(int.tryParse).toList();
  if (octets.any((o) => o == null || o < 0 || o > 255)) return false;
  final first = octets[0]!;
  final second = octets[1]!;
  return first == 10 ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 192 && second == 168);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('iOS Info.plist Local Network Privacy Configuration', () {
    test('declares clear NSLocalNetworkUsageDescription without debug Bonjour entries', () {
      final plistFile = File('ios/Runner/Info.plist');
      expect(
        plistFile.existsSync(),
        isTrue,
        reason: 'ios/Runner/Info.plist must exist',
      );

      final content = plistFile.readAsStringSync();
      final localNetworkDesc = _extractPlistStringValue(
        content,
        'NSLocalNetworkUsageDescription',
      );

      expect(localNetworkDesc, isNotNull);
      expect(localNetworkDesc, isNotEmpty);
      expect(localNetworkDesc!.toLowerCase(), contains('local network'));
      expect(localNetworkDesc.toLowerCase(), contains('sync server'));
      expect(localNetworkDesc, contains('roboref.local'));

      expect(
        _extractPlistStringValue(content, 'NSCameraUsageDescription'),
        isNotEmpty,
      );
      expect(
        _extractPlistStringValue(content, 'NSPhotoLibraryUsageDescription'),
        isNotEmpty,
      );

      expect(content, isNot(contains('_dartobservatory._tcp')));
      expect(content, isNot(contains('NSBonjourServices')));
    });

    test('enables FlutterDeepLinkingEnabled in iOS Info.plist', () {
      final content = File('ios/Runner/Info.plist').readAsStringSync();
      expect(
        RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<true\s*/>').hasMatch(content),
        isTrue,
        reason: 'ios/Runner/Info.plist must set FlutterDeepLinkingEnabled to true',
      );
    });

    test('configures iOS Associated Domains entitlements for roboref.app and test.roboref.app', () {
      final entitlementsFile = File('ios/Runner/Runner.entitlements');
      expect(entitlementsFile.existsSync(), isTrue);
      final entitlements = entitlementsFile.readAsStringSync();
      expect(entitlements, contains('com.apple.developer.associated-domains'));
      expect(entitlements, contains('<string>applinks:roboref.app</string>'));
      expect(entitlements, contains('<string>applinks:test.roboref.app</string>'));

      final pbxproj = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      final matches = RegExp(
        r'CODE_SIGN_ENTITLEMENTS\s*=\s*Runner/Runner\.entitlements;',
      ).allMatches(pbxproj).length;
      expect(
        matches,
        equals(3),
        reason: 'Debug, Profile, and Release Runner build configurations must reference Runner.entitlements',
      );
      expect(pbxproj, contains('Runner.entitlements'));
    });
  });

  group('Android App Links Configuration', () {
    test('enables flutter_deeplinking_enabled and autoVerify intent filters for roboref.app and test.roboref.app', () {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(manifestFile.existsSync(), isTrue);
      final manifest = manifestFile.readAsStringSync();

      expect(
        RegExp(
          r'android:name="flutter_deeplinking_enabled"\s+android:value="true"',
        ).hasMatch(manifest),
        isTrue,
        reason: 'AndroidManifest.xml must explicitly enable flutter_deeplinking_enabled',
      );

      final autoVerifyFilters = RegExp(
        r'<intent-filter\s+android:autoVerify="true">([\s\S]*?)</intent-filter>',
      ).allMatches(manifest).map((m) => m.group(1)!).toList();

      expect(
        autoVerifyFilters.length,
        equals(2),
        reason: 'Expected separate autoVerify intent filters for roboref.app and test.roboref.app',
      );

      for (final host in ['roboref.app', 'test.roboref.app']) {
        final filter = autoVerifyFilters.firstWhere(
          (body) => RegExp(
            'android:scheme="https"\\s+android:host="${RegExp.escape(host)}"',
          ).hasMatch(body),
          orElse: () => '',
        );
        expect(filter, isNotEmpty, reason: 'Missing autoVerify intent filter for $host');
        expect(filter, contains('android.intent.action.VIEW'));
        expect(filter, contains('android.intent.category.DEFAULT'));
        expect(filter, contains('android.intent.category.BROWSABLE'));
        expect(filter, isNot(contains('android:path=""')));
        expect(filter, isNot(contains('android:pathPrefix=""')));
        expect(filter, isNot(contains('android:pathPattern=""')));
      }
    });

    test('declares VIEW intent queries for https, http, and mailto schemes', () {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(manifestFile.existsSync(), isTrue);
      final manifest = manifestFile.readAsStringSync();

      final queriesMatch = RegExp(r'<queries>([\s\S]*?)</queries>').firstMatch(manifest);
      expect(queriesMatch, isNotNull, reason: 'AndroidManifest.xml must declare a <queries> block');
      final queriesBody = queriesMatch!.group(1)!;

      for (final scheme in ['https', 'http', 'mailto']) {
        final hasSchemeQuery = RegExp(
          '<intent>[\\s\\S]*?android:name="android\\.intent\\.action\\.VIEW"[\\s\\S]*?android:scheme="$scheme"[\\s\\S]*?</intent>',
        ).hasMatch(queriesBody);
        expect(
          hasSchemeQuery,
          isTrue,
          reason: 'AndroidManifest.xml <queries> must declare ACTION_VIEW intent for $scheme',
        );
      }
    });
  });

  group('Cold Launch Local Network Safety', () {
    test('defaults to cloud server on cold launch and only hits LAN after explicit selection', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final requestedUris = <Uri>[];
      final mockClient = MockClient((request) async {
        requestedUris.add(request.url);
        return http.Response(
          '{"status":"ok","name":"RoboRef Cloud","version":"1.0.0"}',
          200,
        );
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          syncSettingsEnvironmentProvider.overrideWithValue(AppEnvironment.production),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      final initialState = container.read(syncSettingsProvider);
      expect(initialState.serverUrl, equals('https://roboref.app'));

      await Future<void>.delayed(Duration.zero);

      expect(requestedUris, isNotEmpty);
      for (final uri in requestedUris) {
        final host = uri.host.toLowerCase();
        expect(uri.scheme, equals('https'));
        expect(host, equals('roboref.app'));
        expect(host.endsWith('.local'), isFalse);
        expect(_isRfc1918Host(host), isFalse);
      }

      final coldLaunchCount = requestedUris.length;
      container
          .read(syncSettingsProvider.notifier)
          .setServerUrl('http://roboref.local:8080');
      await Future<void>.delayed(Duration.zero);

      final postSelectionUris = requestedUris.skip(coldLaunchCount).toList();
      expect(
        postSelectionUris.any((uri) => uri.host.toLowerCase() == 'roboref.local'),
        isTrue,
      );
    });
  });
}
