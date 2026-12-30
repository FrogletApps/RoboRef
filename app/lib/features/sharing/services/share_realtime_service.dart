import 'dart:async';
import 'dart:math';

import '../../settings/state/sync_settings_controller.dart';
import '../models/share_realtime_event.dart';
import 'share_realtime_transport.dart';

/// Connection state of [ShareRealtimeService].
enum ShareRealtimeStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  fallbackPolling,
}

/// Identifies a specific shared event stream subscription.
class ShareRealtimeTarget {
  final String serverUrl;
  final String shareId;
  final String sku;
  final String deviceId;
  final String? sessionToken;

  ShareRealtimeTarget({
    required String serverUrl,
    required String shareId,
    required String sku,
    required String deviceId,
    String? sessionToken,
  })  : serverUrl = normalizeServerBaseUrl(serverUrl),
        shareId = shareId.trim().toUpperCase(),
        sku = sku.trim().toUpperCase(),
        deviceId = deviceId.trim(),
        sessionToken = (sessionToken != null && sessionToken.trim().isNotEmpty)
            ? sessionToken.trim()
            : null;

  bool get isValid =>
      serverUrl.isNotEmpty &&
      shareId.isNotEmpty &&
      sku.isNotEmpty &&
      deviceId.isNotEmpty;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ShareRealtimeTarget &&
        other.serverUrl == serverUrl &&
        other.shareId == shareId &&
        other.sku == sku &&
        other.deviceId == deviceId &&
        other.sessionToken == sessionToken;
  }

  @override
  int get hashCode => Object.hash(serverUrl, shareId, sku, deviceId, sessionToken);
}

/// Manages a resilient real-time notification stream (SSE or WebSocket) for
/// an active shared event, with exponential backoff, heartbeats, self-echo
/// filtering, event debouncing, and seamless polling fallback.
class ShareRealtimeService {
  static const Set<int> _terminalCloseCodes = {4001, 4003, 4004, 4010};

  final ShareRealtimeTransport transport;
  final void Function(ShareRealtimeStatus status) onStatusChanged;
  final void Function() onNotesOrPhotosChanged;
  final void Function() onSessionUpdated;
  final void Function() onSessionInvalidated;
  final void Function() onReconnectedSync;

  final Duration debounceDuration;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final Duration wsPingInterval;
  final Duration wsPongTimeout;
  final Duration sseInactivityTimeout;
  final Duration connectTimeout;
  final double Function() _jitterFactor;

  final Map<String, ShareRealtimeTransportKind> _preferredTransport = {};

  ShareRealtimeTarget? _target;
  bool _isForeground = true;
  bool _disposed = false;
  int _generation = 0;
  ShareRealtimeStatus _status = ShareRealtimeStatus.disconnected;

  ShareRealtimeConnection? _activeConnection;
  StreamSubscription<ShareRealtimeEvent>? _eventsSubscription;
  StreamSubscription<void>? _keepalivesSubscription;

  Timer? _reconnectTimer;
  Timer? _debounceTimer;
  Timer? _wsPingTimer;
  Timer? _wsPongTimeoutTimer;
  Timer? _sseInactivityTimer;

  int _consecutiveFailures = 0;
  int _wsConsecutivePreOpenFailures = 0;
  bool _hasConnectedOnce = false;
  bool _hadConnectionFailure = false;
  bool _pendingNotesSync = false;
  bool _pendingSessionSync = false;

  ShareRealtimeService({
    required this.transport,
    required this.onStatusChanged,
    required this.onNotesOrPhotosChanged,
    required this.onSessionUpdated,
    required this.onSessionInvalidated,
    required this.onReconnectedSync,
    this.debounceDuration = const Duration(milliseconds: 600),
    this.initialBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(seconds: 60),
    this.wsPingInterval = const Duration(seconds: 30),
    this.wsPongTimeout = const Duration(seconds: 10),
    this.sseInactivityTimeout = const Duration(seconds: 55),
    this.connectTimeout = const Duration(seconds: 10),
    double Function()? jitterFactor,
  }) : _jitterFactor = jitterFactor ?? _defaultJitterFactor;

  static final Random _random = Random();
  static double _defaultJitterFactor() => _random.nextDouble() * 0.5 - 0.25;

  ShareRealtimeStatus get status => _status;

  void _setStatus(ShareRealtimeStatus next) {
    if (_disposed || _status == next) return;
    _status = next;
    onStatusChanged(next);
  }

  /// Updates the active share subscription target. Passing `null` or an invalid
  /// target disconnects any open stream cleanly.
  void updateTarget(ShareRealtimeTarget? target) {
    if (_disposed) return;
    final normalized = (target != null && target.isValid) ? target : null;
    if (_target == normalized) return;

    _disconnectCurrent(clearPendingDebounce: true);
    _target = normalized;
    _consecutiveFailures = 0;
    _wsConsecutivePreOpenFailures = 0;
    _hasConnectedOnce = false;
    _hadConnectionFailure = false;

    if (_target != null && _isForeground) {
      unawaited(_connect());
    } else {
      _setStatus(ShareRealtimeStatus.disconnected);
    }
  }

  /// Pauses or resumes the realtime connection when app lifecycle changes.
  void setForeground(bool isForeground) {
    if (_disposed || _isForeground == isForeground) return;
    _isForeground = isForeground;

    if (!isForeground) {
      _disconnectCurrent(clearPendingDebounce: true);
      _setStatus(ShareRealtimeStatus.disconnected);
    } else if (_target != null) {
      _consecutiveFailures = 0;
      unawaited(_connect());
    }
  }

  /// Permanently shuts down the service and cancels all timers and sockets.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _disconnectCurrent(clearPendingDebounce: true);
  }

  void _disconnectCurrent({required bool clearPendingDebounce}) {
    _generation++;
    _cancelTimers(clearPendingDebounce: clearPendingDebounce);

    final eventsSub = _eventsSubscription;
    _eventsSubscription = null;
    final keepalivesSub = _keepalivesSubscription;
    _keepalivesSubscription = null;
    final conn = _activeConnection;
    _activeConnection = null;

    if (eventsSub != null) {
      unawaited(eventsSub.cancel().catchError((_) {}));
    }
    if (keepalivesSub != null) {
      unawaited(keepalivesSub.cancel().catchError((_) {}));
    }
    if (conn != null) {
      unawaited(conn.close().catchError((_) {}));
    }
  }

  void _cancelTimers({required bool clearPendingDebounce}) {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _wsPingTimer?.cancel();
    _wsPingTimer = null;
    _wsPongTimeoutTimer?.cancel();
    _wsPongTimeoutTimer = null;
    _sseInactivityTimer?.cancel();
    _sseInactivityTimer = null;
    if (clearPendingDebounce) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _pendingNotesSync = false;
      _pendingSessionSync = false;
    }
  }

  bool _isCurrent(int gen) => !_disposed && gen == _generation;

  Future<void> _connect() async {
    final target = _target;
    if (_disposed || !_isForeground || target == null) return;

    _generation++;
    final gen = _generation;
    _cancelTimers(clearPendingDebounce: false);

    _setStatus(
      _hasConnectedOnce || _hadConnectionFailure
          ? ShareRealtimeStatus.reconnecting
          : ShareRealtimeStatus.connecting,
    );

    final preferred = _preferredTransport[target.serverUrl];
    ShareRealtimeConnectResult result;

    if (preferred == ShareRealtimeTransportKind.webSocket) {
      final wsUri = transport.buildWebSocketUri(
        baseUrl: target.serverUrl,
        shareId: target.shareId,
        deviceId: target.deviceId,
        sku: target.sku,
        sessionToken: target.sessionToken,
      );
      result = await transport.connectWebSocket(
        uri: wsUri,
        connectTimeout: connectTimeout,
      );
      if (!_isCurrent(gen)) {
        final stale = result.connection;
        if (stale != null) unawaited(stale.close().catchError((_) {}));
        return;
      }
      if (result.status != ShareRealtimeConnectStatus.connected) {
        _wsConsecutivePreOpenFailures++;
        if (_wsConsecutivePreOpenFailures >= 2) {
          _preferredTransport.remove(target.serverUrl);
          _wsConsecutivePreOpenFailures = 0;
        }
      }
    } else {
      final httpUri = transport.buildHttpUri(
        baseUrl: target.serverUrl,
        shareId: target.shareId,
        deviceId: target.deviceId,
        sku: target.sku,
      );
      result = await transport.connectSse(
        uri: httpUri,
        sessionToken: target.sessionToken,
        connectTimeout: connectTimeout,
      );
      if (!_isCurrent(gen)) {
        final stale = result.connection;
        if (stale != null) unawaited(stale.close().catchError((_) {}));
        return;
      }

      if (result.status == ShareRealtimeConnectStatus.requiresWebSocket) {
        _preferredTransport[target.serverUrl] = ShareRealtimeTransportKind.webSocket;
        final wsUri = transport.buildWebSocketUri(
          baseUrl: target.serverUrl,
          shareId: target.shareId,
          deviceId: target.deviceId,
          sku: target.sku,
          sessionToken: target.sessionToken,
        );
        result = await transport.connectWebSocket(
          uri: wsUri,
          connectTimeout: connectTimeout,
        );
        if (!_isCurrent(gen)) {
          final stale = result.connection;
          if (stale != null) unawaited(stale.close().catchError((_) {}));
          return;
        }
        if (result.status != ShareRealtimeConnectStatus.connected) {
          _wsConsecutivePreOpenFailures++;
        }
      }
    }

    if (!_isCurrent(gen)) {
      final stale = result.connection;
      if (stale != null) unawaited(stale.close().catchError((_) {}));
      return;
    }

    switch (result.status) {
      case ShareRealtimeConnectStatus.connected:
        final connection = result.connection;
        if (connection == null) {
          _hadConnectionFailure = true;
          _scheduleReconnect(gen);
          return;
        }
        _attachConnection(gen, target, connection);
        break;

      case ShareRealtimeConnectStatus.unsupported:
        _setStatus(ShareRealtimeStatus.fallbackPolling);
        break;

      case ShareRealtimeConnectStatus.sessionEnded:
      case ShareRealtimeConnectStatus.sessionExpired:
      case ShareRealtimeConnectStatus.unauthorized:
        _cancelTimers(clearPendingDebounce: true);
        _setStatus(ShareRealtimeStatus.disconnected);
        onSessionInvalidated();
        break;

      case ShareRealtimeConnectStatus.requiresWebSocket:
      case ShareRealtimeConnectStatus.transientError:
        _hadConnectionFailure = true;
        _scheduleReconnect(gen);
        break;
    }
  }

  void _attachConnection(
    int gen,
    ShareRealtimeTarget target,
    ShareRealtimeConnection connection,
  ) {
    _activeConnection = connection;
    _consecutiveFailures = 0;
    _wsConsecutivePreOpenFailures = 0;

    final shouldCatchUp = _hasConnectedOnce || _hadConnectionFailure;
    _hasConnectedOnce = true;
    _hadConnectionFailure = false;

    _setStatus(ShareRealtimeStatus.connected);

    if (shouldCatchUp) {
      onReconnectedSync();
    }

    if (connection.kind == ShareRealtimeTransportKind.webSocket) {
      _startWebSocketHeartbeat(gen, connection);
    } else {
      _resetSseInactivityWatchdog(gen, connection);
    }

    _keepalivesSubscription = connection.keepalives.listen((_) {
      if (!_isCurrent(gen)) return;
      _onLivenessSignal(gen, connection);
    });

    _eventsSubscription = connection.events.listen((event) {
      if (!_isCurrent(gen)) return;
      _onLivenessSignal(gen, connection);
      _handleEvent(gen, target, event);
    });

    unawaited(
      connection.done.then((info) {
        if (!_isCurrent(gen)) return;
        _handleConnectionClosed(
          gen,
          closeCode: info.closeCode,
        );
      }),
    );
  }

  void _onLivenessSignal(int gen, ShareRealtimeConnection connection) {
    if (connection.kind == ShareRealtimeTransportKind.webSocket) {
      _wsPongTimeoutTimer?.cancel();
      _wsPongTimeoutTimer = null;
    } else {
      _resetSseInactivityWatchdog(gen, connection);
    }
  }

  void _startWebSocketHeartbeat(int gen, ShareRealtimeConnection connection) {
    _wsPingTimer?.cancel();
    _wsPongTimeoutTimer?.cancel();
    if (wsPingInterval <= Duration.zero) return;

    _wsPingTimer = Timer.periodic(wsPingInterval, (_) {
      if (!_isCurrent(gen)) return;
      connection.sendText?.call('ping');
      _wsPongTimeoutTimer?.cancel();
      if (wsPongTimeout > Duration.zero) {
        _wsPongTimeoutTimer = Timer(wsPongTimeout, () {
          if (!_isCurrent(gen)) return;
          _forceReconnectFromWatchdog(gen);
        });
      }
    });
  }

  void _resetSseInactivityWatchdog(int gen, ShareRealtimeConnection connection) {
    _sseInactivityTimer?.cancel();
    if (sseInactivityTimeout <= Duration.zero) return;

    _sseInactivityTimer = Timer(sseInactivityTimeout, () {
      if (!_isCurrent(gen)) return;
      _forceReconnectFromWatchdog(gen);
    });
  }

  void _forceReconnectFromWatchdog(int gen) {
    if (!_isCurrent(gen)) return;
    _disconnectCurrent(clearPendingDebounce: false);
    final nextGen = _generation;
    _hadConnectionFailure = true;
    _scheduleReconnect(nextGen);
  }

  void _handleEvent(
    int gen,
    ShareRealtimeTarget target,
    ShareRealtimeEvent event,
  ) {
    if (event.isTerminal) {
      _disconnectCurrent(clearPendingDebounce: true);
      _setStatus(ShareRealtimeStatus.disconnected);
      onSessionInvalidated();
      return;
    }

    switch (event.type) {
      case ShareRealtimeEventType.connected:
        _consecutiveFailures = 0;
        break;

      case ShareRealtimeEventType.notesChanged:
      case ShareRealtimeEventType.photoChanged:
        if (event.actorDeviceId != null &&
            event.actorDeviceId == target.deviceId) {
          return;
        }
        _pendingNotesSync = true;
        _scheduleDebouncedFlush(gen);
        break;

      case ShareRealtimeEventType.sessionUpdated:
        if (event.actorDeviceId != null &&
            event.actorDeviceId == target.deviceId) {
          return;
        }
        _pendingSessionSync = true;
        _scheduleDebouncedFlush(gen);
        break;

      case ShareRealtimeEventType.participantRemoved:
      case ShareRealtimeEventType.sessionClosed:
      case ShareRealtimeEventType.sessionExpired:
        // Handled by event.isTerminal above.
        break;

      case ShareRealtimeEventType.unknown:
        break;
    }
  }

  void _scheduleDebouncedFlush(int gen) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (!_isCurrent(gen)) return;
      final shouldSyncNotes = _pendingNotesSync;
      final shouldSyncSession = _pendingSessionSync;
      _pendingNotesSync = false;
      _pendingSessionSync = false;
      if (shouldSyncNotes) {
        onNotesOrPhotosChanged();
      }
      if (shouldSyncSession) {
        onSessionUpdated();
      }
    });
  }

  void _handleConnectionClosed(int gen, {int? closeCode}) {
    if (!_isCurrent(gen)) return;
    _disconnectCurrent(clearPendingDebounce: false);

    if (closeCode != null && _terminalCloseCodes.contains(closeCode)) {
      _cancelTimers(clearPendingDebounce: true);
      _setStatus(ShareRealtimeStatus.disconnected);
      onSessionInvalidated();
      return;
    }

    _hadConnectionFailure = true;
    _scheduleReconnect(_generation);
  }

  void _scheduleReconnect(int gen) {
    if (!_isCurrent(gen) || !_isForeground || _target == null) return;
    _setStatus(ShareRealtimeStatus.reconnecting);

    final delay = _computeBackoffDelay(_consecutiveFailures);
    _consecutiveFailures++;

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (!_isCurrent(gen) || !_isForeground || _target == null) return;
      unawaited(_connect());
    });
  }

  Duration _computeBackoffDelay(int attempt) {
    final baseMs = initialBackoff.inMilliseconds;
    final maxMs = maxBackoff.inMilliseconds;
    if (baseMs <= 0 || maxMs <= 0) return Duration.zero;

    final exp = min(attempt, 16);
    final rawMs = min(baseMs * pow(2, exp).toDouble(), maxMs.toDouble());
    final jittered = (rawMs * (1.0 + _jitterFactor())).round().clamp(0, maxMs);
    return Duration(milliseconds: jittered);
  }
}
