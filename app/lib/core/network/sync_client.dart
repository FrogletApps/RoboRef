import 'dart:convert';
import 'package:http/http.dart' as http;
import '../l10n/l10n.dart';
import '../../database/app_database.dart';
import '../../features/incidents/models/note_edit_entry.dart';
import '../../features/settings/state/sync_settings_controller.dart';

class SyncResult {
  final bool success;
  final int latestVersion;
  final int syncedCount;
  final String? errorMessage;

  SyncResult({
    required this.success,
    required this.latestVersion,
    required this.syncedCount,
    this.errorMessage,
  });
}

class SyncClient {
  final String baseUrl;
  final String deviceId;
  final http.Client? _httpClient;

  SyncClient({
    required String baseUrl,
    required this.deviceId,
    http.Client? httpClient,
  })  : baseUrl = normalizeServerBaseUrl(baseUrl),
        _httpClient = httpClient;

  // Pull new notes updated on server since localVersion
  Future<List<Map<String, dynamic>>> pullChanges({
    required String sku,
    required int sinceVersion,
    String? shareId,
  }) async {
    if (baseUrl.isEmpty) return [];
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
      final response = await (_httpClient != null ? _httpClient.get(uri) : http.get(uri))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['changes'] is List) {
          return (data['changes'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (e) {
      // Offline / server unreachable - gracefully return empty list
    }
    return [];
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
          'isDeleted': n.isDeleted,
          'version': n.version,
        }).toList(),
      };

      final response = await (_httpClient != null
              ? _httpClient.post(
                  uri,
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode(payload),
                )
              : http.post(
                  uri,
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode(payload),
                ))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final map = data is Map ? data : const {};
        return SyncResult(
          success: true,
          latestVersion: (map['latestVersion'] is num) ? (map['latestVersion'] as num).toInt() : 0,
          syncedCount: (map['appliedCount'] is num) ? (map['appliedCount'] as num).toInt() : localNotes.length,
        );
      } else {
        return SyncResult(
          success: false,
          latestVersion: 0,
          syncedCount: 0,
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
}
