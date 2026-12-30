import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/l10n/l10n.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../models/share_models.dart';

class CreateShareResult {
  final bool success;
  final ShareSessionModel? session;
  final String? sessionToken;
  final String? adminToken;
  final bool isConflict;
  final String? conflictMessage;
  final List<ActiveShareSummary> existingShares;
  final String? errorMessage;

  CreateShareResult({
    required this.success,
    this.session,
    this.sessionToken,
    this.adminToken,
    this.isConflict = false,
    this.conflictMessage,
    this.existingShares = const [],
    this.errorMessage,
  });
}

class JoinShareResult {
  final ShareSessionModel? session;
  final String? sessionToken;
  final String? adminToken;

  const JoinShareResult({
    this.session,
    this.sessionToken,
    this.adminToken,
  });

  bool get success => session != null;
}

class ShareStatusResult {
  final ShareSessionModel? session;
  final bool isEnded;
  final bool isExpired;
  final bool isRemoved;
  final String? errorMessage;

  const ShareStatusResult({
    this.session,
    this.isEnded = false,
    this.isExpired = false,
    this.isRemoved = false,
    this.errorMessage,
  });

  bool get isActive => session != null && !isRemoved;
}

class LeaveShareResult {
  final bool success;
  final bool deleted;
  final int remainingCount;
  final bool isAdminBlocked;
  final String? errorMessage;

  LeaveShareResult({
    required this.success,
    this.deleted = false,
    this.remainingCount = 0,
    this.isAdminBlocked = false,
    this.errorMessage,
  });
}

class ShareClient {
  final String baseUrl;
  final http.Client? httpClient;

  ShareClient({
    required String baseUrl,
    this.httpClient,
  }) : baseUrl = normalizeServerBaseUrl(baseUrl);

  http.Client get _client => httpClient ?? http.Client();

  Map<String, dynamic>? _tryDecodeMap(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  String? _readNonEmptyString(dynamic value) {
    if (value == null) return null;
    final trimmed = value.toString().trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, String> _buildHeaders({
    String? authToken,
    bool jsonContentType = false,
  }) {
    final headers = <String, String>{};
    if (jsonContentType) {
      headers['Content-Type'] = 'application/json';
    }
    final cleanToken = authToken?.trim();
    if (cleanToken != null && cleanToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $cleanToken';
    }
    return headers;
  }

  /// Check active shares on server for a tournament SKU
  Future<List<ActiveShareSummary>> checkActiveShares(String sku) async {
    if (baseUrl.isEmpty) return [];
    try {
      final uri = Uri.parse('$baseUrl/api/share/check').replace(
        queryParameters: {'sku': sku},
      );
      final response = await _client.get(uri).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = _tryDecodeMap(response.body);
        final rawShares = data?['activeShares'];
        if (rawShares is List) {
          return rawShares
              .whereType<Map>()
              .map((s) => ActiveShareSummary.fromJson(Map<String, dynamic>.from(s)))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /// Create a new share session for an event
  Future<CreateShareResult> createShareSession({
    required String sku,
    required String adminDeviceId,
    required String adminRefereeName,
    bool force = false,
    int? escalateToDqThreshold,
  }) async {
    if (baseUrl.isEmpty) {
      return CreateShareResult(
        success: false,
        errorMessage: lookupL10n().errorSyncServerUrlNotConfigured,
      );
    }
    try {
      final uri = Uri.parse('$baseUrl/api/share/create');
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'sku': sku,
              'adminDeviceId': adminDeviceId,
              'adminRefereeName': adminRefereeName,
              'force': force,
              if (escalateToDqThreshold != null)
                'escalateToDqThreshold': escalateToDqThreshold,
            }),
          )
          .timeout(const Duration(seconds: 6));

      final data = _tryDecodeMap(response.body);
      final rawSession = data?['session'];

      if (response.statusCode == 200 &&
          data != null &&
          data['success'] == true &&
          rawSession is Map) {
        final sessionToken = _readNonEmptyString(data['sessionToken']) ??
            _readNonEmptyString(data['token']);
        final adminToken = _readNonEmptyString(data['adminToken']);
        return CreateShareResult(
          success: true,
          session: ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession)),
          sessionToken: sessionToken,
          adminToken: adminToken,
        );
      } else if (response.statusCode == 409 &&
          data != null &&
          data['error'] == 'SHARE_ALREADY_EXISTS') {
        final rawExisting = data['existingShares'];
        final existing = rawExisting is List
            ? rawExisting
                .whereType<Map>()
                .map((s) => ActiveShareSummary.fromJson(Map<String, dynamic>.from(s)))
                .toList()
            : <ActiveShareSummary>[];
        return CreateShareResult(
          success: false,
          isConflict: true,
          conflictMessage: data['message']?.toString(),
          existingShares: existing,
        );
      } else {
        final serverError = data?['error']?.toString();
        return CreateShareResult(
          success: false,
          errorMessage: (serverError != null && serverError.isNotEmpty)
              ? serverError
              : lookupL10n().errorFailedToCreateShareHttp(response.statusCode),
        );
      }
    } catch (e) {
      return CreateShareResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  bool _isSessionEndedPayload(int statusCode, Map<String, dynamic>? data) {
    if (statusCode == 410) return true;
    if (statusCode != 404 || data == null) return false;
    if (data['ended'] == true || data['expired'] == true) return true;
    final errorStr = data['error']?.toString().trim().toLowerCase() ?? '';
    return errorStr == 'share_not_found' ||
        errorStr == 'session_expired' ||
        errorStr.contains('share session not found') ||
        errorStr.contains('has ended') ||
        errorStr.contains('expired');
  }

  bool _isSessionExpiredPayload(int statusCode, Map<String, dynamic>? data) {
    if (statusCode == 410 && data?['expired'] != false) return true;
    if (data == null) return false;
    if (data['expired'] == true) return true;
    final errorStr = data['error']?.toString().trim().toLowerCase() ?? '';
    return errorStr.contains('expired');
  }

  bool _isRemovedParticipantPayload(int statusCode, Map<String, dynamic>? data) {
    if (data == null) return false;
    final errorStr = data['error']?.toString().trim().toLowerCase() ?? '';
    if (errorStr == 'origin not allowed') return false;
    if (statusCode == 200) {
      return data['isParticipant'] == false;
    }
    if (statusCode == 403 || statusCode == 401) {
      return data['isParticipant'] == false ||
          data['removed'] == true ||
          errorStr.isNotEmpty;
    }
    return false;
  }

  /// Get detailed status of a share session, distinguishing ended/expired and
  /// removed/non-member responses from offline/transient network failures.
  Future<ShareStatusResult> getShareStatusResult(
    String shareId, {
    String? deviceId,
    String? sessionToken,
  }) async {
    if (baseUrl.isEmpty) return const ShareStatusResult();
    try {
      final uri = Uri.parse('$baseUrl/api/share/status').replace(
        queryParameters: {
          'shareId': shareId,
          if (deviceId != null) 'deviceId': deviceId,
        },
      );
      final headers = _buildHeaders(authToken: sessionToken);
      final response = await _client
          .get(uri, headers: headers.isNotEmpty ? headers : null)
          .timeout(const Duration(seconds: 5));
      final data = _tryDecodeMap(response.body);

      if (response.statusCode == 200) {
        if (_isRemovedParticipantPayload(200, data)) {
          return ShareStatusResult(
            isRemoved: true,
            errorMessage: data?['error']?.toString(),
          );
        }
        final rawSession = data?['session'];
        if (rawSession is Map) {
          return ShareStatusResult(
            session: ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession)),
          );
        }
        return const ShareStatusResult();
      }

      if ((response.statusCode == 403 || response.statusCode == 401) &&
          _isRemovedParticipantPayload(response.statusCode, data)) {
        return ShareStatusResult(
          isRemoved: true,
          errorMessage: data?['error']?.toString(),
        );
      }

      if ((response.statusCode == 410 || response.statusCode == 404) &&
          _isSessionEndedPayload(response.statusCode, data)) {
        return ShareStatusResult(
          isEnded: true,
          isExpired: _isSessionExpiredPayload(response.statusCode, data),
          errorMessage: data?['error']?.toString(),
        );
      }
    } catch (_) {}
    return const ShareStatusResult();
  }

  /// Get status of a share session
  Future<ShareSessionModel?> getShareStatus(
    String shareId, {
    String? deviceId,
    String? sessionToken,
  }) async {
    return (await getShareStatusResult(
      shareId,
      deviceId: deviceId,
      sessionToken: sessionToken,
    ))
        .session;
  }

  /// Join an existing share session and return session details along with any
  /// server-issued session/admin tokens.
  Future<JoinShareResult> joinShareSessionResult({
    required String shareId,
    required String deviceId,
    required String refereeName,
    String? sku,
  }) async {
    if (baseUrl.isEmpty) return const JoinShareResult();
    try {
      final uri = Uri.parse('$baseUrl/api/share/join');
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'shareId': shareId,
              'sku': sku,
              'deviceId': deviceId,
              'refereeName': refereeName,
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = _tryDecodeMap(response.body);
        final rawSession = data?['session'];
        if (rawSession is Map) {
          final sessionToken = _readNonEmptyString(data?['sessionToken']) ??
              _readNonEmptyString(data?['token']);
          final adminToken = _readNonEmptyString(data?['adminToken']);
          return JoinShareResult(
            session: ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession)),
            sessionToken: sessionToken,
            adminToken: adminToken,
          );
        }
      }
    } catch (_) {}
    return const JoinShareResult();
  }

  /// Join an existing share session
  Future<ShareSessionModel?> joinShareSession({
    required String shareId,
    required String deviceId,
    required String refereeName,
    String? sku,
  }) async {
    return (await joinShareSessionResult(
      shareId: shareId,
      deviceId: deviceId,
      refereeName: refereeName,
      sku: sku,
    ))
        .session;
  }

  /// Leave a share session
  Future<LeaveShareResult> leaveShareSession({
    required String shareId,
    required String deviceId,
    String? sessionToken,
  }) async {
    if (baseUrl.isEmpty) {
      return LeaveShareResult(
        success: false,
        errorMessage: lookupL10n().errorSyncServerUrlNotConfigured,
      );
    }
    try {
      final uri = Uri.parse('$baseUrl/api/share/leave');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(authToken: sessionToken, jsonContentType: true),
            body: jsonEncode({
              'shareId': shareId,
              'deviceId': deviceId,
            }),
          )
          .timeout(const Duration(seconds: 6));

      final data = _tryDecodeMap(response.body);

      if (response.statusCode == 200 && data != null) {
        return LeaveShareResult(
          success: true,
          deleted: data['deleted'] == true,
          remainingCount: (data['remainingCount'] is num)
              ? (data['remainingCount'] as num).toInt()
              : 0,
        );
      } else if (response.statusCode == 410 ||
          (response.statusCode == 404 && _isSessionEndedPayload(response.statusCode, data))) {
        return LeaveShareResult(
          success: true,
          deleted: true,
          remainingCount: 0,
        );
      } else if ((response.statusCode == 403 || response.statusCode == 401) &&
          _isRemovedParticipantPayload(response.statusCode, data)) {
        return LeaveShareResult(
          success: true,
          deleted: false,
          remainingCount: 0,
        );
      } else if (response.statusCode == 400 &&
          data != null &&
          data['error'] == 'ADMIN_CANNOT_LEAVE_WITH_ACTIVE_PARTICIPANTS') {
        return LeaveShareResult(
          success: false,
          isAdminBlocked: true,
          errorMessage: data['message']?.toString() ??
              lookupL10n().errorAdminCannotLeaveWithActiveParticipants,
        );
      } else {
        final serverError = data?['error']?.toString();
        return LeaveShareResult(
          success: false,
          errorMessage: (serverError != null && serverError.isNotEmpty)
              ? serverError
              : lookupL10n().errorFailedToLeaveShare,
        );
      }
    } catch (e) {
      return LeaveShareResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Admin removes a participant from the share session
  Future<ShareSessionModel?> removeParticipant({
    required String shareId,
    required String adminDeviceId,
    required String targetDeviceId,
    String? sessionToken,
  }) async {
    if (baseUrl.isEmpty) return null;
    try {
      final uri = Uri.parse('$baseUrl/api/share/remove-participant');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(authToken: sessionToken, jsonContentType: true),
            body: jsonEncode({
              'shareId': shareId,
              'adminDeviceId': adminDeviceId,
              'targetDeviceId': targetDeviceId,
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = _tryDecodeMap(response.body);
        final rawSession = data?['session'];
        if (rawSession is Map) {
          return ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession));
        }
      }
    } catch (_) {}
    return null;
  }

  /// Admin updates shared event settings (e.g. Escalate to DQ threshold)
  Future<ShareSessionModel?> updateShareSettings({
    required String shareId,
    required String adminDeviceId,
    required int escalateToDqThreshold,
    String? sessionToken,
  }) async {
    if (baseUrl.isEmpty) return null;
    try {
      final uri = Uri.parse('$baseUrl/api/share/update-settings');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(authToken: sessionToken, jsonContentType: true),
            body: jsonEncode({
              'shareId': shareId,
              'adminDeviceId': adminDeviceId,
              'escalateToDqThreshold': escalateToDqThreshold,
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = _tryDecodeMap(response.body);
        final rawSession = data?['session'];
        if (rawSession is Map) {
          return ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession));
        }
      }
    } catch (_) {}
    return null;
  }

  /// Update referee name across connected sessions
  Future<ShareSessionModel?> updateRefereeName({
    required String deviceId,
    required String refereeName,
    String? shareId,
    String? sku,
    String? adminDeviceId,
    String? sessionToken,
  }) async {
    if (baseUrl.isEmpty) return null;
    try {
      final uri = Uri.parse('$baseUrl/api/share/update-name');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(authToken: sessionToken, jsonContentType: true),
            body: jsonEncode({
              if (shareId != null) 'shareId': shareId,
              if (sku != null) 'sku': sku,
              'deviceId': deviceId,
              'refereeName': refereeName,
              if (adminDeviceId != null) 'adminDeviceId': adminDeviceId,
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = _tryDecodeMap(response.body);
        final rawSession = data?['session'];
        if (rawSession is Map) {
          return ShareSessionModel.fromJson(Map<String, dynamic>.from(rawSession));
        }
      }
    } catch (_) {}
    return null;
  }
}
