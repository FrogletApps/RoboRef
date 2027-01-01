import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:http/http.dart' as http;

import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/server_info_sanitizer.dart';
import '../../../core/utils/sku_utils.dart';

const String kLocalSyncServerUrl = 'http://localhost:8080';
const String kTestSyncServerUrl = 'https://test.roboref.app';
const String kLiveSyncServerUrl = 'https://roboref.app';

enum SyncServerPreset {
  local,
  test,
  live,
  custom,
}

String? urlForSyncServerPreset(SyncServerPreset preset) {
  switch (preset) {
    case SyncServerPreset.local:
      return kLocalSyncServerUrl;
    case SyncServerPreset.test:
      return kTestSyncServerUrl;
    case SyncServerPreset.live:
      return kLiveSyncServerUrl;
    case SyncServerPreset.custom:
      return null;
  }
}

SyncServerPreset detectSyncServerPreset(String rawUrl) {
  final clean = normalizeServerBaseUrl(rawUrl).toLowerCase();
  if (clean == 'http://localhost:8080' || clean == 'https://localhost:8080') {
    return SyncServerPreset.local;
  }
  if (clean == 'https://test.roboref.app' || clean == 'http://test.roboref.app') {
    return SyncServerPreset.test;
  }
  if (clean == 'https://roboref.app' || clean == 'http://roboref.app') {
    return SyncServerPreset.live;
  }
  return SyncServerPreset.custom;
}

enum ServerConnectionStatus {
  unknown,
  connectedLocal,
  connectedCloud,
  unreachable,
}

class ServerHealthResult {
  final bool isSuccess;
  final ServerConnectionStatus status;
  final String message;
  final int? statusCode;
  final Duration? latency;
  final String? serverName;
  final String? serverVersion;
  final String? serverEnvironment;

  const ServerHealthResult({
    required this.isSuccess,
    required this.status,
    required this.message,
    this.statusCode,
    this.latency,
    this.serverName,
    this.serverVersion,
    this.serverEnvironment,
  });
}

String normalizeServerBaseUrl(String rawUrl) {
  var url = rawUrl.trim();
  if (url.isEmpty) return '';
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'http://$url';
  }
  url = url.replaceAll(RegExp(r'/+$'), '');
  if (url.endsWith('/api/health')) {
    url = url.substring(0, url.length - '/api/health'.length);
  } else if (url.endsWith('/api/version')) {
    url = url.substring(0, url.length - '/api/version'.length);
  }
  return url;
}

Uri? buildHealthCheckUri(String rawUrl) {
  final base = normalizeServerBaseUrl(rawUrl);
  if (base.isEmpty) return null;
  return Uri.tryParse('$base/api/health');
}

Uri? buildVersionUri(String rawUrl) {
  final base = normalizeServerBaseUrl(rawUrl);
  if (base.isEmpty) return null;
  return Uri.tryParse('$base/api/version');
}

/// Resolves the default sync server URL based on persistent storage or active environment.
String resolveDefaultServerUrl({
  SharedPreferences? prefs,
  AppEnvironment? environment,
  String? webOrigin,
  bool isWeb = kIsWeb,
  String? sku,
}) {
  if (sku != null && sku.trim().isNotEmpty) {
    final cleanSku = sku.trim().toUpperCase();
    final eventStored = prefs?.getString('server_url_$cleanSku');
    if (eventStored != null && eventStored.trim().isNotEmpty) {
      return eventStored.trim();
    }
  }

  final stored = prefs?.getString('server_url');
  if (stored != null && stored.trim().isNotEmpty) {
    return stored.trim();
  }

  final env = environment ?? getAppEnvironment();
  switch (env) {
    case AppEnvironment.local:
      return 'http://localhost:8080';
    case AppEnvironment.test:
      if (isWeb) {
        try {
          final origin = webOrigin ?? (Uri.base.origin.startsWith('http') ? Uri.base.origin : null);
          if (origin != null && (origin.contains('test.') || origin.contains('workers.dev'))) {
            return origin;
          }
        } catch (_) {}
      }
      return 'https://test.roboref.app';
    case AppEnvironment.production:
      if (isWeb) {
        try {
          final origin = webOrigin ?? (Uri.base.origin.startsWith('http') ? Uri.base.origin : null);
          if (origin != null &&
              !origin.contains('localhost') &&
              !origin.contains('127.0.0.1') &&
              !origin.endsWith('.local')) {
            return origin;
          }
        } catch (_) {}
      }
      return 'https://roboref.app';
  }
}

class SyncSettingsState {
  static const Object _unset = Object();

  final String currentSku;
  final String refereeName;
  final String deviceId;
  final String serverUrl;
  final bool isSyncing;
  final String? lastSyncTime;
  final String? lastError;
  final ServerConnectionStatus connectionStatus;
  final String? lastConnectionMessage;
  final bool? lastConnectionSuccess;
  final bool experimentalFeaturesEnabled;
  final bool showLanguageToggleEnabled;
  final bool emulateIosEnabled;
  final bool emulateLiveEnabled;
  final bool ugcTermsAccepted;
  final int defaultEscalateToDqThreshold;
  final String? serverName;
  final String? serverVersion;
  final String? serverEnvironment;

  SyncSettingsState({
    required this.currentSku,
    required this.refereeName,
    required this.deviceId,
    required this.serverUrl,
    this.isSyncing = false,
    this.lastSyncTime,
    this.lastError,
    this.connectionStatus = ServerConnectionStatus.unknown,
    this.lastConnectionMessage,
    this.lastConnectionSuccess,
    this.experimentalFeaturesEnabled = false,
    this.showLanguageToggleEnabled = false,
    this.emulateIosEnabled = false,
    this.emulateLiveEnabled = false,
    this.ugcTermsAccepted = false,
    this.defaultEscalateToDqThreshold = kDefaultEscalateToDqThreshold,
    this.serverName,
    this.serverVersion,
    this.serverEnvironment,
  });

  SyncSettingsState copyWith({
    String? currentSku,
    String? refereeName,
    String? deviceId,
    String? serverUrl,
    bool? isSyncing,
    String? lastSyncTime,
    String? lastError,
    ServerConnectionStatus? connectionStatus,
    String? lastConnectionMessage,
    bool? lastConnectionSuccess,
    bool? experimentalFeaturesEnabled,
    bool? showLanguageToggleEnabled,
    bool? emulateIosEnabled,
    bool? emulateLiveEnabled,
    bool? ugcTermsAccepted,
    int? defaultEscalateToDqThreshold,
    Object? serverName = _unset,
    Object? serverVersion = _unset,
    Object? serverEnvironment = _unset,
  }) {
    return SyncSettingsState(
      currentSku: currentSku ?? this.currentSku,
      refereeName: refereeName ?? this.refereeName,
      deviceId: deviceId ?? this.deviceId,
      serverUrl: serverUrl ?? this.serverUrl,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      lastError: lastError,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      lastConnectionMessage: lastConnectionMessage ?? this.lastConnectionMessage,
      lastConnectionSuccess: lastConnectionSuccess ?? this.lastConnectionSuccess,
      experimentalFeaturesEnabled:
          experimentalFeaturesEnabled ?? this.experimentalFeaturesEnabled,
      showLanguageToggleEnabled:
          showLanguageToggleEnabled ?? this.showLanguageToggleEnabled,
      emulateIosEnabled: emulateIosEnabled ?? this.emulateIosEnabled,
      emulateLiveEnabled: emulateLiveEnabled ?? this.emulateLiveEnabled,
      ugcTermsAccepted: ugcTermsAccepted ?? this.ugcTermsAccepted,
      defaultEscalateToDqThreshold:
          defaultEscalateToDqThreshold ?? this.defaultEscalateToDqThreshold,
      serverName: identical(serverName, _unset)
          ? this.serverName
          : serverName as String?,
      serverVersion: identical(serverVersion, _unset)
          ? this.serverVersion
          : serverVersion as String?,
      serverEnvironment: identical(serverEnvironment, _unset)
          ? this.serverEnvironment
          : serverEnvironment as String?,
    );
  }
}

class SyncSettingsNotifier extends Notifier<SyncSettingsState> {
  static const String defaultEscalateToDqPrefKey = 'default_escalate_to_dq_threshold';

  final http.Client? _customHttpClient;
  final AppEnvironment? _customEnvironment;

  SyncSettingsNotifier({http.Client? httpClient, AppEnvironment? environment})
      : _customHttpClient = httpClient,
        _customEnvironment = environment;

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }
  http.Client? get httpClient => _customHttpClient ?? ref.read(syncSettingsHttpClientProvider);
  AppEnvironment? get environment => _customEnvironment ?? ref.read(syncSettingsEnvironmentProvider);

  @override
  SyncSettingsState build() {
    SharedPreferences? prefs;
    try {
      prefs = ref.watch(sharedPreferencesProvider);
    } catch (_) {}
    final env = _customEnvironment ?? ref.watch(syncSettingsEnvironmentProvider);
    final currentSku = prefs?.getString('current_sku') ?? 'DEMO-EVENT-2026';
    final l10n = lookupL10n();
    final initialState = SyncSettingsState(
      currentSku: currentSku,
      refereeName: prefs?.getString('referee_name') ?? l10n.commonHeadReferee,
      deviceId: prefs?.getString('device_id') ?? const Uuid().v4(),
      serverUrl: resolveDefaultServerUrl(prefs: prefs, environment: env, sku: currentSku),
      experimentalFeaturesEnabled: prefs?.getBool('experimental_features_enabled') ?? false,
      showLanguageToggleEnabled: prefs?.getBool('debug_show_language_toggle') ?? false,
      emulateIosEnabled: prefs?.getBool('debug_emulate_ios') ?? false,
      emulateLiveEnabled: prefs?.getBool('debug_emulate_live') ?? false,
      ugcTermsAccepted: prefs?.getBool('ugc_terms_accepted') ?? false,
      defaultEscalateToDqThreshold: normalizeEscalateToDqThreshold(
        prefs?.getInt(defaultEscalateToDqPrefKey),
      ),
    );
    if (prefs != null && !prefs.containsKey('device_id')) {
      prefs.setString('device_id', initialState.deviceId);
    }
    Future.microtask(() {
      if (ref.mounted) {
        checkServerHealth();
      }
    });
    return initialState;
  }

  void setExperimentalFeaturesEnabled(bool enabled) {
    _prefs?.setBool('experimental_features_enabled', enabled);
    state = state.copyWith(experimentalFeaturesEnabled: enabled);
  }

  void setShowLanguageToggleEnabled(bool enabled) {
    _prefs?.setBool('debug_show_language_toggle', enabled);
    state = state.copyWith(showLanguageToggleEnabled: enabled);
  }

  void setEmulateIosEnabled(bool enabled) {
    _prefs?.setBool('debug_emulate_ios', enabled);
    state = state.copyWith(emulateIosEnabled: enabled);
  }

  void setEmulateLiveEnabled(bool enabled) {
    _prefs?.setBool('debug_emulate_live', enabled);
    state = state.copyWith(emulateLiveEnabled: enabled);
  }

  void setUgcTermsAccepted(bool accepted) {
    _prefs?.setBool('ugc_terms_accepted', accepted);
    state = state.copyWith(ugcTermsAccepted: accepted);
  }

  void setDefaultEscalateToDqThreshold(int threshold) {
    final normalized = normalizeEscalateToDqThreshold(threshold);
    _prefs?.setInt(defaultEscalateToDqPrefKey, normalized);
    state = state.copyWith(defaultEscalateToDqThreshold: normalized);
  }

  void setSku(String sku) {
    final cleanSku = sku.trim().toUpperCase();
    _prefs?.setString('current_sku', cleanSku);
    final env = environment ?? (ref.mounted ? ref.read(syncSettingsEnvironmentProvider) : null);
    final newServerUrl = resolveDefaultServerUrl(
      prefs: _prefs,
      environment: env,
      sku: cleanSku,
    );
    final serverChanged = newServerUrl.trim() != state.serverUrl.trim();
    state = state.copyWith(
      currentSku: cleanSku,
      serverUrl: newServerUrl,
      serverName: serverChanged ? null : state.serverName,
      serverVersion: serverChanged ? null : state.serverVersion,
      serverEnvironment: serverChanged ? null : state.serverEnvironment,
    );
    checkServerHealth();
  }

  void setRefereeName(String name) {
    _prefs?.setString('referee_name', name);
    state = state.copyWith(refereeName: name);
  }

  void setServerUrl(
    String url, {
    String? sku,
    bool clearEventOverrides = false,
    bool checkHealth = true,
  }) {
    if (clearEventOverrides) {
      final overrideKeys = (_prefs?.getKeys() ?? const <String>{})
          .where((k) => k.startsWith('server_url_'))
          .toList();
      for (final key in overrideKeys) {
        _prefs?.remove(key);
      }
      _prefs?.setString('server_url', url);
      final serverChanged = url.trim() != state.serverUrl.trim();
      state = state.copyWith(
        serverUrl: url,
        serverName: serverChanged ? null : state.serverName,
        serverVersion: serverChanged ? null : state.serverVersion,
        serverEnvironment: serverChanged ? null : state.serverEnvironment,
      );
      if (checkHealth) {
        checkServerHealth();
      }
      return;
    }

    final targetSku = (sku ?? state.currentSku).trim().toUpperCase();
    if (targetSku.isNotEmpty) {
      _prefs?.setString('server_url_$targetSku', url);
    }
    _prefs?.setString('server_url', url);
    if (targetSku.isEmpty || targetSku == state.currentSku.trim().toUpperCase()) {
      final serverChanged = url.trim() != state.serverUrl.trim();
      state = state.copyWith(
        serverUrl: url,
        serverName: serverChanged ? null : state.serverName,
        serverVersion: serverChanged ? null : state.serverVersion,
        serverEnvironment: serverChanged ? null : state.serverEnvironment,
      );
      if (checkHealth) {
        checkServerHealth();
      }
    }
  }

  String getServerUrlForSku(String sku) {
    final env = environment ?? (ref.mounted ? ref.read(syncSettingsEnvironmentProvider) : null);
    return resolveDefaultServerUrl(
      prefs: _prefs,
      environment: env,
      sku: sku,
    );
  }

  void setSyncing(bool syncing, {String? error}) {
    state = state.copyWith(
      isSyncing: syncing,
      lastError: error,
      lastSyncTime: syncing ? state.lastSyncTime : DateTime.now().toIso8601String(),
    );
  }

  Future<ServerInfo?> fetchServerInfo([String? targetUrlOverride]) async {
    if (!ref.mounted) return null;
    final targetUrl = (targetUrlOverride ?? state.serverUrl).trim();
    if (targetUrl.isEmpty) return null;

    final versionUri = buildVersionUri(targetUrl);
    if (versionUri == null) return null;

    try {
      final client = httpClient ?? http.Client();
      final res = await client.get(versionUri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final info = parseServerInfoFromResponse(
          body: res.body,
          headers: res.headers,
        );
        if (ref.mounted && state.serverUrl.trim() == targetUrl && info.hasAny) {
          state = state.copyWith(
            serverName: info.serverName ?? state.serverName,
            serverVersion: info.serverVersion ?? state.serverVersion,
            serverEnvironment:
                info.serverEnvironment ?? state.serverEnvironment,
          );
        }
        return info;
      }
    } catch (_) {
      // Ignore network errors on passive server info refresh
    }
    return null;
  }

  Future<ServerHealthResult> checkServerHealth([String? testUrl]) async {
    final l10n = lookupL10n();
    if (!ref.mounted) {
      return ServerHealthResult(
        isSuccess: false,
        status: ServerConnectionStatus.unreachable,
        message: l10n.errorProviderNotMounted,
      );
    }
    final targetUrl = testUrl != null ? testUrl.trim() : state.serverUrl.trim();

    if (targetUrl.isEmpty) {
      final result = ServerHealthResult(
        isSuccess: false,
        status: ServerConnectionStatus.unreachable,
        message: l10n.errorServerUrlIsEmpty,
      );
      if (ref.mounted) {
        state = state.copyWith(
          connectionStatus: ServerConnectionStatus.unreachable,
          lastConnectionMessage: l10n.errorServerUrlIsEmpty,
          lastConnectionSuccess: false,
          serverName: null,
          serverVersion: null,
          serverEnvironment: null,
        );
      }
      return result;
    }

    final uri = buildHealthCheckUri(targetUrl);
    if (uri == null) {
      final result = ServerHealthResult(
        isSuccess: false,
        status: ServerConnectionStatus.unreachable,
        message: l10n.errorInvalidServerUrlFormat,
      );
      state = state.copyWith(
        connectionStatus: ServerConnectionStatus.unreachable,
        lastConnectionMessage: l10n.errorInvalidServerUrlFormat,
        lastConnectionSuccess: false,
        serverName: null,
        serverVersion: null,
      );
      return result;
    }

    final stopwatch = Stopwatch()..start();
    try {
      final client = httpClient ?? http.Client();
      final res = await client.get(uri).timeout(const Duration(seconds: 4));
      stopwatch.stop();

      if (res.statusCode == 200) {
        final hostLower = uri.host.toLowerCase();
        final isLocal = hostLower.contains('roboref.local') ||
            hostLower == '127.0.0.1' ||
            hostLower == 'localhost' ||
            hostLower.startsWith('192.168.') ||
            hostLower.startsWith('10.') ||
            hostLower.startsWith('172.');
        final status = isLocal
            ? ServerConnectionStatus.connectedLocal
            : ServerConnectionStatus.connectedCloud;
        final isLocalhost = hostLower == 'localhost' || hostLower == '127.0.0.1';
        final serverType = isLocalhost
            ? l10n.statusServerTypeLocal
            : (isLocal ? l10n.statusServerTypeVenueLan : l10n.statusServerTypeCloud);
        final latencyMs = stopwatch.elapsedMilliseconds;
        final msg = l10n.statusConnectedToServer(serverType, latencyMs);

        var serverInfo = parseServerInfoFromResponse(
          body: res.body,
          headers: res.headers,
        );
        if (serverInfo.serverName == null || serverInfo.serverVersion == null) {
          final versionUri = buildVersionUri(targetUrl);
          if (versionUri != null) {
            try {
              final versionRes = await client
                  .get(versionUri)
                  .timeout(const Duration(seconds: 3));
              if (versionRes.statusCode == 200) {
                final versionInfo = parseServerInfoFromResponse(
                  body: versionRes.body,
                  headers: versionRes.headers,
                );
                serverInfo = ServerInfo(
                  serverName: serverInfo.serverName ?? versionInfo.serverName,
                  serverVersion:
                      serverInfo.serverVersion ?? versionInfo.serverVersion,
                  serverEnvironment: serverInfo.serverEnvironment ??
                      versionInfo.serverEnvironment,
                );
              }
            } catch (_) {
              // Optional /api/version fallback failed; keep whatever /api/health provided
            }
          }
        }

        if (ref.mounted) {
          state = state.copyWith(
            connectionStatus: status,
            lastConnectionMessage: msg,
            lastConnectionSuccess: true,
            serverName: serverInfo.serverName,
            serverVersion: serverInfo.serverVersion,
            serverEnvironment: serverInfo.serverEnvironment,
          );
        }

        return ServerHealthResult(
          isSuccess: true,
          status: status,
          message: msg,
          statusCode: res.statusCode,
          latency: stopwatch.elapsed,
          serverName: serverInfo.serverName,
          serverVersion: serverInfo.serverVersion,
          serverEnvironment: serverInfo.serverEnvironment,
        );
      } else {
        final msg = l10n.errorServerReachableHttpStatus(res.statusCode);
        if (ref.mounted) {
          state = state.copyWith(
            connectionStatus: ServerConnectionStatus.unreachable,
            lastConnectionMessage: msg,
            lastConnectionSuccess: false,
            serverName: null,
            serverVersion: null,
            serverEnvironment: null,
          );
        }
        return ServerHealthResult(
          isSuccess: false,
          status: ServerConnectionStatus.unreachable,
          message: msg,
          statusCode: res.statusCode,
          latency: stopwatch.elapsed,
        );
      }
    } catch (e) {
      stopwatch.stop();
      String errorMsg = l10n.errorCouldNotReachServer;
      final eStr = e.toString().toLowerCase();
      if (eStr.contains('timeoutexception') || eStr.contains('timed out')) {
        errorMsg = l10n.errorConnectionTimedOut;
      } else if (eStr.contains('socketexception') ||
          eStr.contains('failed host lookup') ||
          eStr.contains('connection refused')) {
        errorMsg = l10n.errorConnectionRefused;
      } else if (eStr.contains('clientexception')) {
        errorMsg = l10n.errorNetworkOrCors;
      } else if (eStr.contains('formatexception')) {
        errorMsg = l10n.errorInvalidServerUrlFormat;
      }

      if (ref.mounted) {
        state = state.copyWith(
          connectionStatus: ServerConnectionStatus.unreachable,
          lastConnectionMessage: errorMsg,
          lastConnectionSuccess: false,
          serverName: null,
          serverVersion: null,
          serverEnvironment: null,
        );
      }

      return ServerHealthResult(
        isSuccess: false,
        status: ServerConnectionStatus.unreachable,
        message: errorMsg,
        latency: stopwatch.elapsed,
      );
    }
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Initialize in main()');
});

final syncSettingsHttpClientProvider = Provider<http.Client?>((ref) => null);
final syncSettingsEnvironmentProvider = Provider<AppEnvironment?>((ref) => null);
final localServerPickerOnLaunchProvider = Provider<bool>((ref) => false);

final syncSettingsProvider =
    NotifierProvider<SyncSettingsNotifier, SyncSettingsState>(SyncSettingsNotifier.new);

final effectiveAppEnvironmentProvider = Provider<AppEnvironment>((ref) {
  final actualEnv = ref.watch(syncSettingsEnvironmentProvider) ?? getAppEnvironment();
  final emulateLive = ref.watch(
    syncSettingsProvider.select((s) => s.emulateLiveEnabled),
  );
  return resolveEffectiveAppEnvironment(
    environment: actualEnv,
    emulateLive: emulateLive,
  );
});

final effectiveExperimentalFeaturesEnabledProvider = Provider<bool>((ref) {
  final effectiveEnv = ref.watch(effectiveAppEnvironmentProvider);
  if (effectiveEnv == AppEnvironment.production) {
    return false;
  }
  return ref.watch(
    syncSettingsProvider.select((s) => s.experimentalFeaturesEnabled),
  );
});

final effectiveShowLanguageToggleEnabledProvider = Provider<bool>((ref) {
  final effectiveEnv = ref.watch(effectiveAppEnvironmentProvider);
  if (effectiveEnv == AppEnvironment.production) {
    return false;
  }
  return ref.watch(
    syncSettingsProvider.select((s) => s.showLanguageToggleEnabled),
  );
});
