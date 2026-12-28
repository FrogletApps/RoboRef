import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:roboref/database/app_database.dart';
import 'package:roboref/features/event_workspace/screens/event_workspace_screen.dart';
import 'package:roboref/features/incidents/state/incident_controller.dart';
import 'package:roboref/features/settings/state/sync_settings_controller.dart';
import 'package:roboref/features/sharing/models/share_realtime_event.dart';
import 'package:roboref/features/sharing/services/share_realtime_service.dart';
import 'package:roboref/features/sharing/services/share_realtime_transport.dart';
import 'package:roboref/features/sharing/state/share_controller.dart';

class _StreamingMockClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  bool wasClosed = false;

  _StreamingMockClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);

  @override
  void close() {
    wasClosed = true;
    super.close();
  }
}

class _FakeConnectionHandle {
  final ShareRealtimeTransportKind kind;
  final eventsController = StreamController<ShareRealtimeEvent>.broadcast();
  final keepalivesController = StreamController<void>.broadcast();
  final doneCompleter = Completer<({int? closeCode, String? closeReason})>();
  final List<String> sentMessages = [];
  bool isClosed = false;

  _FakeConnectionHandle(this.kind);

  ShareRealtimeConnection toConnection() {
    return ShareRealtimeConnection(
      kind: kind,
      events: eventsController.stream,
      keepalives: keepalivesController.stream,
      done: doneCompleter.future,
      sendText: kind == ShareRealtimeTransportKind.webSocket
          ? (msg) {
              sentMessages.add(msg);
            }
          : null,
      close: () async {
        closeWith();
      },
    );
  }

  void emitEvent(ShareRealtimeEvent event) {
    if (!eventsController.isClosed) {
      eventsController.add(event);
    }
  }

  void emitKeepalive() {
    if (!keepalivesController.isClosed) {
      keepalivesController.add(null);
    }
  }

  void closeWith({int? closeCode, String? closeReason}) {
    if (isClosed) return;
    isClosed = true;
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
}

class _FakeRealtimeTransport implements ShareRealtimeTransport {
  final List<Uri> sseAttempts = [];
  final List<Uri> wsAttempts = [];
  final List<_FakeConnectionHandle> createdConnections = [];

  Future<ShareRealtimeConnectResult> Function(Uri uri)? onConnectSse;
  Future<ShareRealtimeConnectResult> Function(Uri uri)? onConnectWebSocket;

  @override
  Uri buildHttpUri({
    required String baseUrl,
    required String shareId,
    required String deviceId,
    required String sku,
  }) {
    return Uri.parse('$baseUrl/api/share/events').replace(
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
    return httpUri.replace(
      scheme: httpUri.scheme == 'https' ? 'wss' : 'ws',
      queryParameters: queryParams,
    );
  }

  @override
  Future<ShareRealtimeConnectResult> connectSse({
    required Uri uri,
    String? sessionToken,
    Duration connectTimeout = const Duration(seconds: 10),
  }) async {
    sseAttempts.add(uri);
    if (onConnectSse != null) {
      return onConnectSse!(uri);
    }
    final handle = _FakeConnectionHandle(ShareRealtimeTransportKind.sse);
    createdConnections.add(handle);
    return ShareRealtimeConnectResult(
      status: ShareRealtimeConnectStatus.connected,
      connection: handle.toConnection(),
    );
  }

  @override
  Future<ShareRealtimeConnectResult> connectWebSocket({
    required Uri uri,
    Duration connectTimeout = const Duration(seconds: 10),
  }) async {
    wsAttempts.add(uri);
    if (onConnectWebSocket != null) {
      return onConnectWebSocket!(uri);
    }
    final handle = _FakeConnectionHandle(ShareRealtimeTransportKind.webSocket);
    createdConnections.add(handle);
    return ShareRealtimeConnectResult(
      status: ShareRealtimeConnectStatus.connected,
      connection: handle.toConnection(),
    );
  }
}

Future<void> _flushAsync() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareRealtimeEvent & SseLineParser', () {
    test('parses all documented server event types and optional fields', () {
      final cases = <String, ShareRealtimeEventType>{
        'connected': ShareRealtimeEventType.connected,
        'notes_changed': ShareRealtimeEventType.notesChanged,
        'photo_changed': ShareRealtimeEventType.photoChanged,
        'session_updated': ShareRealtimeEventType.sessionUpdated,
        'participant_removed': ShareRealtimeEventType.participantRemoved,
        'session_closed': ShareRealtimeEventType.sessionClosed,
        'session_expired': ShareRealtimeEventType.sessionExpired,
        'future_event': ShareRealtimeEventType.unknown,
      };

      for (final entry in cases.entries) {
        final parsed = ShareRealtimeEvent.tryParseJson(
          jsonEncode({
            'type': entry.key,
            'shareId': 'abc123',
            'sku': 're-v5rc-26-0001',
            'timestamp': 1700000000,
            'actorDeviceId': 'dev-other',
            'latestVersion': 42,
            'photoId': 'photo-1',
            'noteId': 'note-1',
            'action': 'uploaded',
            'targetDeviceId': 'dev-target',
          }),
        );
        expect(parsed, isNotNull);
        expect(parsed!.type, entry.value);
        expect(parsed.rawType, entry.key);
        expect(parsed.shareId, 'ABC123');
        expect(parsed.sku, 'RE-V5RC-26-0001');
        expect(parsed.timestamp, 1700000000);
        expect(parsed.actorDeviceId, 'dev-other');
        expect(parsed.latestVersion, 42);
        expect(parsed.photoId, 'photo-1');
        expect(parsed.noteId, 'note-1');
        expect(parsed.action, 'uploaded');
        expect(parsed.targetDeviceId, 'dev-target');
      }

      expect(ShareRealtimeEvent.tryParseJson('not-json'), isNull);
      expect(ShareRealtimeEvent.tryParseJson('[]'), isNull);
      expect(ShareRealtimeEvent.tryParseJson('   '), isNull);
    });

    test('parses SSE events across split CRLF/LF chunks, UTF-8 splits, multiline data, and keepalives', () {
      final events = <ShareRealtimeEvent>[];
      var keepalives = 0;

      final parser = SseLineParser(
        onEvent: events.add,
        onKeepalive: () => keepalives++,
      );
      final byteSink =
          const Utf8Decoder(allowMalformed: true).startChunkedConversion(SseParserStringSink(parser));

      final streamText =
          ': keepalive\r\n\r\n'
          'event: notes_changed\r\n'
          'data: {"type":"notes_changed",\r\n'
          'data: "shareId":"SHARE1","noteId":"café-🤖"}\r\n\r\n'
          'event: session_updated\n'
          'data: {"shareId":"SHARE1","action":"renamed"}\n\n';
      final bytes = utf8.encode(streamText);

      // Feed 1 byte at a time to stress chunk-boundary handling across CRLF and multi-byte UTF-8.
      for (final b in bytes) {
        byteSink.add(Uint8List.fromList([b]));
      }
      byteSink.close();

      expect(events.length, 2);
      expect(events[0].type, ShareRealtimeEventType.notesChanged);
      expect(events[0].noteId, 'café-🤖');
      expect(events[1].type, ShareRealtimeEventType.sessionUpdated);
      expect(events[1].action, 'renamed');
      // Keepalive fires for the comment line plus each dispatched event.
      expect(keepalives, greaterThanOrEqualTo(1));
    });
  });

  group('DefaultShareRealtimeTransport (IO SSE)', () {
    test('streams SSE events and keepalives and does not close injected client', () async {
      final controller = StreamController<List<int>>();
      final client = _StreamingMockClient((request) async {
        expect(request.headers['Accept'], 'text/event-stream');
        return http.StreamedResponse(
          controller.stream,
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      });

      final transport = DefaultShareRealtimeTransport(httpClient: client);
      final result = await transport.connectSse(
        uri: transport.buildHttpUri(
          baseUrl: 'http://localhost:8080',
          shareId: 'share1',
          deviceId: 'dev-1',
          sku: 're-v5rc-26-0001',
        ),
      );

      expect(result.status, ShareRealtimeConnectStatus.connected);
      final conn = result.connection!;
      final receivedEvents = <ShareRealtimeEvent>[];
      var keepaliveCount = 0;
      conn.events.listen(receivedEvents.add);
      conn.keepalives.listen((_) => keepaliveCount++);

      controller.add(utf8.encode(': keepalive\n\n'));
      controller.add(
        utf8.encode('event: notes_changed\ndata: {"type":"notes_changed","shareId":"SHARE1"}\n\n'),
      );
      await _flushAsync();

      expect(keepaliveCount, greaterThanOrEqualTo(1));
      expect(receivedEvents.length, 1);
      expect(receivedEvents.first.type, ShareRealtimeEventType.notesChanged);

      await conn.close();
      await controller.close();
      expect(client.wasClosed, isFalse);
    });

    test('classifies HTTP status codes and non-SSE 200 responses correctly', () async {
      final cases = <({
        int statusCode,
        String contentType,
        String body,
        ShareRealtimeConnectStatus expected,
      })>[
        (
          statusCode: 426,
          contentType: 'application/json',
          body: '{"error":"WEBSOCKET_REQUIRED","fallbackToPolling":true}',
          expected: ShareRealtimeConnectStatus.requiresWebSocket,
        ),
        (
          statusCode: 501,
          contentType: 'application/json',
          body: '{"error":"REALTIME_UNAVAILABLE","fallbackToPolling":true}',
          expected: ShareRealtimeConnectStatus.unsupported,
        ),
        (
          statusCode: 400,
          contentType: 'application/json',
          body: '{"error":"Missing params"}',
          expected: ShareRealtimeConnectStatus.unsupported,
        ),
        (
          statusCode: 404,
          contentType: 'application/json',
          body: '{"error":"Not found"}',
          expected: ShareRealtimeConnectStatus.unsupported,
        ),
        (
          statusCode: 404,
          contentType: 'application/json',
          body: '{"error":"Share session ended","ended":true}',
          expected: ShareRealtimeConnectStatus.sessionEnded,
        ),
        (
          statusCode: 410,
          contentType: 'application/json',
          body: '{"error":"Expired","expired":true,"ended":true}',
          expected: ShareRealtimeConnectStatus.sessionExpired,
        ),
        (
          statusCode: 403,
          contentType: 'application/json',
          body: '{"error":"Forbidden"}',
          expected: ShareRealtimeConnectStatus.unauthorized,
        ),
        (
          statusCode: 429,
          contentType: 'application/json',
          body: '{"error":"TOO_MANY_CONNECTIONS"}',
          expected: ShareRealtimeConnectStatus.transientError,
        ),
        (
          statusCode: 503,
          contentType: 'text/plain',
          body: 'Service unavailable',
          expected: ShareRealtimeConnectStatus.transientError,
        ),
        (
          statusCode: 200,
          contentType: 'text/plain',
          body: '{}',
          expected: ShareRealtimeConnectStatus.unsupported,
        ),
      ];

      for (final c in cases) {
        final client = _StreamingMockClient((_) async {
          return http.StreamedResponse(
            Stream.value(utf8.encode(c.body)),
            c.statusCode,
            headers: {'content-type': c.contentType},
          );
        });
        final transport = DefaultShareRealtimeTransport(httpClient: client);
        final res = await transport.connectSse(
          uri: Uri.parse('http://localhost:8080/api/share/events?shareId=S&deviceId=D'),
        );
        expect(res.status, c.expected, reason: 'Failed for ${c.statusCode} ${c.body}');
        expect(client.wasClosed, isFalse);
      }
    });

    test('buildWebSocketUri maps http->ws and https->wss', () {
      const transport = DefaultShareRealtimeTransport();
      final wsUri = transport.buildWebSocketUri(
        baseUrl: 'http://roboref.local:8080',
        shareId: 'share1',
        deviceId: 'dev-1',
        sku: 're-v5rc-26-0001',
      );
      expect(wsUri.scheme, 'ws');
      expect(wsUri.path, '/api/share/events');
      expect(wsUri.queryParameters['shareId'], 'SHARE1');
      expect(wsUri.queryParameters.containsKey('token'), isFalse);

      final wssUri = transport.buildWebSocketUri(
        baseUrl: 'https://roboref.app',
        shareId: 'share2',
        deviceId: 'dev-2',
        sku: 're-v5rc-26-0002',
        sessionToken: 'ws-secret-tok',
      );
      expect(wssUri.scheme, 'wss');
      expect(wssUri.host, 'roboref.app');
      expect(wssUri.queryParameters['token'], 'ws-secret-tok');
    });

    test('SSE sends Authorization Bearer header when sessionToken is provided and omits it when null; 401 is unauthorized', () async {
      final capturedAuth = <String?>[];
      final client = _StreamingMockClient((request) async {
        capturedAuth.add(request.headers['Authorization']);
        return http.StreamedResponse(
          Stream.value(utf8.encode('{"error":"Unauthorized"}')),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final transport = DefaultShareRealtimeTransport(httpClient: client);
      final uri = transport.buildHttpUri(
        baseUrl: 'https://roboref.app',
        shareId: 'share1',
        deviceId: 'dev-1',
        sku: 're-v5rc-26-0001',
      );

      final resWithToken = await transport.connectSse(uri: uri, sessionToken: 'sse-tok-1');
      expect(resWithToken.status, ShareRealtimeConnectStatus.unauthorized);
      final resWithoutToken = await transport.connectSse(uri: uri);
      expect(resWithoutToken.status, ShareRealtimeConnectStatus.unauthorized);
      expect(capturedAuth, ['Bearer sse-tok-1', null]);
    });
  });

  group('ShareRealtimeService', () {
    final target = ShareRealtimeTarget(
      serverUrl: 'https://roboref.app',
      shareId: 'SHARE1',
      sku: 'RE-V5RC-26-0001',
      deviceId: 'local-dev',
    );

    test('debounces bursts, separates session updates, and filters self-echo except terminal events', () async {
      final transport = _FakeRealtimeTransport();
      final statuses = <ShareRealtimeStatus>[];
      var notesSyncs = 0;
      var sessionSyncs = 0;
      var invalidations = 0;
      var reconnectSyncs = 0;

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: statuses.add,
        onNotesOrPhotosChanged: () => notesSyncs++,
        onSessionUpdated: () => sessionSyncs++,
        onSessionInvalidated: () => invalidations++,
        onReconnectedSync: () => reconnectSyncs++,
        debounceDuration: const Duration(milliseconds: 50),
        wsPingInterval: Duration.zero,
        sseInactivityTimeout: Duration.zero,
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await _flushAsync();
      expect(service.status, ShareRealtimeStatus.connected);
      expect(reconnectSyncs, 0);

      final conn = transport.createdConnections.single;

      // Self-echoed events must be ignored.
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.notesChanged,
        rawType: 'notes_changed',
        actorDeviceId: 'local-dev',
      ));
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.sessionUpdated,
        rawType: 'session_updated',
        actorDeviceId: 'local-dev',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(notesSyncs, 0);
      expect(sessionSyncs, 0);

      // Burst of 4 remote note/photo events debounces to 1 notes sync and 0 session syncs.
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.notesChanged,
        rawType: 'notes_changed',
        actorDeviceId: 'other-dev',
      ));
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.photoChanged,
        rawType: 'photo_changed',
        actorDeviceId: 'other-dev',
      ));
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.photoChanged,
        rawType: 'photo_changed',
        actorDeviceId: 'other-dev',
      ));
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.notesChanged,
        rawType: 'notes_changed',
        actorDeviceId: 'other-dev',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(notesSyncs, 1);
      expect(sessionSyncs, 0);

      // session_updated triggers only session sync.
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.sessionUpdated,
        rawType: 'session_updated',
        actorDeviceId: 'other-dev',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(notesSyncs, 1);
      expect(sessionSyncs, 1);

      // Terminal event is NEVER filtered even if actorDeviceId matches local device.
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.participantRemoved,
        rawType: 'participant_removed',
        actorDeviceId: 'local-dev',
      ));
      await _flushAsync();
      expect(invalidations, 1);
      expect(service.status, ShareRealtimeStatus.disconnected);
      expect(conn.isClosed, isTrue);
    });

    test('upgrades 426 to WebSocket, caches preference, and evicts after 2 pre-open failures', () async {
      final transport = _FakeRealtimeTransport();
      var wsFailuresRemaining = 0;

      transport.onConnectSse = (_) async => const ShareRealtimeConnectResult(
            status: ShareRealtimeConnectStatus.requiresWebSocket,
          );
      transport.onConnectWebSocket = (_) async {
        if (wsFailuresRemaining > 0) {
          wsFailuresRemaining--;
          return const ShareRealtimeConnectResult(
            status: ShareRealtimeConnectStatus.transientError,
          );
        }
        final handle = _FakeConnectionHandle(ShareRealtimeTransportKind.webSocket);
        transport.createdConnections.add(handle);
        return ShareRealtimeConnectResult(
          status: ShareRealtimeConnectStatus.connected,
          connection: handle.toConnection(),
        );
      };

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: (_) {},
        onNotesOrPhotosChanged: () {},
        onSessionUpdated: () {},
        onSessionInvalidated: () {},
        onReconnectedSync: () {},
        initialBackoff: const Duration(milliseconds: 10),
        maxBackoff: const Duration(milliseconds: 40),
        wsPingInterval: Duration.zero,
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await _flushAsync();
      expect(transport.sseAttempts.length, 1);
      expect(transport.wsAttempts.length, 1);
      expect(service.status, ShareRealtimeStatus.connected);

      // Drop socket -> reconnects directly via cached WebSocket without re-probing SSE.
      transport.createdConnections.last.closeWith();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(transport.sseAttempts.length, 1);
      expect(transport.wsAttempts.length, 2);

      // Fail 2 consecutive pre-open WS connects -> evicts cache and re-probes SSE.
      wsFailuresRemaining = 2;
      transport.createdConnections.last.closeWith();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(transport.sseAttempts.length, 2);
    });

    test('WebSocket heartbeat sends ping, resets timeout on pong, and reconnects when pong times out', () async {
      final transport = _FakeRealtimeTransport();
      var reconnectSyncs = 0;

      transport.onConnectSse = (_) async => const ShareRealtimeConnectResult(
            status: ShareRealtimeConnectStatus.requiresWebSocket,
          );

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: (_) {},
        onNotesOrPhotosChanged: () {},
        onSessionUpdated: () {},
        onSessionInvalidated: () {},
        onReconnectedSync: () => reconnectSyncs++,
        initialBackoff: const Duration(milliseconds: 15),
        maxBackoff: const Duration(milliseconds: 50),
        wsPingInterval: const Duration(milliseconds: 40),
        wsPongTimeout: const Duration(milliseconds: 25),
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await _flushAsync();
      final firstConn = transport.createdConnections.single;

      // Wait for ping, reply with pong -> connection stays open.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(firstConn.sentMessages, contains('ping'));
      firstConn.emitKeepalive();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(firstConn.isClosed, isFalse);

      // Let next ping time out without pong -> closes and reconnects with catch-up sync.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(firstConn.isClosed, isTrue);
      expect(transport.createdConnections.length, greaterThanOrEqualTo(2));
      expect(reconnectSyncs, greaterThanOrEqualTo(1));
    });

    test('SSE inactivity watchdog stays alive on keepalives and reconnects when keepalives stop', () async {
      final transport = _FakeRealtimeTransport();
      var reconnectSyncs = 0;

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: (_) {},
        onNotesOrPhotosChanged: () {},
        onSessionUpdated: () {},
        onSessionInvalidated: () {},
        onReconnectedSync: () => reconnectSyncs++,
        initialBackoff: const Duration(milliseconds: 15),
        sseInactivityTimeout: const Duration(milliseconds: 60),
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await _flushAsync();
      final firstConn = transport.createdConnections.single;

      await Future<void>.delayed(const Duration(milliseconds: 35));
      firstConn.emitKeepalive();
      await Future<void>.delayed(const Duration(milliseconds: 35));
      expect(firstConn.isClosed, isFalse);

      // Stop sending keepalives -> watchdog closes and reconnects.
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(firstConn.isClosed, isTrue);
      expect(transport.createdConnections.length, 2);
      expect(reconnectSyncs, 1);
    });

    test('enters fallbackPolling on 501/unsupported and does not spin reconnects', () async {
      final transport = _FakeRealtimeTransport();
      transport.onConnectSse = (_) async => const ShareRealtimeConnectResult(
            status: ShareRealtimeConnectStatus.unsupported,
          );

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: (_) {},
        onNotesOrPhotosChanged: () {},
        onSessionUpdated: () {},
        onSessionInvalidated: () {},
        onReconnectedSync: () {},
        initialBackoff: const Duration(milliseconds: 10),
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(service.status, ShareRealtimeStatus.fallbackPolling);
      expect(transport.sseAttempts.length, 1);
    });

    test('handles terminal WebSocket close codes 4001, 4003, 4004, and 4010 without reconnecting', () async {
      for (final code in [4001, 4003, 4004, 4010]) {
        final transport = _FakeRealtimeTransport();
        var invalidations = 0;

        final service = ShareRealtimeService(
          transport: transport,
          onStatusChanged: (_) {},
          onNotesOrPhotosChanged: () {},
          onSessionUpdated: () {},
          onSessionInvalidated: () => invalidations++,
          onReconnectedSync: () {},
          initialBackoff: const Duration(milliseconds: 10),
          sseInactivityTimeout: Duration.zero,
          jitterFactor: () => 0.0,
        );

        service.updateTarget(target);
        await _flushAsync();
        transport.createdConnections.single.closeWith(closeCode: code);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(invalidations, 1, reason: 'closeCode $code must invalidate session');
        expect(service.status, ShareRealtimeStatus.disconnected);
        expect(transport.sseAttempts.length, 1);
        service.dispose();
      }
    });

    test('uses exponential backoff capped at maxBackoff and pauses cleanly in background', () async {
      final transport = _FakeRealtimeTransport();
      final attemptTimestamps = <DateTime>[];
      transport.onConnectSse = (_) async {
        attemptTimestamps.add(DateTime.now());
        return const ShareRealtimeConnectResult(
          status: ShareRealtimeConnectStatus.transientError,
        );
      };

      final service = ShareRealtimeService(
        transport: transport,
        onStatusChanged: (_) {},
        onNotesOrPhotosChanged: () {},
        onSessionUpdated: () {},
        onSessionInvalidated: () {},
        onReconnectedSync: () {},
        initialBackoff: const Duration(milliseconds: 25),
        maxBackoff: const Duration(milliseconds: 100),
        jitterFactor: () => 0.0,
      );
      addTearDown(service.dispose);

      service.updateTarget(target);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(attemptTimestamps.length, 1);

      // Pause in background -> stops all reconnect attempts.
      service.setForeground(false);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(service.status, ShareRealtimeStatus.disconnected);
      expect(attemptTimestamps.length, 1);

      // Resume -> attempts immediately and backs off exponentially.
      service.setForeground(true);
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(attemptTimestamps.length, 2);
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(attemptTimestamps.length, 3);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(attemptTimestamps.length, 4);
    });
  });

  group('EventWorkspaceScreen realtime integration', () {
    late AppDatabase db;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'current_sku': 'RE-V5RC-26-7777',
        'referee_name': 'Head Ref Alice',
        'device_id': 'local-device-1',
        'server_url': 'http://localhost:8080',
      });
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(
        drift.DatabaseConnection(NativeDatabase.memory()),
      );
      await db.upsertEvent(
        EventsCompanion(
          sku: const drift.Value('RE-V5RC-26-7777'),
          name: const drift.Value('Realtime Regional'),
          program: const drift.Value('V5RC'),
          season: const drift.Value('2026-2027'),
          startDate: const drift.Value('2026-12-01'),
          endDate: const drift.Value('2026-12-02'),
          updatedAt: drift.Value(DateTime.now().millisecondsSinceEpoch),
          isShared: const drift.Value(true),
          shareId: const drift.Value('RT1234'),
          shareRole: const drift.Value('admin'),
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    MockClient createShareMock({
      required List<String> requestedPaths,
      bool Function()? isExpired,
    }) {
      return MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/api/share/status') {
          if (isExpired?.call() ?? false) {
            return http.Response(
              jsonEncode({'error': 'Expired', 'expired': true, 'ended': true}),
              410,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'RT1234',
                'sku': 'RE-V5RC-26-7777',
                'adminDeviceId': 'local-device-1',
                'adminRefereeName': 'Head Ref Alice',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'local-device-1',
                    'refereeName': 'Head Ref Alice',
                    'role': 'admin',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/pull') {
          return http.Response(
            jsonEncode({
              'sku': 'RE-V5RC-26-7777',
              'latestVersion': 0,
              'changes': [],
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/push') {
          return http.Response(
            jsonEncode({
              'success': true,
              'latestVersion': 1,
              'appliedCount': 1,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });
    }

    testWidgets(
        'triggers immediate sync on live events, skips idle 60s polls, and retries unsynced local notes',
        (WidgetTester tester) async {
      final requestedPaths = <String>[];
      final transport = _FakeRealtimeTransport();
      final mockClient = createShareMock(requestedPaths: requestedPaths);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            shareRealtimeTransportProvider.overrideWithValue(transport),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(transport.createdConnections.length, 1);
      final conn = transport.createdConnections.single;

      // Live notes_changed triggers immediate /api/sync/pull without waiting 60s.
      requestedPaths.clear();
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.notesChanged,
        rawType: 'notes_changed',
        actorDeviceId: 'other-ref',
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/sync/pull'));
      expect(requestedPaths, isNot(contains('/api/share/status')));

      // Live session_updated triggers immediate /api/share/status without pulling notes.
      requestedPaths.clear();
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.sessionUpdated,
        rawType: 'session_updated',
        actorDeviceId: 'other-ref',
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/share/status'));
      expect(requestedPaths, isNot(contains('/api/sync/pull')));

      // While connected and idle (receiving server 25s keepalives), advancing past 60s makes ZERO polling requests.
      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 25));
      conn.emitKeepalive();
      await tester.pump(const Duration(seconds: 25));
      conn.emitKeepalive();
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(requestedPaths, isNot(contains('/api/sync/pull')));
      expect(requestedPaths, isNot(contains('/api/share/status')));
      expect(conn.isClosed, isFalse);

      // With a local unsynced note, the 60s tick retries pushing it.
      await db.into(db.incidentNotes).insert(
        IncidentNotesCompanion(
          id: const drift.Value('unsynced-1'),
          sku: const drift.Value('RE-V5RC-26-7777'),
          teamNumber: const drift.Value('1234A'),
          ruleCodesJson: drift.Value(jsonEncode(['G1'])),
          severity: const drift.Value('minor'),
          notes: const drift.Value('Offline note'),
          refereeName: const drift.Value('Head Ref Alice'),
          deviceId: const drift.Value('local-device-1'),
          createdAt: const drift.Value(1000),
          updatedAt: const drift.Value(1000),
          isDeleted: const drift.Value(false),
          version: const drift.Value(0),
          isSynced: const drift.Value(false),
        ),
      );
      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 25));
      conn.emitKeepalive();
      await tester.pump(const Duration(seconds: 25));
      conn.emitKeepalive();
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/sync/push'));
      expect(conn.isClosed, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(conn.isClosed, isTrue);
    });

    testWidgets(
        'falls back to 60s polling on 501, pauses in background, reconnects on resume, and handles drop/reconnect catch-up',
        (WidgetTester tester) async {
      final requestedPaths = <String>[];
      final transport = _FakeRealtimeTransport();
      final mockClient = createShareMock(requestedPaths: requestedPaths);
      var returnUnsupported = false;

      transport.onConnectSse = (_) async {
        if (returnUnsupported) {
          return const ShareRealtimeConnectResult(
            status: ShareRealtimeConnectStatus.unsupported,
          );
        }
        final handle = _FakeConnectionHandle(ShareRealtimeTransportKind.sse);
        transport.createdConnections.add(handle);
        return ShareRealtimeConnectResult(
          status: ShareRealtimeConnectStatus.connected,
          connection: handle.toConnection(),
        );
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            syncSettingsHttpClientProvider.overrideWithValue(mockClient),
            shareRealtimeTransportProvider.overrideWithValue(transport),
          ],
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(transport.createdConnections.length, 1);

      // Transient drop -> enters reconnecting; 60s polling runs while disconnected,
      // and catch-up sync fires when reconnected.
      requestedPaths.clear();
      transport.createdConnections.single.closeWith();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(transport.createdConnections.length, 2);
      expect(requestedPaths, contains('/api/sync/pull'));
      expect(requestedPaths, contains('/api/share/status'));

      // Backgrounding disconnects active stream and stops polling.
      final secondConn = transport.createdConnections[1];
      requestedPaths.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 120));
      await tester.pumpAndSettle();
      expect(secondConn.isClosed, isTrue);
      expect(requestedPaths, isEmpty);

      // Resume with unsupported (501) server -> falls back to 60s polling.
      returnUnsupported = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      requestedPaths.clear();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/api/sync/pull'));
      expect(requestedPaths, contains('/api/share/status'));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'disconnects stream and cleans up session when session_expired event arrives',
        (WidgetTester tester) async {
      var expired = false;
      final requestedPaths = <String>[];
      final transport = _FakeRealtimeTransport();
      final mockClient = createShareMock(
        requestedPaths: requestedPaths,
        isExpired: () => expired,
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          shareRealtimeTransportProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(shareControllerProvider).isShared, isTrue);
      final conn = transport.createdConnections.single;

      expired = true;
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.sessionExpired,
        rawType: 'session_expired',
      ));
      await tester.pumpAndSettle();

      expect(conn.isClosed, isTrue);
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(container.read(shareControllerProvider).isSessionTimedOut, isTrue);
      expect(
        find.text(
          'This online sharing session was inactive for over 30 days and has timed out. All data is still safely stored on referees\' devices. You can join or start a new share below.',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'disconnects stream, hides active Sharing icon, and shows removed message on participant_removed + 403 status',
        (WidgetTester tester) async {
      var removed = false;
      final transport = _FakeRealtimeTransport();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/share/status') {
          if (removed) {
            return http.Response(
              jsonEncode({'isParticipant': false, 'error': 'Removed from session'}),
              403,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'session': {
                'id': 'RT1234',
                'sku': 'RE-V5RC-26-7777',
                'adminDeviceId': 'admin-dev',
                'adminRefereeName': 'Admin Ref',
                'createdAt': 1000,
                'updatedAt': 1000,
                'participants': [
                  {
                    'deviceId': 'local-device-1',
                    'refereeName': 'Head Ref Alice',
                    'role': 'member',
                    'joinedAt': 1000,
                  }
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          syncSettingsHttpClientProvider.overrideWithValue(mockClient),
          shareRealtimeTransportProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: EventWorkspaceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(shareControllerProvider).isShared, isTrue);
      expect(find.byIcon(Icons.share), findsOneWidget);
      final conn = transport.createdConnections.single;

      removed = true;
      conn.emitEvent(const ShareRealtimeEvent(
        type: ShareRealtimeEventType.participantRemoved,
        rawType: 'participant_removed',
      ));
      await tester.pumpAndSettle();

      expect(conn.isClosed, isTrue);
      expect(container.read(shareControllerProvider).isShared, isFalse);
      expect(find.byIcon(Icons.share), findsNothing);
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);
      expect(find.text('You were removed from this shared event session.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  });
}
