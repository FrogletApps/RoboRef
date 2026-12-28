import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../../database/app_database.dart';
import '../../../core/network/sync_client.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../sharing/state/moderation_controller.dart';
import '../../sharing/state/share_controller.dart';
import '../models/note_edit_entry.dart';
import '../models/note_report_entry.dart';
import '../services/photo_constants.dart';

/// Returns true if a note with [severity] requires at least one rule violation.
bool severityRequiresRuleViolation(String severity) {
  final normalized = severity.trim().toLowerCase();
  return normalized == 'minor' || normalized == 'major';
}

/// Returns true if [ruleCodes] contains at least one non-empty rule code.
bool hasValidRuleViolation(Iterable<String> ruleCodes) {
  return ruleCodes.any((code) => code.trim().isNotEmpty);
}

class PendingPhotoAttachment {
  final String id;
  final Uint8List bytes;
  final String mimeType;
  final bool isExisting;

  const PendingPhotoAttachment({
    required this.id,
    required this.bytes,
    this.mimeType = 'image/jpeg',
    this.isExisting = false,
  });
}

final syncClientHttpClientProvider = Provider<http.Client?>((ref) => null);

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

// Unfiltered stream of all non-deleted notes for the currently active tournament SKU.
// Used by referee name resolution and admin User Reports so hiding a participant locally
// never breaks disambiguation or hides reported content from admins.
final rawActiveTournamentNotesProvider = StreamProvider.autoDispose<List<IncidentNote>>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      final currentSku = ref.watch(syncSettingsProvider.select((s) => s.currentSku));
      return db.watchNotesForSku(currentSku);
    } catch (_) {
      return Stream.value(<IncidentNote>[]);
    }
  },
  retry: (_, __) => null,
);

// Stream of visible notes for the currently active tournament SKU (excludes locally hidden participants).
final activeTournamentNotesProvider = StreamProvider.autoDispose<List<IncidentNote>>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      final currentSku = ref.watch(syncSettingsProvider.select((s) => s.currentSku));
      final hiddenDeviceIds = ref.watch(hiddenParticipantsProvider);
      return db.watchNotesForSku(currentSku).map((notes) => hiddenDeviceIds.isEmpty
          ? notes
          : notes
              .where((note) => !hiddenDeviceIds.contains(note.deviceId.trim()))
              .toList());
    } catch (_) {
      return Stream.value(<IncidentNote>[]);
    }
  },
  retry: (_, __) => null,
);

// Stream of active (non-deleted) photos for a single incident note
final notePhotosProvider = StreamProvider.autoDispose.family<List<NotePhoto>, String>(
  (ref, noteId) {
    try {
      final db = ref.watch(databaseProvider);
      return db.watchPhotosForNote(noteId);
    } catch (_) {
      return Stream.value(<NotePhoto>[]);
    }
  },
  retry: (_, __) => null,
);

class IncidentController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  AppDatabase get _db => ref.read(databaseProvider);
  SyncSettingsState get _settings => ref.read(syncSettingsProvider);

  // Add a new incident note
  Future<void> addNote({
    required String teamNumber,
    String? matchId,
    required List<String> ruleCodes,
    required String severity,
    required String notes,
    List<PendingPhotoAttachment> photos = const [],
    bool forJudges = false,
  }) async {
    if (severityRequiresRuleViolation(severity) && !hasValidRuleViolation(ruleCodes)) {
      throw ArgumentError.value(
        ruleCodes,
        'ruleCodes',
        'Minor and Major notes require at least one rule violation.',
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final noteId = const Uuid().v4();
    final cappedPhotos = photos.take(kMaxPhotosPerNote).toList();
    final photoIds = cappedPhotos.map((p) => p.id).toList();

    await _db.into(_db.incidentNotes).insert(
      IncidentNotesCompanion(
        id: Value(noteId),
        sku: Value(_settings.currentSku),
        teamNumber: Value(teamNumber.trim().toUpperCase()),
        matchId: Value(matchId?.trim().toUpperCase()),
        ruleCodesJson: Value(jsonEncode(ruleCodes)),
        severity: Value(severity),
        notes: Value(notes.trim()),
        refereeName: Value(_settings.refereeName),
        deviceId: Value(_settings.deviceId),
        createdAt: Value(now),
        updatedAt: Value(now),
        photoIdsJson: Value(jsonEncode(photoIds)),
        forJudges: Value(forJudges),
        isDeleted: const Value(false),
        version: const Value(0),
        isSynced: const Value(false),
      ),
    );

    if (cappedPhotos.isNotEmpty) {
      final photoCompanions = <NotePhotosCompanion>[];
      for (int i = 0; i < cappedPhotos.length; i++) {
        final photo = cappedPhotos[i];
        photoCompanions.add(
          NotePhotosCompanion.insert(
            id: photo.id,
            noteId: noteId,
            sku: _settings.currentSku,
            mimeType: Value(photo.mimeType),
            bytes: Value(photo.bytes),
            sizeBytes: Value(photo.bytes.lengthInBytes),
            createdAt: now + i,
            isDeleted: const Value(false),
            isSynced: const Value(false),
            serverExpired: const Value(false),
          ),
        );
      }
      await _db.insertLocalPhotos(photoCompanions);
    }

    await _db.upsertRefereeName(
      deviceId: _settings.deviceId,
      refereeName: _settings.refereeName,
      updatedAt: now,
      isAuthoritative: true,
    );

    // Trigger sync in background
    triggerSync();
  }

  // Update an existing incident note
  Future<void> updateNote({
    required String id,
    required String teamNumber,
    String? matchId,
    required List<String> ruleCodes,
    required String severity,
    required String notes,
    List<String>? keepPhotoIds,
    List<PendingPhotoAttachment> addedPhotos = const [],
    bool? forJudges,
  }) async {
    if (severityRequiresRuleViolation(severity) && !hasValidRuleViolation(ruleCodes)) {
      throw ArgumentError.value(
        ruleCodes,
        'ruleCodes',
        'Minor and Major notes require at least one rule violation.',
      );
    }

    final existing = await (_db.select(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (existing == null) return;

    final cleanTeamNumber = teamNumber.trim().toUpperCase();
    final cleanMatchId = (matchId == null || matchId.trim().isEmpty)
        ? null
        : matchId.trim().toUpperCase();
    final cleanSeverity = severity.trim().toLowerCase();
    final cleanNotes = notes.trim();
    final nextForJudges = forJudges ?? existing.forJudges;
    final existingRuleCodes = parseRuleCodesList(existing.ruleCodesJson);
    final existingPhotoIds = parsePhotoIdsList(existing.photoIdsJson);

    final bool updatingPhotos = keepPhotoIds != null || addedPhotos.isNotEmpty;
    final List<String> retainedIds = updatingPhotos
        ? (keepPhotoIds ?? existingPhotoIds).where((pid) => pid.trim().isNotEmpty).toList()
        : existingPhotoIds;
    final int remainingSlots = (kMaxPhotosPerNote - retainedIds.length).clamp(0, kMaxPhotosPerNote);
    final List<PendingPhotoAttachment> newPhotosToAdd = updatingPhotos
        ? addedPhotos.where((p) => !retainedIds.contains(p.id)).take(remainingSlots).toList()
        : const [];
    final List<String> nextPhotoIds = [
      ...retainedIds,
      ...newPhotosToAdd.map((p) => p.id),
    ].take(kMaxPhotosPerNote).toList();

    final changes = computeNoteEditChanges(
      oldTeamNumber: existing.teamNumber,
      newTeamNumber: cleanTeamNumber,
      oldMatchId: existing.matchId,
      newMatchId: cleanMatchId,
      oldSeverity: existing.severity,
      newSeverity: cleanSeverity,
      oldRuleCodes: existingRuleCodes,
      newRuleCodes: ruleCodes,
      oldNotes: existing.notes,
      newNotes: cleanNotes,
      oldPhotoIds: updatingPhotos ? existingPhotoIds : null,
      newPhotoIds: updatingPhotos ? nextPhotoIds : null,
      oldForJudges: existing.forJudges,
      newForJudges: nextForJudges,
    );

    if (changes.isEmpty) {
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedAt = now <= existing.updatedAt ? existing.updatedAt + 1 : now;

    final updatedHistory = [
      ...parseNoteEditHistory(existing.editHistoryJson),
      NoteEditEntry(
        editedBy: _settings.refereeName,
        editedByDeviceId: _settings.deviceId,
        editedAt: updatedAt,
        changes: changes,
      ),
    ];

    if (updatingPhotos) {
      final removedIds = existingPhotoIds.where((pid) => !nextPhotoIds.contains(pid)).toList();
      if (removedIds.isNotEmpty) {
        await _db.markPhotosDeletedLocally(removedIds);
      }
      if (newPhotosToAdd.isNotEmpty) {
        final photoCompanions = <NotePhotosCompanion>[];
        for (int i = 0; i < newPhotosToAdd.length; i++) {
          final photo = newPhotosToAdd[i];
          photoCompanions.add(
            NotePhotosCompanion.insert(
              id: photo.id,
              noteId: id,
              sku: existing.sku,
              mimeType: Value(photo.mimeType),
              bytes: Value(photo.bytes),
              sizeBytes: Value(photo.bytes.lengthInBytes),
              createdAt: updatedAt + i,
              isDeleted: const Value(false),
              isSynced: const Value(false),
              serverExpired: const Value(false),
            ),
          );
        }
        await _db.insertLocalPhotos(photoCompanions);
      }
    }

    await (_db.update(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).write(
      IncidentNotesCompanion(
        teamNumber: Value(cleanTeamNumber),
        matchId: Value(cleanMatchId),
        ruleCodesJson: Value(jsonEncode(ruleCodes)),
        severity: Value(cleanSeverity),
        notes: Value(cleanNotes),
        updatedAt: Value(updatedAt),
        editHistoryJson: Value(encodeNoteEditHistory(updatedHistory)),
        photoIdsJson: updatingPhotos ? Value(jsonEncode(nextPhotoIds)) : const Value.absent(),
        forJudges: Value(nextForJudges),
        isSynced: const Value(false),
      ),
    );
    await _db.upsertRefereeName(
      deviceId: _settings.deviceId,
      refereeName: _settings.refereeName,
      updatedAt: updatedAt,
      isAuthoritative: true,
    );

    // Trigger sync in background
    triggerSync();
  }

  // Delete an incident note (soft delete for sync tombstones)
  Future<void> deleteNote(String id) async {
    final existing = await (_db.select(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedAt = (existing != null && now <= existing.updatedAt) ? existing.updatedAt + 1 : now;
    await (_db.update(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).write(
      IncidentNotesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(updatedAt),
        isSynced: const Value(false),
      ),
    );
    await _db.markPhotosDeletedForNote(id);

    triggerSync();
  }

  /// Report/flag an incident note for review by the event admin.
  /// Returns `true` if a new report was recorded, or `false` if this device
  /// already reported the note or the note no longer exists.
  Future<bool> reportNote(String id) async {
    final existing = await (_db.select(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (existing == null || existing.isDeleted) return false;

    final existingReports = parseNoteReports(existing.reportsJson);
    final reporterDeviceId = _settings.deviceId.trim();
    if (reporterDeviceId.isNotEmpty &&
        existingReports.any((r) => r.reportedByDeviceId.trim() == reporterDeviceId)) {
      return false;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedAt = now <= existing.updatedAt ? existing.updatedAt + 1 : now;
    final updatedReports = [
      ...existingReports,
      NoteReportEntry(
        reportedBy: _settings.refereeName,
        reportedByDeviceId: _settings.deviceId,
        reportedAt: updatedAt,
      ),
    ];

    await (_db.update(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).write(
      IncidentNotesCompanion(
        updatedAt: Value(updatedAt),
        reportsJson: Value(encodeNoteReports(updatedReports)),
        isSynced: const Value(false),
      ),
    );
    await _db.upsertRefereeName(
      deviceId: _settings.deviceId,
      refereeName: _settings.refereeName,
      updatedAt: updatedAt,
      isAuthoritative: true,
    );

    triggerSync();
    return true;
  }

  /// Attempt an immediate download for a single remote photo that is not yet cached locally.
  Future<bool> retryDownloadPhoto(String photoId) async {
    if (!ref.mounted) return false;
    final settings = ref.read(syncSettingsProvider);
    final event = await _db.getEventBySku(settings.currentSku);
    if (!ref.mounted) return false;
    final shareId = event?.shareId?.trim().toUpperCase();
    if (event == null || !event.isShared || shareId == null || shareId.isEmpty) {
      return false;
    }

    final client = SyncClient(
      baseUrl: settings.serverUrl,
      deviceId: settings.deviceId,
      sessionToken: event.shareSessionToken ?? event.shareAdminToken,
      httpClient: ref.read(syncClientHttpClientProvider) ??
          ref.read(syncSettingsHttpClientProvider),
    );

    final result = await client.downloadPhoto(
      id: photoId,
      sku: settings.currentSku,
      shareId: shareId,
    );
    if (!ref.mounted) return false;

    if (result.success && result.bytes != null) {
      await _db.saveDownloadedPhotoBytes(
        id: photoId,
        bytes: result.bytes!,
        mimeType: result.mimeType,
      );
      return true;
    }
    if (result.statusCode == 401 || result.statusCode == 403) {
      unawaited(
        ref.read(shareControllerProvider.notifier).refreshShareStatus(settings.currentSku),
      );
    }
    if (result.expired) {
      await _db.markPhotoServerExpired(photoId);
    }
    return false;
  }

  static const int _photoRetentionMs = 60 * 24 * 60 * 60 * 1000;

  bool _isSessionAuthOrMissingStatus(int? statusCode) =>
      statusCode == 401 || statusCode == 403 || statusCode == 404 || statusCode == 410;

  bool _isPhotoLikelyExpired(NotePhoto photo, PhotoDownloadResult result) {
    if (result.expired) return true;
    if (result.notFound) {
      final ageMs = DateTime.now().millisecondsSinceEpoch - photo.createdAt;
      return ageMs >= _photoRetentionMs;
    }
    return false;
  }

  Future<void>? _activeSyncFuture;
  bool _pendingSync = false;
  bool _pendingFullResync = false;

  // Sync with remote server (push local changes, pull remote changes, then sync photos)
  Future<void> triggerSync({bool quiet = false, bool fullResync = false}) async {
    if (_activeSyncFuture != null) {
      _pendingSync = true;
      if (fullResync) {
        _pendingFullResync = true;
      }
      await _activeSyncFuture;
      return;
    }

    var nextFullResync = fullResync;
    final future = () async {
      do {
        _pendingSync = false;
        final runFull = nextFullResync || _pendingFullResync;
        _pendingFullResync = false;
        nextFullResync = false;
        await _performSync(quiet: quiet, fullResync: runFull);
      } while (_pendingSync && ref.mounted);
    }();
    _activeSyncFuture = future;
    try {
      await future;
    } finally {
      _activeSyncFuture = null;
      _pendingSync = false;
      _pendingFullResync = false;
    }
  }

  bool _parseDynamicBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    return raw?.toString().toLowerCase() == 'true';
  }

  Future<Map<String, Map<String, dynamic>>> _applyPulledChanges(
    List<Map<String, dynamic>> remoteNotes,
  ) async {
    final remoteById = <String, Map<String, dynamic>>{};
    if (remoteNotes.isEmpty) return remoteById;

    final companions = <IncidentNotesCompanion>[];
    final affectedNoteIds = <String>{};

    for (final r in remoteNotes) {
      final hasEditHistory = r.containsKey('editHistory') && r['editHistory'] != null;
      final parsedEditHistory = hasEditHistory
          ? encodeNoteEditHistory(parseNoteEditHistoryDynamic(r['editHistory']))
          : null;
      final hasPhotoIds = r.containsKey('photoIds') && r['photoIds'] != null;
      final parsedPhotoIds = hasPhotoIds ? parsePhotoIdsDynamic(r['photoIds']) : null;
      final hasReports = r.containsKey('reports') && r['reports'] != null;
      final parsedReports = hasReports
          ? encodeNoteReports(parseNoteReportsDynamic(r['reports']))
          : null;
      final hasForJudges = r.containsKey('forJudges') && r['forJudges'] != null;
      final parsedForJudges = _parseDynamicBool(r['forJudges']);
      final noteId = r['id'] as String;
      final noteSku = r['sku'] as String;
      final createdAt = r['createdAt'] as int;
      final isDeleted = _parseDynamicBool(r['isDeleted']);

      remoteById[noteId] = r;
      affectedNoteIds.add(noteId);

      companions.add(
        IncidentNotesCompanion(
          id: Value(noteId),
          sku: Value(noteSku),
          teamNumber: Value(r['teamNumber'] as String),
          matchId: Value(r['matchId'] as String?),
          ruleCodesJson: Value(jsonEncode(r['ruleCodes'] ?? [])),
          severity: Value(r['severity'] as String),
          notes: Value(r['notes'] as String),
          refereeName: Value(r['refereeName'] as String),
          deviceId: Value(r['deviceId'] as String),
          createdAt: Value(createdAt),
          updatedAt: Value(r['updatedAt'] as int),
          editHistoryJson: parsedEditHistory != null
              ? Value(parsedEditHistory)
              : const Value.absent(),
          photoIdsJson: parsedPhotoIds != null
              ? Value(jsonEncode(parsedPhotoIds))
              : const Value.absent(),
          reportsJson: parsedReports != null
              ? Value(parsedReports)
              : const Value.absent(),
          forJudges: hasForJudges ? Value(parsedForJudges) : const Value.absent(),
          isDeleted: Value(isDeleted),
          version: Value(r['version'] as int? ?? 0),
          isSynced: const Value(true),
        ),
      );
    }

    await _db.upsertRemoteNotes(companions);

    // Reconcile photos from the final merged DB state so stale remote tombstones
    // never wipe cached photos for newer local notes.
    final mergedNotes = await _db.getNotesByIds(affectedNoteIds.toList());
    for (final note in mergedNotes) {
      await _db.reconcileRemoteNotePhotos(
        noteId: note.id,
        sku: note.sku,
        photoIds: parsePhotoIdsList(note.photoIdsJson),
        createdAt: note.createdAt,
        noteIsDeleted: note.isDeleted,
      );
    }

    return remoteById;
  }

  Future<Set<String>> _markConfirmedPushedNotes(
    List<IncidentNote> pushedNotes,
    SyncResult pushResult,
  ) async {
    final confirmedIds = <String>{};
    if (!pushResult.success) return confirmedIds;

    if (pushResult.appliedIds != null) {
      final allowed = pushedNotes.map((n) => n.id).toSet();
      final idsToMark = pushResult.appliedIds!
          .where((id) => allowed.contains(id))
          .toList();
      if (idsToMark.isNotEmpty) {
        await _db.markNotesAsSynced(idsToMark);
        confirmedIds.addAll(idsToMark);
      }
    } else if (pushResult.syncedCount >= pushedNotes.length) {
      final idsToMark = pushedNotes.map((n) => n.id).toList();
      await _db.markNotesAsSynced(idsToMark);
      confirmedIds.addAll(idsToMark);
    }
    return confirmedIds;
  }

  Future<void> _performSync({bool quiet = false, bool fullResync = false}) async {
    if (!ref.mounted) return;
    final settings = ref.read(syncSettingsProvider);
    final notifier = ref.read(syncSettingsProvider.notifier);

    var syncingStarted = false;
    String? syncError;
    try {
      // Only sync if the current event is shared online with an active share session
      final event = await _db.getEventBySku(settings.currentSku);
      if (!ref.mounted) return;
      final shareId = event?.shareId?.trim().toUpperCase();
      if (event == null || !event.isShared || shareId == null || shareId.isEmpty) {
        notifier.setSyncing(false);
        return;
      }

      notifier.setSyncing(true);
      syncingStarted = true;

      final client = SyncClient(
        baseUrl: settings.serverUrl,
        deviceId: settings.deviceId,
        sessionToken: event.shareSessionToken ?? event.shareAdminToken,
        httpClient: ref.read(syncClientHttpClientProvider) ??
            ref.read(syncSettingsHttpClientProvider),
      );

      // 1. Upload locally added photos first so peers can download them immediately upon pulling notes
      await _uploadUnsyncedPhotosForSku(
        client: client,
        sku: settings.currentSku,
        shareId: shareId,
      );

      // 2. Push dirty local records for the active shared event SKU only
      final justPushedIds = <String>{};
      final unsynced = (await _db.getUnsyncedNotes())
          .where((n) => n.sku == settings.currentSku)
          .toList();
      if (unsynced.isNotEmpty) {
        final pushResult = await client.pushChanges(
          sku: settings.currentSku,
          localNotes: unsynced,
          shareId: shareId,
        );

        if (!pushResult.success) {
          if (_isSessionAuthOrMissingStatus(pushResult.statusCode)) {
            await ref
                .read(shareControllerProvider.notifier)
                .refreshShareStatus(settings.currentSku);
            if (!ref.mounted) return;
            final refreshed = await _db.getEventBySku(settings.currentSku);
            if (refreshed == null || !refreshed.isShared) {
              syncError = null;
              return;
            }
          }
          syncError ??= pushResult.errorMessage;
        } else {
          justPushedIds.addAll(await _markConfirmedPushedNotes(unsynced, pushResult));
        }
      }

      // 3. Pull remote records since local latest version (or since 0 on full resync)
      final latestLocalVersion = await _db.getLatestNoteVersion(settings.currentSku);
      final isFullPull = fullResync || latestLocalVersion == 0;
      final sinceVersion = fullResync ? 0 : latestLocalVersion;
      final pullResult = await client.pullChangesResult(
        sku: settings.currentSku,
        sinceVersion: sinceVersion,
        shareId: shareId,
      );

      if (!pullResult.success) {
        if (_isSessionAuthOrMissingStatus(pullResult.statusCode)) {
          await ref
              .read(shareControllerProvider.notifier)
              .refreshShareStatus(settings.currentSku);
          if (!ref.mounted) return;
          final refreshed = await _db.getEventBySku(settings.currentSku);
          if (refreshed == null || !refreshed.isShared) {
            syncError = null;
            return;
          }
        }
        syncError ??= pullResult.errorMessage;
      } else {
        final remoteById = await _applyPulledChanges(pullResult.changes);

        // 3b. Reconcile any local notes missing from or ahead of the server on a full pull
        if (isFullPull && ref.mounted) {
          final allLocalNotes = await _db.getAllNotesForSku(settings.currentSku);
          final notesNeedingPush = <IncidentNote>[];
          final photoIdsToReupload = <String>{};

          String reportKey(NoteReportEntry e) {
            final deviceId = e.reportedByDeviceId.trim();
            if (deviceId.isNotEmpty) {
              return '$deviceId|${e.reportedAt}';
            }
            return '${e.reportedBy.trim()}|${e.reportedAt}';
          }

          String historyKey(NoteEditEntry e) =>
              '${e.editedAt}|${e.editedByDeviceId}|${e.editedBy}';

          for (final local in allLocalNotes) {
            if (justPushedIds.contains(local.id) && local.isSynced) {
              continue;
            }
            final remote = remoteById[local.id];
            if (remote == null) {
              notesNeedingPush.add(local);
              if (!local.isDeleted) {
                photoIdsToReupload.addAll(parsePhotoIdsList(local.photoIdsJson));
              }
              continue;
            }

            final remoteUpdatedAt = (remote['updatedAt'] is num)
                ? (remote['updatedAt'] as num).toInt()
                : 0;
            var needsPush = !local.isSynced || local.updatedAt > remoteUpdatedAt;

            if (!needsPush && local.updatedAt == remoteUpdatedAt) {
              final remoteIsDeleted = _parseDynamicBool(remote['isDeleted']);
              if (local.isDeleted && !remoteIsDeleted) {
                needsPush = true;
              }
              if (local.forJudges &&
                  remote.containsKey('forJudges') &&
                  !_parseDynamicBool(remote['forJudges'])) {
                needsPush = true;
              }
              if (!local.isDeleted && remote.containsKey('photoIds')) {
                final localPhotoIds = parsePhotoIdsList(local.photoIdsJson);
                final remotePhotoIds = parsePhotoIdsDynamic(remote['photoIds']).toSet();
                final missingPhotoIds =
                    localPhotoIds.where((id) => !remotePhotoIds.contains(id)).toList();
                if (missingPhotoIds.isNotEmpty) {
                  needsPush = true;
                  photoIdsToReupload.addAll(missingPhotoIds);
                }
              }
              if (remote.containsKey('reports')) {
                final localReports = parseNoteReports(local.reportsJson);
                final remoteReportKeys = parseNoteReportsDynamic(remote['reports'])
                    .map(reportKey)
                    .toSet();
                if (localReports.any((r) => !remoteReportKeys.contains(reportKey(r)))) {
                  needsPush = true;
                }
              }
              if (remote.containsKey('editHistory')) {
                final localHistory = parseNoteEditHistory(local.editHistoryJson);
                final remoteHistoryKeys = parseNoteEditHistoryDynamic(remote['editHistory'])
                    .map(historyKey)
                    .toSet();
                if (localHistory.any((h) => !remoteHistoryKeys.contains(historyKey(h)))) {
                  needsPush = true;
                }
              }
            }

            if (needsPush) {
              notesNeedingPush.add(local);
            }
          }

          if (notesNeedingPush.isNotEmpty && ref.mounted) {
            if (photoIdsToReupload.isNotEmpty) {
              await _db.markCachedPhotosUnsynced(photoIdsToReupload.toList());
              await _uploadUnsyncedPhotosForSku(
                client: client,
                sku: settings.currentSku,
                shareId: shareId,
              );
            }
            await _db.markNotesAsUnsynced(notesNeedingPush.map((n) => n.id).toList());
            final reconcilePush = await client.pushChanges(
              sku: settings.currentSku,
              localNotes: notesNeedingPush,
              shareId: shareId,
            );
            if (!reconcilePush.success) {
              syncError ??= reconcilePush.errorMessage;
            } else {
              await _markConfirmedPushedNotes(notesNeedingPush, reconcilePush);
              final postPushVersion = await _db.getLatestNoteVersion(settings.currentSku);
              final followUpPull = await client.pullChangesResult(
                sku: settings.currentSku,
                sinceVersion: postPushVersion,
                shareId: shareId,
              );
              if (followUpPull.success && followUpPull.changes.isNotEmpty) {
                await _applyPulledChanges(followUpPull.changes);
              }
            }
          }
        }
      }

      // 4. Delete removed photos on server and download missing remote photos locally
      await _deleteAndDownloadPhotosForSku(
        client: client,
        sku: settings.currentSku,
        shareId: shareId,
      );
    } catch (e) {
      syncError = e.toString();
    } finally {
      if (syncingStarted && ref.mounted) {
        notifier.setSyncing(false, error: syncError);
      }
    }
  }

  Future<void> _uploadUnsyncedPhotosForSku({
    required SyncClient client,
    required String sku,
    required String shareId,
  }) async {
    final unsyncedPhotos = await _db.getUnsyncedPhotosForSku(sku);
    for (final photo in unsyncedPhotos) {
      if (!ref.mounted) return;
      if (!photo.isDeleted && photo.bytes != null && photo.bytes!.isNotEmpty) {
        final uploaded = await client.uploadPhoto(
          id: photo.id,
          noteId: photo.noteId,
          sku: sku,
          shareId: shareId,
          bytes: photo.bytes!,
          mimeType: photo.mimeType,
        );
        if (uploaded && ref.mounted) {
          await _db.markPhotoSynced(photo.id);
        }
      }
    }
  }

  Future<void> _deleteAndDownloadPhotosForSku({
    required SyncClient client,
    required String sku,
    required String shareId,
  }) async {
    // 4a. Push local photo deletions
    final unsyncedPhotos = await _db.getUnsyncedPhotosForSku(sku);
    for (final photo in unsyncedPhotos) {
      if (!ref.mounted) return;
      if (photo.isDeleted) {
        final deleted = await client.deletePhoto(
          id: photo.id,
          sku: sku,
          shareId: shareId,
        );
        if (deleted && ref.mounted) {
          await _db.markPhotoSynced(photo.id);
        }
      }
    }

    // 4b. Download missing remote photos so they are cached offline locally
    final pendingDownloads = await _db.getPendingDownloadPhotosForSku(sku);
    for (final photo in pendingDownloads) {
      if (!ref.mounted) return;
      final download = await client.downloadPhoto(
        id: photo.id,
        sku: sku,
        shareId: shareId,
      );
      if (!ref.mounted) return;
      if (download.success && download.bytes != null) {
        await _db.saveDownloadedPhotoBytes(
          id: photo.id,
          bytes: download.bytes!,
          mimeType: download.mimeType,
        );
      } else if (_isPhotoLikelyExpired(photo, download)) {
        await _db.markPhotoServerExpired(photo.id);
      }
    }
  }
}

final incidentControllerProvider =
    NotifierProvider<IncidentController, AsyncValue<void>>(IncidentController.new);
