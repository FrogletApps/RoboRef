import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../settings/state/sync_settings_controller.dart';
import '../models/share_realtime_event.dart';
import 'share_realtime_transport_io.dart'
    if (dart.library.js_interop) 'share_realtime_transport_web.dart' as impl;

enum ShareRealtimeTransportKind {
  sse,
  webSocket,
}

enum ShareRealtimeConnectStatus {
  connected,
  requiresWebSocket,
  unsupported,
  sessionEnded,
  sessionExpired,
  unauthorized,
  transientError,
}

/// Active realtime stream connection (either SSE or WebSocket).
class ShareRealtimeConnection {
  final ShareRealtimeTransportKind kind;
  final Stream<ShareRealtimeEvent> events;
  final Stream<void> keepalives;
  final Future<({int? closeCode, String? closeReason})> done;
  final void Function(String message)? sendText;
  final Future<void> Function() close;

  const ShareRealtimeConnection({
    required this.kind,
    required this.events,
    required this.keepalives,
    required this.done,
    this.sendText,
    required this.close,
  });
}

class ShareRealtimeConnectResult {
  final ShareRealtimeConnectStatus status;
  final ShareRealtimeConnection? connection;

  const ShareRealtimeConnectResult({
    required this.status,
    this.connection,
  });
}

/// Classifies non-200 HTTP responses returned by `GET /api/share/events`.
ShareRealtimeConnectStatus classifyRealtimeHttpStatus(
  int statusCode,
  String responseBody,
) {
  switch (statusCode) {
    case 426:
      return ShareRealtimeConnectStatus.requiresWebSocket;
    case 501:
    case 400:
      return ShareRealtimeConnectStatus.unsupported;
    case 410:
      return ShareRealtimeConnectStatus.sessionExpired;
    case 401:
    case 403:
      return ShareRealtimeConnectStatus.unauthorized;
    case 404:
      try {
        final decoded = jsonDecode(responseBody);
        if (decoded is Map && decoded['ended'] == true) {
          return ShareRealtimeConnectStatus.sessionEnded;
        }
      } catch (_) {}
      return ShareRealtimeConnectStatus.unsupported;
    default:
      return ShareRealtimeConnectStatus.transientError;
  }
}

abstract class ShareRealtimeTransport {
  Uri buildHttpUri({
    required String baseUrl,
    required String shareId,
    required String deviceId,
    required String sku,
  });

  Uri buildWebSocketUri({
    required String baseUrl,
    required String shareId,
    required String deviceId,
    required String sku,
    String? sessionToken,
  });

  Future<ShareRealtimeConnectResult> connectSse({
    required Uri uri,
    String? sessionToken,
    Duration connectTimeout = const Duration(seconds: 10),
  });

  Future<ShareRealtimeConnectResult> connectWebSocket({
    required Uri uri,
    Duration connectTimeout = const Duration(seconds: 10),
  });
}

class DefaultShareRealtimeTransport implements ShareRealtimeTransport {
  final http.Client? httpClient;

  const DefaultShareRealtimeTransport({this.httpClient});

  @override
  Uri buildHttpUri({
    required String baseUrl,
    required String shareId,
    required String deviceId,
    required String sku,
  }) {
    final normalized = normalizeServerBaseUrl(baseUrl);
    return Uri.parse('$normalized/api/share/events').replace(
      queryParameters: {
        'shareId': shareId.trim().toUpperCase(),
        'deviceId': deviceId.trim(),
        'sku': sku.trim().toUpperCase(),
      },
    );
  }

  @override
  Uri buildWebSocketUri({
    required String baseUrl,
    required String shareId,
    required String deviceId,
    required String sku,
    String? sessionToken,
  }) {
    final httpUri = buildHttpUri(
      baseUrl: baseUrl,
      shareId: shareId,
      deviceId: deviceId,
      sku: sku,
    );
    final cleanToken = sessionToken?.trim();
    final queryParams = <String, String>{
      ...httpUri.queryParameters,
      if (cleanToken != null && cleanToken.isNotEmpty) 'token': cleanToken,
    };
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return httpUri.replace(
      scheme: wsScheme,
      queryParameters: queryParams,
    );
  }

  @override
  Future<ShareRealtimeConnectResult> connectSse({
    required Uri uri,
    String? sessionToken,
    Duration connectTimeout = const Duration(seconds: 10),
  }) {
    return impl.connectSsePlatform(
      uri: uri,
      httpClient: httpClient,
      sessionToken: sessionToken,
      connectTimeout: connectTimeout,
    );
  }

  @override
  Future<ShareRealtimeConnectResult> connectWebSocket({
    required Uri uri,
    Duration connectTimeout = const Duration(seconds: 10),
  }) async {
    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(connectTimeout);
    } catch (_) {
      try {
        await channel?.sink.close();
      } catch (_) {}
      return const ShareRealtimeConnectResult(
        status: ShareRealtimeConnectStatus.transientError,
      );
    }

    final eventsController = StreamController<ShareRealtimeEvent>.broadcast();
    final keepalivesController = StreamController<void>.broadcast();
    final doneCompleter = Completer<({int? closeCode, String? closeReason})>();

    var closed = false;
    StreamSubscription<dynamic>? subscription;

    void finishConnection({int? closeCode, String? closeReason}) {
      if (closed) return;
      closed = true;
      if (!doneCompleter.isCompleted) {
        doneCompleter.complete((closeCode: closeCode, closeReason: closeReason));
      }
      if (!eventsController.isClosed) {
        unawaited(eventsController.close());
      }
      if (!keepalivesController.isClosed) {
        unawaited(keepalivesController.close());
      }
    }

    final activeChannel = channel;
    subscription = activeChannel.stream.listen(
      (dynamic message) {
        if (message is String) {
          final trimmed = message.trim();
          if (trimmed == 'pong') {
            if (!keepalivesController.isClosed) {
              keepalivesController.add(null);
            }
            return;
          }
          final event = ShareRealtimeEvent.tryParseJson(trimmed);
          if (event != null) {
            if (!keepalivesController.isClosed) {
              keepalivesController.add(null);
            }
            if (!eventsController.isClosed) {
              eventsController.add(event);
            }
          }
        }
      },
      onError: (Object error, StackTrace _) {
        finishConnection(
          closeCode: activeChannel.closeCode,
          closeReason: activeChannel.closeReason ?? error.toString(),
        );
      },
      onDone: () {
        finishConnection(
          closeCode: activeChannel.closeCode,
          closeReason: activeChannel.closeReason,
        );
      },
      cancelOnError: true,
    );

    final connection = ShareRealtimeConnection(
      kind: ShareRealtimeTransportKind.webSocket,
      events: eventsController.stream,
      keepalives: keepalivesController.stream,
      done: doneCompleter.future,
      sendText: (String message) {
        if (closed) return;
        try {
          activeChannel.sink.add(message);
        } catch (_) {}
      },
      close: () async {
        if (closed) return;
        final sub = subscription;
        subscription = null;
        if (sub != null) {
          try {
            await sub.cancel();
          } catch (_) {}
        }
        try {
          await activeChannel.sink.close();
        } catch (_) {}
        finishConnection(
          closeCode: activeChannel.closeCode,
          closeReason: activeChannel.closeReason,
        );
      },
    );

    return ShareRealtimeConnectResult(
      status: ShareRealtimeConnectStatus.connected,
      connection: connection,
    );
  }
}

/// Optional override hook for injecting a fake [ShareRealtimeTransport] in tests.
final shareRealtimeTransportProvider = Provider<ShareRealtimeTransport?>((ref) => null);
