import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../l10n/l10n.dart';
import '../../database/app_database.dart';
import '../../features/incidents/models/note_edit_entry.dart';
import '../../features/incidents/models/note_report_entry.dart';
import '../../features/incidents/services/photo_constants.dart';
import '../../features/settings/state/sync_settings_controller.dart';

class PhotoDownloadResult {
  final bool success;
  final bool expired;
  final bool notFound;
  final int? statusCode;
  final Uint8List? bytes;
  final String mimeType;

  const PhotoDownloadResult({
    required this.success,
    this.expired = false,
    this.notFound = false,
    this.statusCode,
    this.bytes,
    this.mimeType = 'image/jpeg',
  });
}

class PullResult {
  final bool success;
  final List<Map<String, dynamic>> changes;
  final int latestVersion;
  final int? statusCode;
  final String? errorMessage;

  const PullResult({
    required this.success,
    this.changes = const [],
    this.latestVersion = 0,
    this.statusCode,
    this.errorMessage,
  });
}

class SyncResult {
  final bool success;
  final int latestVersion;
  final int syncedCount;
  final List<String>? appliedIds;
  final int? statusCode;
  final String? errorMessage;

  SyncResult({
    required this.success,
    required this.latestVersion,
    required this.syncedCount,
    this.appliedIds,
    this.statusCode,
    this.errorMessage,
  });
}

class SyncClient {
  final String baseUrl;
  final String deviceId;
  final String? sessionToken;
  final http.Client? _httpClient;

  SyncClient({
    required String baseUrl,
    required this.deviceId,
    this.sessionToken,
    http.Client? httpClient,
  })  : baseUrl = normalizeServerBaseUrl(baseUrl),
        _httpClient = httpClient;

  Map<String, String> _buildHeaders({String? contentType}) {
    final headers = <String, String>{};
    if (contentType != null) {
      headers['Content-Type'] = contentType;
    }
    final cleanToken = sessionToken?.trim();
    if (cleanToken != null && cleanToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $cleanToken';
    }
    return headers;
  }

  // Pull new notes updated on server since localVersion with structured error reporting
  Future<PullResult> pullChangesResult({
    required String sku,
    required int sinceVersion,
    String? shareId,
  }) async {
    if (baseUrl.isEmpty) {
      return PullResult(
        success: false,
        errorMessage: lookupL10n().errorSyncServerUrlNotConfigured,
      );
    }
    try {
      final cleanShareId = shareId?.trim().toUpperCase();
      final cleanDeviceId = deviceId.trim();
      final uri = Uri.parse('$baseUrl/api/sync/pull').replace(
        queryParameters: {
          'sku': sku,
          'since': sinceVersion.toString(),
          if (cleanShareId != null && cleanShareId.isNotEmpty) 'shareId': cleanShareId,
          if (cleanDeviceId.isNotEmpty) 'deviceId': cleanDeviceId,
        },
      );
      final headers = _buildHeaders();
      final response = await (_httpClient != null
              ? _httpClient.get(uri, headers: headers.isNotEmpty ? headers : null)
              : http.get(uri, headers: headers.isNotEmpty ? headers : null))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map) {
          final changes = data['changes'] is List
              ? (data['changes'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : const <Map<String, dynamic>>[];
          final latestVersion = (data['latestVersion'] is num)
              ? (data['latestVersion'] as num).toInt()
              : 0;
          return PullResult(
            success: true,
            changes: changes,
            latestVersion: latestVersion,
            statusCode: 200,
          );
        }
        return PullResult(
          success: false,
          statusCode: 200,
          errorMessage: lookupL10n().errorServerRespondedWithStatus(response.statusCode),
        );
      }

      return PullResult(
        success: false,
        statusCode: response.statusCode,
        errorMessage: lookupL10n().errorServerRespondedWithStatus(response.statusCode),
      );
    } catch (e) {
      return PullResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  // Pull new notes updated on server since localVersion
  Future<List<Map<String, dynamic>>> pullChanges({
    required String sku,
    required int sinceVersion,
    String? shareId,
  }) async {
    return (await pullChangesResult(
      sku: sku,
      sinceVersion: sinceVersion,
      shareId: shareId,
    ))
        .changes;
  }

  // Push local dirty/unsynced incident notes to server
  Future<SyncResult> pushChanges({
    required String sku,
    required List<IncidentNote> localNotes,
    String? shareId,
  }) async {
    if (localNotes.isEmpty) {
      return SyncResult(success: true, latestVersion: 0, syncedCount: 0);
    }
    if (baseUrl.isEmpty) {
      return SyncResult(
        success: false,
        latestVersion: 0,
        syncedCount: 0,
        errorMessage: lookupL10n().errorSyncServerUrlNotConfigured,
      );
    }

    try {
      final cleanShareId = shareId?.trim().toUpperCase();
      final uri = Uri.parse('$baseUrl/api/sync/push');
      final payload = {
        'sku': sku,
        'deviceId': deviceId,
        if (cleanShareId != null && cleanShareId.isNotEmpty) 'shareId': cleanShareId,
        'changes': localNotes.map((n) => {
          'id': n.id,
          'sku': n.sku,
          'teamNumber': n.teamNumber,
          'matchId': n.matchId,
          'ruleCodes': jsonDecode(n.ruleCodesJson),
          'severity': n.severity,
          'notes': n.notes,
          'refereeName': n.refereeName,
          'deviceId': n.deviceId,
          'createdAt': n.createdAt,
          'updatedAt': n.updatedAt,
          'editHistory': parseNoteEditHistory(n.editHistoryJson).map((e) => e.toJson()).toList(),
          'photoIds': parsePhotoIdsList(n.photoIdsJson),
          'reports': parseNoteReports(n.reportsJson).map((e) => e.toJson()).toList(),
          'forJudges': n.forJudges,
          'isDeleted': n.isDeleted,
          'version': n.version,
        }).toList(),
      };

      final headers = _buildHeaders(contentType: 'application/json');
      final response = await (_httpClient != null
              ? _httpClient.post(
                  uri,
                  headers: headers,
                  body: jsonEncode(payload),
                )
              : http.post(
                  uri,
                  headers: headers,
                  body: jsonEncode(payload),
                ))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final map = data is Map ? data : const {};
        if (map['success'] == false) {
          return SyncResult(
            success: false,
            latestVersion: 0,
            syncedCount: 0,
            statusCode: 200,
            errorMessage: map['error']?.toString() ??
                lookupL10n().errorServerRespondedWithStatus(response.statusCode),
          );
        }
        final appliedIds = map['appliedIds'] is List
            ? (map['appliedIds'] as List)
                .where((e) => e != null)
                .map((e) => e.toString())
                .toList()
            : null;
        return SyncResult(
          success: true,
          latestVersion: (map['latestVersion'] is num) ? (map['latestVersion'] as num).toInt() : 0,
          syncedCount: (map['appliedCount'] is num) ? (map['appliedCount'] as num).toInt() : localNotes.length,
          appliedIds: appliedIds,
          statusCode: 200,
        );
      } else {
        return SyncResult(
          success: false,
          latestVersion: 0,
          syncedCount: 0,
          statusCode: response.statusCode,
          errorMessage: lookupL10n().errorServerRespondedWithStatus(response.statusCode),
        );
      }
    } catch (e) {
      return SyncResult(
        success: false,
        latestVersion: 0,
        syncedCount: 0,
        errorMessage: e.toString(),
      );
    }
  }

  /// Upload a compressed photo blob to the sync server for an active share session.
  Future<bool> uploadPhoto({
    required String id,
    required String noteId,
    required String sku,
    required String shareId,
    required Uint8List bytes,
    String mimeType = 'image/jpeg',
  }) async {
    if (baseUrl.isEmpty || bytes.isEmpty) return false;
    final cleanShareId = shareId.trim().toUpperCase();
    final cleanDeviceId = deviceId.trim();
    if (cleanShareId.isEmpty || cleanDeviceId.isEmpty) return false;

    try {
      final uri = Uri.parse('$baseUrl/api/photos/upload').replace(
        queryParameters: {
          'id': id,
          'noteId': noteId,
          'sku': sku,
          'shareId': cleanShareId,
          'deviceId': cleanDeviceId,
        },
      );
      final headers = _buildHeaders(contentType: mimeType);
      final response = await (_httpClient != null
              ? _httpClient.post(
                  uri,
                  headers: headers,
                  body: bytes,
                )
              : http.post(
                  uri,
                  headers: headers,
                  body: bytes,
                ))
          .timeout(const Duration(seconds: 15));

      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Download a compressed photo blob from the sync server.
  Future<PhotoDownloadResult> downloadPhoto({
    required String id,
    required String sku,
    required String shareId,
  }) async {
    if (baseUrl.isEmpty) {
      return const PhotoDownloadResult(success: false);
    }
    final cleanShareId = shareId.trim().toUpperCase();
    final cleanDeviceId = deviceId.trim();
    if (cleanShareId.isEmpty || cleanDeviceId.isEmpty) {
      return const PhotoDownloadResult(success: false);
    }

    try {
      final uri = Uri.parse('$baseUrl/api/photos/${Uri.encodeComponent(id)}').replace(
        queryParameters: {
          'sku': sku,
          'shareId': cleanShareId,
          'deviceId': cleanDeviceId,
        },
      );
      final headers = _buildHeaders();
      final response = await (_httpClient != null
              ? _httpClient.get(uri, headers: headers.isNotEmpty ? headers : null)
              : http.get(uri, headers: headers.isNotEmpty ? headers : null))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        final contentType = response.headers['content-type']?.split(';').first.trim();
        return PhotoDownloadResult(
          success: true,
          statusCode: 200,
          bytes: response.bodyBytes,
          mimeType: (contentType != null && contentType.isNotEmpty) ? contentType : 'image/jpeg',
        );
      }
      if (response.statusCode == 410) {
        return PhotoDownloadResult(
          success: false,
          expired: true,
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode == 404) {
        return PhotoDownloadResult(
          success: false,
          notFound: true,
          statusCode: response.statusCode,
        );
      }
      return PhotoDownloadResult(
        success: false,
        statusCode: response.statusCode,
      );
    } catch (_) {
      return const PhotoDownloadResult(success: false);
    }
  }

  /// Delete an incident photo from the sync server.
  Future<bool> deletePhoto({
    required String id,
    required String sku,
    required String shareId,
  }) async {
    if (baseUrl.isEmpty) return false;
    final cleanShareId = shareId.trim().toUpperCase();
    final cleanDeviceId = deviceId.trim();
    if (cleanShareId.isEmpty || cleanDeviceId.isEmpty) return false;

    try {
      final uri = Uri.parse('$baseUrl/api/photos/${Uri.encodeComponent(id)}').replace(
        queryParameters: {
          'sku': sku,
          'shareId': cleanShareId,
          'deviceId': cleanDeviceId,
        },
      );
      final headers = _buildHeaders();
      final response = await (_httpClient != null
              ? _httpClient.delete(uri, headers: headers.isNotEmpty ? headers : null)
              : http.delete(uri, headers: headers.isNotEmpty ? headers : null))
          .timeout(const Duration(seconds: 8));

      return response.statusCode == 200 || response.statusCode == 404;
    } catch (_) {
      return false;
    }
  }
}
