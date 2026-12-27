import 'dart:convert';

/// Types of real-time change notification events emitted by `/api/share/events`.
enum ShareRealtimeEventType {
  connected,
  notesChanged,
  photoChanged,
  sessionUpdated,
  participantRemoved,
  sessionClosed,
  sessionExpired,
  unknown;

  static ShareRealtimeEventType fromWireName(String? raw) {
    switch (raw?.trim()) {
      case 'connected':
        return ShareRealtimeEventType.connected;
      case 'notes_changed':
        return ShareRealtimeEventType.notesChanged;
      case 'photo_changed':
        return ShareRealtimeEventType.photoChanged;
      case 'session_updated':
        return ShareRealtimeEventType.sessionUpdated;
      case 'participant_removed':
        return ShareRealtimeEventType.participantRemoved;
      case 'session_closed':
        return ShareRealtimeEventType.sessionClosed;
      case 'session_expired':
        return ShareRealtimeEventType.sessionExpired;
      default:
        return ShareRealtimeEventType.unknown;
    }
  }
}

/// Immutable representation of a real-time notification from RoboAppsServer.
class ShareRealtimeEvent {
  final ShareRealtimeEventType type;
  final String rawType;
  final String? shareId;
  final String? sku;
  final int? timestamp;
  final String? actorDeviceId;
  final int? latestVersion;
  final String? photoId;
  final String? noteId;
  final String? action;
  final String? targetDeviceId;

  const ShareRealtimeEvent({
    required this.type,
    required this.rawType,
    this.shareId,
    this.sku,
    this.timestamp,
    this.actorDeviceId,
    this.latestVersion,
    this.photoId,
    this.noteId,
    this.action,
    this.targetDeviceId,
  });

  /// Whether this event indicates the local device can no longer participate in the session.
  bool get isTerminal =>
      type == ShareRealtimeEventType.participantRemoved ||
      type == ShareRealtimeEventType.sessionClosed ||
      type == ShareRealtimeEventType.sessionExpired;

  /// Parses a JSON payload emitted over SSE `data:` or a WebSocket text frame.
  ///
  /// Returns `null` if [rawJson] is empty, malformed, or not a JSON object.
  static ShareRealtimeEvent? tryParseJson(
    String rawJson, {
    String? sseEventName,
  }) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) return null;

    final dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      return null;
    }

    if (decoded is! Map) return null;

    String? readString(dynamic value) {
      if (value == null) return null;
      final str = value.toString().trim();
      return str.isEmpty ? null : str;
    }

    int? readInt(dynamic value) {
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value.trim());
      return null;
    }

    final rawType = readString(decoded['type']) ?? sseEventName?.trim() ?? '';
    return ShareRealtimeEvent(
      type: ShareRealtimeEventType.fromWireName(rawType),
      rawType: rawType,
      shareId: readString(decoded['shareId'])?.toUpperCase(),
      sku: readString(decoded['sku'])?.toUpperCase(),
      timestamp: readInt(decoded['timestamp']),
      actorDeviceId: readString(decoded['actorDeviceId']),
      latestVersion: readInt(decoded['latestVersion']),
      photoId: readString(decoded['photoId']),
      noteId: readString(decoded['noteId']),
      action: readString(decoded['action']),
      targetDeviceId: readString(decoded['targetDeviceId']),
    );
  }
}

/// Incremental, chunk-safe Server-Sent Events (SSE) parser.
///
/// Callers should decode incoming UTF-8 bytes with a chunked
/// `Utf8Decoder(allowMalformed: true)` before passing text to [addChunk] so
/// multi-byte characters split across TCP frames are preserved accurately.
class SseLineParser {
  final void Function(ShareRealtimeEvent event) onEvent;
  final void Function() onKeepalive;

  final StringBuffer _lineBuffer = StringBuffer();
  final List<String> _dataLines = <String>[];
  String? _eventName;
  bool _pendingCr = false;

  SseLineParser({
    required this.onEvent,
    required this.onKeepalive,
  });

  /// Feeds the next decoded string chunk into the parser.
  void addChunk(String chunk) {
    if (chunk.isEmpty) return;

    var i = 0;
    if (_pendingCr) {
      _pendingCr = false;
      if (chunk.codeUnitAt(0) == 0x0A /* \n */) {
        i = 1;
      }
    }

    for (; i < chunk.length; i++) {
      final code = chunk.codeUnitAt(i);
      if (code == 0x0A /* \n */) {
        _processLine(_lineBuffer.toString());
        _lineBuffer.clear();
      } else if (code == 0x0D /* \r */) {
        _processLine(_lineBuffer.toString());
        _lineBuffer.clear();
        if (i + 1 < chunk.length) {
          if (chunk.codeUnitAt(i + 1) == 0x0A /* \n */) {
            i++;
          }
        } else {
          _pendingCr = true;
        }
      } else {
        _lineBuffer.writeCharCode(code);
      }
    }
  }

  /// Flushes any trailing buffered event at end-of-stream.
  void finish() {
    if (_lineBuffer.isNotEmpty) {
      _processLine(_lineBuffer.toString());
      _lineBuffer.clear();
    }
    _dispatchIfPending();
  }

  void _processLine(String line) {
    if (line.isEmpty) {
      _dispatchIfPending();
      return;
    }

    if (line.startsWith(':')) {
      onKeepalive();
      return;
    }

    final colonIndex = line.indexOf(':');
    final String field;
    final String rawValue;
    if (colonIndex == -1) {
      field = line;
      rawValue = '';
    } else {
      field = line.substring(0, colonIndex);
      final afterColon = line.substring(colonIndex + 1);
      rawValue = afterColon.startsWith(' ') ? afterColon.substring(1) : afterColon;
    }

    switch (field) {
      case 'event':
        _eventName = rawValue;
        break;
      case 'data':
        _dataLines.add(rawValue);
        break;
      default:
        // Ignore id, retry, and unknown SSE fields.
        break;
    }
  }

  void _dispatchIfPending() {
    if (_dataLines.isEmpty) {
      _eventName = null;
      return;
    }

    final payload = _dataLines.join('\n');
    final eventName = _eventName;
    _dataLines.clear();
    _eventName = null;

    final event = ShareRealtimeEvent.tryParseJson(
      payload,
      sseEventName: eventName,
    );
    if (event != null) {
      onKeepalive();
      onEvent(event);
    }
  }
}

/// Sink that pipes chunked UTF-8 decoding directly into an [SseLineParser].
class SseParserStringSink implements Sink<String> {
  final SseLineParser parser;

  SseParserStringSink(this.parser);

  @override
  void add(String data) {
    parser.addChunk(data);
  }

  @override
  void close() {
    parser.finish();
  }
}
