import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../../database/app_database.dart';
import '../../../core/network/sync_client.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../models/note_edit_entry.dart';

final syncClientHttpClientProvider = Provider<http.Client?>((ref) => null);

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

// Stream of notes for the currently active tournament SKU
final activeTournamentNotesProvider = StreamProvider.autoDispose<List<IncidentNote>>((ref) {
  try {
    final db = ref.watch(databaseProvider);
    final settings = ref.watch(syncSettingsProvider);
    return db.watchNotesForSku(settings.currentSku).handleError((_) => <IncidentNote>[]);
  } catch (_) {
    return Stream.value(<IncidentNote>[]);
  }
});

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
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final noteId = const Uuid().v4();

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
        isDeleted: const Value(false),
        version: const Value(0),
        isSynced: const Value(false),
      ),
    );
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
  }) async {
    final existing = await (_db.select(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (existing == null) return;

    final cleanTeamNumber = teamNumber.trim().toUpperCase();
    final cleanMatchId = (matchId == null || matchId.trim().isEmpty)
        ? null
        : matchId.trim().toUpperCase();
    final cleanSeverity = severity.trim().toLowerCase();
    final cleanNotes = notes.trim();
    final existingRuleCodes = parseRuleCodesList(existing.ruleCodesJson);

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

    await (_db.update(_db.incidentNotes)..where((tbl) => tbl.id.equals(id))).write(
      IncidentNotesCompanion(
        teamNumber: Value(cleanTeamNumber),
        matchId: Value(cleanMatchId),
        ruleCodesJson: Value(jsonEncode(ruleCodes)),
        severity: Value(cleanSeverity),
        notes: Value(cleanNotes),
        updatedAt: Value(updatedAt),
        editHistoryJson: Value(encodeNoteEditHistory(updatedHistory)),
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

    triggerSync();
  }

  Future<void>? _activeSyncFuture;
  bool _pendingSync = false;

  // Sync with remote server (push local changes, pull remote changes)
  Future<void> triggerSync({bool quiet = false}) async {
    if (_activeSyncFuture != null) {
      _pendingSync = true;
      await _activeSyncFuture;
      return;
    }

    final future = _performSync(quiet: quiet);
    _activeSyncFuture = future;
    try {
      await future;
    } finally {
      _activeSyncFuture = null;
    }
  }

  Future<void> _performSync({bool quiet = false}) async {
    if (!ref.mounted) return;
    final settings = ref.read(syncSettingsProvider);
    final notifier = ref.read(syncSettingsProvider.notifier);

    // Only sync if the current event is shared online with an active share session
    final event = await _db.getEventBySku(settings.currentSku);
    if (!ref.mounted) return;
    final shareId = event?.shareId?.trim().toUpperCase();
    if (event == null || !event.isShared || shareId == null || shareId.isEmpty) {
      notifier.setSyncing(false);
      return;
    }

    notifier.setSyncing(true);

    final client = SyncClient(
      baseUrl: settings.serverUrl,
      deviceId: settings.deviceId,
      httpClient: ref.read(syncClientHttpClientProvider),
    );

    try {
      // 1. Push dirty local records for the active shared event SKU only
      final unsynced = (await _db.getUnsyncedNotes())
          .where((n) => n.sku == settings.currentSku)
          .toList();
      if (unsynced.isNotEmpty) {
        final pushResult = await client.pushChanges(
          sku: settings.currentSku,
          localNotes: unsynced,
          shareId: shareId,
        );

        if (pushResult.success) {
          await _db.markNotesAsSynced(unsynced.map((n) => n.id).toList());
        }
      }

      // 2. Pull remote records since local latest version
      final latestLocalVersion = await _db.getLatestNoteVersion(settings.currentSku);
      final remoteNotes = await client.pullChanges(
        sku: settings.currentSku,
        sinceVersion: latestLocalVersion,
        shareId: shareId,
      );

      if (remoteNotes.isNotEmpty) {
        final companions = remoteNotes.map((r) {
          final hasEditHistory = r.containsKey('editHistory') && r['editHistory'] != null;
          final parsedEditHistory = hasEditHistory
              ? encodeNoteEditHistory(parseNoteEditHistoryDynamic(r['editHistory']))
              : null;
          return IncidentNotesCompanion(
            id: Value(r['id'] as String),
            sku: Value(r['sku'] as String),
            teamNumber: Value(r['teamNumber'] as String),
            matchId: Value(r['matchId'] as String?),
            ruleCodesJson: Value(jsonEncode(r['ruleCodes'] ?? [])),
            severity: Value(r['severity'] as String),
            notes: Value(r['notes'] as String),
            refereeName: Value(r['refereeName'] as String),
            deviceId: Value(r['deviceId'] as String),
            createdAt: Value(r['createdAt'] as int),
            updatedAt: Value(r['updatedAt'] as int),
            editHistoryJson: parsedEditHistory != null
                ? Value(parsedEditHistory)
                : const Value.absent(),
            isDeleted: Value(r['isDeleted'] as bool? ?? false),
            version: Value(r['version'] as int? ?? 0),
            isSynced: const Value(true),
          );
        }).toList();

        await _db.upsertRemoteNotes(companions);
      }

      if (ref.mounted) {
        notifier.setSyncing(false);
      }
    } catch (e) {
      if (ref.mounted) {
        notifier.setSyncing(false, error: e.toString());
      }
    } finally {
      if (_pendingSync && ref.mounted) {
        _pendingSync = false;
        await _performSync(quiet: quiet);
      }
    }
  }
}

final incidentControllerProvider =
    NotifierProvider<IncidentController, AsyncValue<void>>(IncidentController.new);
