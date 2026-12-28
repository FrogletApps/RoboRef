import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../models/share_realtime_event.dart';
import 'share_realtime_transport.dart';

Future<ShareRealtimeConnectResult> connectSsePlatform({
  required Uri uri,
  http.Client? httpClient,
  String? sessionToken,
  required Duration connectTimeout,
}) async {
  final abortController = web.AbortController();
  final headers = web.Headers();
  headers.set('Accept', 'text/event-stream');
  final cleanToken = sessionToken?.trim();
  if (cleanToken != null && cleanToken.isNotEmpty) {
    headers.set('Authorization', 'Bearer $cleanToken');
  }

  final init = web.RequestInit(
    method: 'GET',
    headers: headers,
    signal: abortController.signal,
  );

  void abortSafely() {
    try {
      abortController.abort();
    } catch (_) {}
  }

  try {
    final response = await web.window
        .fetch(uri.toString().toJS, init)
        .toDart
        .timeout(connectTimeout, onTimeout: () {
      abortSafely();
      throw TimeoutException('SSE connection timed out');
    });

    final statusCode = response.status;
    if (statusCode == 200) {
      final contentType = (response.headers.get('content-type') ?? '').toLowerCase();
      final body = response.body;
      if (!contentType.contains('text/event-stream') || body == null) {
        abortSafely();
        return const ShareRealtimeConnectResult(
          status: ShareRealtimeConnectStatus.unsupported,
        );
      }

      final eventsController = StreamController<ShareRealtimeEvent>.broadcast();
      final keepalivesController = StreamController<void>.broadcast();
      final doneCompleter = Completer<({int? closeCode, String? closeReason})>();

      final reader = web.ReadableStreamDefaultReader(body);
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
      final stringSink = SseParserStringSink(parser);
      final byteSink =
          const Utf8Decoder(allowMalformed: true).startChunkedConversion(stringSink);

      var closed = false;

      void finishConnection({int? closeCode, String? closeReason}) {
        if (closed) return;
        closed = true;
        try {
          byteSink.close();
        } catch (_) {}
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

      unawaited(() async {
        try {
          while (!closed) {
            final result = await reader.read().toDart;
            if (closed || result.done) {
              finishConnection();
              return;
            }
            final value = result.value;
            if (value != null && value.isA<JSUint8Array>()) {
              final bytes = (value as JSUint8Array).toDart;
              if (bytes.isNotEmpty) {
                byteSink.add(bytes);
              }
            }
          }
        } catch (error) {
          finishConnection(closeReason: error.toString());
        }
      }());

      final connection = ShareRealtimeConnection(
        kind: ShareRealtimeTransportKind.sse,
        events: eventsController.stream,
        keepalives: keepalivesController.stream,
        done: doneCompleter.future,
        close: () async {
          if (closed) return;
          finishConnection();
          abortSafely();
          try {
            await reader.cancel().toDart;
          } catch (_) {}
        },
      );

      return ShareRealtimeConnectResult(
        status: ShareRealtimeConnectStatus.connected,
        connection: connection,
      );
    }

    final bodyText = await response
        .text()
        .toDart
        .then((jsStr) => jsStr.toDart)
        .timeout(connectTimeout, onTimeout: () => '');
    abortSafely();

    return ShareRealtimeConnectResult(
      status: classifyRealtimeHttpStatus(statusCode, bodyText),
    );
  } catch (_) {
    abortSafely();
    return const ShareRealtimeConnectResult(
      status: ShareRealtimeConnectStatus.transientError,
    );
  }
}
