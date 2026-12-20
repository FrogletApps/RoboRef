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
