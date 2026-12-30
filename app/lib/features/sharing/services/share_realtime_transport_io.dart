import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/share_realtime_event.dart';
import 'share_realtime_transport.dart';

Future<ShareRealtimeConnectResult> connectSsePlatform({
  required Uri uri,
  http.Client? httpClient,
  String? sessionToken,
  required Duration connectTimeout,
}) async {
  final ownsClient = httpClient == null;
  final client = httpClient ?? http.Client();

  void disposeClientIfOwned() {
    if (ownsClient) {
      try {
        client.close();
      } catch (_) {}
    }
  }

  try {
    final request = http.Request('GET', uri);
    request.headers['Accept'] = 'text/event-stream';
    final cleanToken = sessionToken?.trim();
    if (cleanToken != null && cleanToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $cleanToken';
    }

    final response = await client.send(request).timeout(connectTimeout);
    final statusCode = response.statusCode;

    if (statusCode == 200) {
      final contentType = (response.headers['content-type'] ?? '').toLowerCase();
      if (!contentType.contains('text/event-stream')) {
        unawaited(response.stream.listen((_) {}).cancel().catchError((_) {}));
        disposeClientIfOwned();
        return const ShareRealtimeConnectResult(
          status: ShareRealtimeConnectStatus.unsupported,
        );
      }

      final eventsController = StreamController<ShareRealtimeEvent>.broadcast();
      final keepalivesController = StreamController<void>.broadcast();
      final doneCompleter = Completer<({int? closeCode, String? closeReason})>();

      var closed = false;
      StreamSubscription<String>? subscription;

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
        disposeClientIfOwned();
      }

      final parser = SseLineParser(
        onEvent: (event) {
          if (!eventsController.isClosed) {
            eventsController.add(event);
          }
        },
        onKeepalive: () {
          if (!keepalivesController.isClosed) {
            keepalivesController.add(null);
          }
        },
      );

      subscription = response.stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(
            parser.addChunk,
            onError: (Object error, StackTrace _) {
              finishConnection(closeReason: error.toString());
            },
            onDone: () {
              parser.finish();
              finishConnection();
            },
            cancelOnError: true,
          );

      final connection = ShareRealtimeConnection(
        kind: ShareRealtimeTransportKind.sse,
        events: eventsController.stream,
        keepalives: keepalivesController.stream,
        done: doneCompleter.future,
        close: () async {
          if (closed) return;
          final sub = subscription;
          subscription = null;
          if (sub != null) {
            try {
              await sub.cancel();
            } catch (_) {}
          }
          finishConnection();
        },
      );

      return ShareRealtimeConnectResult(
        status: ShareRealtimeConnectStatus.connected,
        connection: connection,
      );
    }

    final body = await response.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(connectTimeout, onTimeout: () => '');
    disposeClientIfOwned();

    return ShareRealtimeConnectResult(
      status: classifyRealtimeHttpStatus(statusCode, body),
    );
  } catch (_) {
    disposeClientIfOwned();
    return const ShareRealtimeConnectResult(
      status: ShareRealtimeConnectStatus.transientError,
    );
  }
}
