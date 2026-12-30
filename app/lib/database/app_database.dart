import 'dart:convert';
import 'package:drift/drift.dart';
import 'tables/events_table.dart';
import 'tables/teams_table.dart';
import 'tables/matches_table.dart';
import 'tables/incident_notes_table.dart';
import 'tables/note_photos_table.dart';
import 'tables/referee_names_table.dart';
import 'connection/connection.dart' as impl;
import '../core/utils/sku_utils.dart';
import '../core/utils/team_utils.dart';
import '../core/utils/match_utils.dart';
import '../features/incidents/models/note_edit_entry.dart';
import '../features/incidents/models/note_report_entry.dart';
import '../features/incidents/services/photo_constants.dart';

part 'app_database.g.dart';

typedef RefereeNameObservation = ({
  String deviceId,
  String refereeName,
  int updatedAt,
  bool isAuthoritative,
  int? joinedAt,
});

@DriftDatabase(tables: [Events, Teams, Matches, IncidentNotes, RefereeNames, NotePhotos])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(impl.connect());

  AppDatabase.forTesting(QueryExecutor connection)
      : super(
          DatabaseConnection(
            connection is DatabaseConnection ? connection.executor : connection,
            closeStreamsSynchronously: true,
          ),
        );

  @override
  int get schemaVersion => 13;

  Future<Set<String>> _getTableColumns(String tableName) async {
    final rows = await customSelect('PRAGMA table_info("$tableName")').get();
    return rows
        .map((row) => row.data['name']?.toString().toLowerCase())
        .whereType<String>()
        .toSet();
  }

  Future<void> _migrateAndRepairSchema(Migrator m) async {
    final teamCols = await _getTableColumns(teams.actualTableName);
    if (!teamCols.contains('rank')) {
      await m.addColumn(teams, teams.rank);
    }

    final eventCols = await _getTableColumns(events.actualTableName);
    final missingEventColumns = <GeneratedColumn>[
      if (!eventCols.contains('venue')) events.venue,
      if (!eventCols.contains('city')) events.city,
      if (!eventCols.contains('region')) events.region,
      if (!eventCols.contains('is_hidden')) events.isHidden,
      if (!eventCols.contains('is_shared')) events.isShared,
      if (!eventCols.contains('share_id')) events.shareId,
      if (!eventCols.contains('share_role')) events.shareRole,
      if (!eventCols.contains('share_session_token')) events.shareSessionToken,
      if (!eventCols.contains('share_admin_token')) events.shareAdminToken,
      if (!eventCols.contains('admin_referee_name')) events.adminRefereeName,
      if (!eventCols.contains('admin_device_id')) events.adminDeviceId,
      if (!eventCols.contains('escalate_to_dq_threshold')) events.escalateToDqThreshold,
    ];

    for (final column in missingEventColumns) {
      await m.addColumn(events, column);
    }

    await customStatement(
      'UPDATE "${events.actualTableName}" SET "is_hidden" = 0 WHERE "is_hidden" IS NULL',
    );
    await customStatement(
      'UPDATE "${events.actualTableName}" SET "is_shared" = 0 WHERE "is_shared" IS NULL',
    );

    final noteCols = await _getTableColumns(incidentNotes.actualTableName);
    if (noteCols.isEmpty) {
      await m.createTable(incidentNotes);
    } else {
      if (!noteCols.contains('edit_history_json')) {
        await m.addColumn(incidentNotes, incidentNotes.editHistoryJson);
      }
      await customStatement(
        'UPDATE "${incidentNotes.actualTableName}" SET "edit_history_json" = \'[]\' WHERE "edit_history_json" IS NULL',
      );
      if (!noteCols.contains('photo_ids_json')) {
        await m.addColumn(incidentNotes, incidentNotes.photoIdsJson);
      }
      await customStatement(
        'UPDATE "${incidentNotes.actualTableName}" SET "photo_ids_json" = \'[]\' WHERE "photo_ids_json" IS NULL',
      );
      if (!noteCols.contains('reports_json')) {
        await m.addColumn(incidentNotes, incidentNotes.reportsJson);
      }
      await customStatement(
        'UPDATE "${incidentNotes.actualTableName}" SET "reports_json" = \'[]\' WHERE "reports_json" IS NULL',
      );
      if (!noteCols.contains('for_judges')) {
        await m.addColumn(incidentNotes, incidentNotes.forJudges);
      }
      await customStatement(
        'UPDATE "${incidentNotes.actualTableName}" SET "for_judges" = 0 WHERE "for_judges" IS NULL',
      );
    }

    final photoCols = await _getTableColumns(notePhotos.actualTableName);
    if (photoCols.isEmpty) {
      await m.createTable(notePhotos);
    }

    final refereeNameCols = await _getTableColumns(refereeNames.actualTableName);
    if (refereeNameCols.isEmpty) {
      await m.createTable(refereeNames);
      await _backfillRefereeNamesFromExistingData();
    } else {
      if (!refereeNameCols.contains('is_authoritative')) {
        await m.addColumn(refereeNames, refereeNames.isAuthoritative);
        await customStatement(
          'UPDATE "${refereeNames.actualTableName}" SET "is_authoritative" = 0 WHERE "is_authoritative" IS NULL',
        );
      }
      if (!refereeNameCols.contains('joined_at')) {
        await m.addColumn(refereeNames, refereeNames.joinedAt);
      }
    }
  }

  Future<void> _backfillRefereeNamesFromExistingData() async {
    final observations = <RefereeNameObservation>[];

    final existingNotes = await customSelect(
      'SELECT device_id, referee_name, created_at, edit_history_json FROM "${incidentNotes.actualTableName}"',
    ).get();
    for (final row in existingNotes) {
      final deviceId = row.data['device_id']?.toString().trim() ?? '';
      final name = row.data['referee_name']?.toString().trim() ?? '';
      final createdAtRaw = row.data['created_at'];
      final createdAt = createdAtRaw is num
          ? createdAtRaw.toInt()
          : int.tryParse(createdAtRaw?.toString() ?? '') ?? 0;
      if (deviceId.isNotEmpty && name.isNotEmpty) {
        observations.add((
          deviceId: deviceId,
          refereeName: name,
          updatedAt: createdAt,
          isAuthoritative: false,
          joinedAt: null,
        ));
      }
      final historyRaw = row.data['edit_history_json']?.toString();
      for (final edit in parseNoteEditHistory(historyRaw)) {
        final editorId = edit.editedByDeviceId.trim();
        final editorName = edit.editedBy.trim();
        if (editorId.isNotEmpty && editorName.isNotEmpty) {
          observations.add((
            deviceId: editorId,
            refereeName: editorName,
            updatedAt: edit.editedAt,
            isAuthoritative: false,
            joinedAt: null,
          ));
        }
      }
    }

    final existingEvents = await customSelect(
      'SELECT admin_device_id, admin_referee_name, updated_at FROM "${events.actualTableName}" WHERE admin_device_id IS NOT NULL AND admin_referee_name IS NOT NULL',
    ).get();
    for (final row in existingEvents) {
      final deviceId = row.data['admin_device_id']?.toString().trim() ?? '';
      final name = row.data['admin_referee_name']?.toString().trim() ?? '';
      final updatedAtRaw = row.data['updated_at'];
      final updatedAt = updatedAtRaw is num
          ? updatedAtRaw.toInt()
          : int.tryParse(updatedAtRaw?.toString() ?? '') ?? 0;
      if (deviceId.isNotEmpty && name.isNotEmpty) {
        observations.add((
          deviceId: deviceId,
          refereeName: name,
          updatedAt: updatedAt,
          isAuthoritative: false,
          joinedAt: null,
        ));
      }
    }

    if (observations.isNotEmpty) {
      await _upsertRefereeNamesUnwrapped(observations);
    }
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < schemaVersion) {
            await _migrateAndRepairSchema(m);
            await customStatement(
              'UPDATE "${incidentNotes.actualTableName}" SET "version" = 0',
            );
          }
        },
      );

  // --- Referee Names DAO Methods ---

  Stream<List<RefereeName>> watchRefereeEntries() {
    return select(refereeNames).watch();
  }

  Stream<Map<String, String>> watchRefereeNameMap() {
    return select(refereeNames).watch().map((rows) {
      final map = <String, String>{};
      for (final row in rows) {
        final id = row.deviceId.trim();
        final name = row.refereeName.trim();
        if (id.isNotEmpty && name.isNotEmpty) {
          map[id] = name;
        }
      }
      return map;
    });
  }

  Future<Map<String, String>> getRefereeNameMap() async {
    final rows = await select(refereeNames).get();
    final map = <String, String>{};
    for (final row in rows) {
      final id = row.deviceId.trim();
      final name = row.refereeName.trim();
      if (id.isNotEmpty && name.isNotEmpty) {
        map[id] = name;
      }
    }
    return map;
  }

  Future<void> upsertRefereeName({
    required String deviceId,
    required String refereeName,
    int? updatedAt,
    bool isAuthoritative = false,
    int? joinedAt,
  }) async {
    final cleanId = deviceId.trim();
    final cleanName = refereeName.trim();
    if (cleanId.isEmpty || cleanName.isEmpty) return;

    await upsertRefereeNames([
      (
        deviceId: cleanId,
        refereeName: cleanName,
        updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
        isAuthoritative: isAuthoritative,
        joinedAt: joinedAt,
      ),
    ]);
  }

  Future<void> upsertRefereeNames(List<RefereeNameObservation> entries) async {
    if (entries.isEmpty) return;
    await transaction(() async {
      await _upsertRefereeNamesUnwrapped(entries);
    });
  }

  Future<void> _upsertRefereeNamesUnwrapped(List<RefereeNameObservation> entries) async {
    final bestByDeviceId = <String, RefereeNameObservation>{};
    for (final entry in entries) {
      final cleanId = entry.deviceId.trim();
      final cleanName = entry.refereeName.trim();
      if (cleanId.isEmpty || cleanName.isEmpty) continue;

      final normalized = (
        deviceId: cleanId,
        refereeName: cleanName,
        updatedAt: entry.updatedAt,
        isAuthoritative: entry.isAuthoritative,
        joinedAt: entry.joinedAt,
      );

      final prev = bestByDeviceId[cleanId];
      if (prev == null) {
        bestByDeviceId[cleanId] = normalized;
      } else {
        final mergedJoinedAt = normalized.joinedAt ?? prev.joinedAt;
        if (normalized.isAuthoritative && !prev.isAuthoritative) {
          bestByDeviceId[cleanId] = (
            deviceId: normalized.deviceId,
            refereeName: normalized.refereeName,
            updatedAt: normalized.updatedAt,
            isAuthoritative: normalized.isAuthoritative,
            joinedAt: mergedJoinedAt,
          );
        } else if (normalized.isAuthoritative == prev.isAuthoritative &&
            normalized.updatedAt >= prev.updatedAt) {
          bestByDeviceId[cleanId] = (
            deviceId: normalized.deviceId,
            refereeName: normalized.refereeName,
            updatedAt: normalized.updatedAt,
            isAuthoritative: normalized.isAuthoritative,
            joinedAt: mergedJoinedAt,
          );
        } else if (prev.joinedAt == null && normalized.joinedAt != null) {
          bestByDeviceId[cleanId] = (
            deviceId: prev.deviceId,
            refereeName: prev.refereeName,
            updatedAt: prev.updatedAt,
            isAuthoritative: prev.isAuthoritative,
            joinedAt: normalized.joinedAt,
          );
        }
      }
    }

    if (bestByDeviceId.isEmpty) return;

    final ids = bestByDeviceId.keys.toList();
    final existingRows = await (select(refereeNames)..where((t) => t.deviceId.isIn(ids))).get();
    final existingById = {for (final row in existingRows) row.deviceId: row};

    for (final entry in bestByDeviceId.values) {
      final existing = existingById[entry.deviceId];
      if (existing == null) {
        await into(refereeNames).insert(
          RefereeNamesCompanion.insert(
            deviceId: entry.deviceId,
            refereeName: entry.refereeName,
            updatedAt: entry.updatedAt,
            isAuthoritative: Value(entry.isAuthoritative),
            joinedAt: Value(entry.joinedAt),
          ),
        );
        continue;
      }

      final nextJoinedAt = entry.joinedAt ?? existing.joinedAt;

      if (entry.isAuthoritative) {
        // Authoritative updates (local settings or live share session) always win over
        // historical note snapshots; skip write if already identical.
        if (existing.isAuthoritative &&
            existing.refereeName == entry.refereeName &&
            existing.joinedAt == nextJoinedAt) {
          continue;
        }
        await (update(refereeNames)..where((t) => t.deviceId.equals(entry.deviceId))).write(
          RefereeNamesCompanion(
            refereeName: Value(entry.refereeName),
            updatedAt: Value(entry.updatedAt),
            isAuthoritative: const Value(true),
            joinedAt: Value(nextJoinedAt),
          ),
        );
      } else {
        // Non-authoritative (note/edit history) observations never overwrite authoritative names.
        if (existing.isAuthoritative) continue;
        if (entry.updatedAt < existing.updatedAt) continue;
        if (existing.refereeName == entry.refereeName &&
            existing.updatedAt == entry.updatedAt &&
            existing.joinedAt == nextJoinedAt) {
          continue;
        }
        await (update(refereeNames)..where((t) => t.deviceId.equals(entry.deviceId))).write(
          RefereeNamesCompanion(
            refereeName: Value(entry.refereeName),
            updatedAt: Value(entry.updatedAt),
            joinedAt: Value(nextJoinedAt),
          ),
        );
      }
    }
  }

  // Stream of all active (non-deleted) incident notes for a specific tournament SKU
  Stream<List<IncidentNote>> watchNotesForSku(String sku) {
    return (select(incidentNotes)
          ..where((tbl) => tbl.sku.equals(sku) & tbl.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  // Stream of notes for a specific team at a tournament SKU
  Stream<List<IncidentNote>> watchNotesForTeam(String sku, String teamNumber) {
    return (select(incidentNotes)
          ..where((tbl) =>
              tbl.sku.equals(sku) &
              tbl.teamNumber.equals(teamNumber) &
              tbl.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  // Get all local notes for a tournament SKU (including soft-deleted tombstones)
  Future<List<IncidentNote>> getAllNotesForSku(String sku) {
    return (select(incidentNotes)..where((tbl) => tbl.sku.equals(sku))).get();
  }

  // Get specific notes by ID (including soft-deleted tombstones)
  Future<List<IncidentNote>> getNotesByIds(List<String> ids) {
    if (ids.isEmpty) return Future.value(const <IncidentNote>[]);
    return (select(incidentNotes)..where((tbl) => tbl.id.isIn(ids))).get();
  }

  // Get unsynced local changes to push to sync server
  Future<List<IncidentNote>> getUnsyncedNotes() {
    return (select(incidentNotes)..where((tbl) => tbl.isSynced.equals(false)))
        .get();
  }

  // Mark a batch of notes as synced
  Future<void> markNotesAsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(incidentNotes)..where((tbl) => tbl.id.isIn(ids))).write(
      const IncidentNotesCompanion(isSynced: Value(true)),
    );
  }

  // Mark a batch of notes as unsynced so they are pushed on the next sync
  Future<void> markNotesAsUnsynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(incidentNotes)..where((tbl) => tbl.id.isIn(ids))).write(
      const IncidentNotesCompanion(isSynced: Value(false)),
    );
  }

  // Reset the pull version cursor for all notes of a tournament SKU
  Future<void> resetSyncCursorForSku(String sku) async {
    await (update(incidentNotes)..where((tbl) => tbl.sku.equals(sku))).write(
      const IncidentNotesCompanion(version: Value(0)),
    );
  }

  // Mark cached non-deleted photos as unsynced so they re-upload during reconciliation
  Future<void> markCachedPhotosUnsynced(List<String> photoIds) async {
    if (photoIds.isEmpty) return;
    await (update(notePhotos)
          ..where((tbl) =>
              tbl.id.isIn(photoIds) &
              tbl.isDeleted.equals(false) &
              tbl.bytes.isNotNull()))
        .write(
      const NotePhotosCompanion(isSynced: Value(false)),
    );
  }

  // Upsert incoming notes from remote sync server
  Future<void> upsertRemoteNotes(List<IncidentNotesCompanion> entries) async {
    if (entries.isEmpty) return;

    await transaction(() async {
      final ids = entries
          .where((e) => e.id.present)
          .map((e) => e.id.value)
          .toSet()
          .toList();
      final existingRows = ids.isEmpty
          ? const <IncidentNote>[]
          : await (select(incidentNotes)..where((t) => t.id.isIn(ids))).get();
      final existingById = {for (final row in existingRows) row.id: row};
      final nameObservations = <RefereeNameObservation>[];

      void collectObservations(
        String? deviceId,
        String? refereeName,
        int createdAt,
        List<NoteEditEntry> history,
        List<NoteReportEntry> reports,
      ) {
        final cleanId = deviceId?.trim() ?? '';
        final cleanName = refereeName?.trim() ?? '';
        if (cleanId.isNotEmpty && cleanName.isNotEmpty) {
          nameObservations.add((
            deviceId: cleanId,
            refereeName: cleanName,
            updatedAt: createdAt,
            isAuthoritative: false,
            joinedAt: null,
          ));
        }
        for (final edit in history) {
          final editorId = edit.editedByDeviceId.trim();
          final editorName = edit.editedBy.trim();
          if (editorId.isNotEmpty && editorName.isNotEmpty) {
            nameObservations.add((
              deviceId: editorId,
              refereeName: editorName,
              updatedAt: edit.editedAt,
              isAuthoritative: false,
              joinedAt: null,
            ));
          }
        }
        for (final report in reports) {
          final reporterId = report.reportedByDeviceId.trim();
          final reporterName = report.reportedBy.trim();
          if (reporterId.isNotEmpty && reporterName.isNotEmpty) {
            nameObservations.add((
              deviceId: reporterId,
              refereeName: reporterName,
              updatedAt: report.reportedAt,
              isAuthoritative: false,
              joinedAt: null,
            ));
          }
        }
      }

      for (final entry in entries) {
        final incomingHistory = entry.editHistoryJson.present
            ? parseNoteEditHistory(entry.editHistoryJson.value)
            : const <NoteEditEntry>[];
        final incomingReports = entry.reportsJson.present
            ? parseNoteReports(entry.reportsJson.value)
            : const <NoteReportEntry>[];
        collectObservations(
          entry.deviceId.present ? entry.deviceId.value : null,
          entry.refereeName.present ? entry.refereeName.value : null,
          entry.createdAt.present ? entry.createdAt.value : 0,
          incomingHistory,
          incomingReports,
        );

        final existing = entry.id.present ? existingById[entry.id.value] : null;
        if (existing == null) {
          await into(incidentNotes).insert(entry);
          continue;
        }

        final localHistory = parseNoteEditHistory(existing.editHistoryJson);
        final mergedHistory = mergeNoteEditHistories(localHistory, incomingHistory);
        final localReports = parseNoteReports(existing.reportsJson);
        final mergedReports = mergeNoteReports(localReports, incomingReports);
        final incomingUpdatedAt =
            entry.updatedAt.present ? entry.updatedAt.value : existing.updatedAt;
        final incomingVersion =
            entry.version.present ? entry.version.value : existing.version;

        if (incomingUpdatedAt < existing.updatedAt) {
          // Remote is strictly older than local: never overwrite newer local fields.
          // Preserve any additive edit history or reports and ensure local note re-pushes.
          final encodedMergedHistory = encodeNoteEditHistory(mergedHistory);
          final encodedMergedReports = encodeNoteReports(mergedReports);
          final historyChanged = mergedHistory.length != localHistory.length;
          final reportsChanged = mergedReports.length != localReports.length;
          if (historyChanged || reportsChanged || existing.isSynced) {
            await (update(incidentNotes)..where((t) => t.id.equals(existing.id))).write(
              IncidentNotesCompanion(
                editHistoryJson:
                    historyChanged ? Value(encodedMergedHistory) : const Value.absent(),
                reportsJson:
                    reportsChanged ? Value(encodedMergedReports) : const Value.absent(),
                isSynced: const Value(false),
              ),
            );
          }
          continue;
        }

        if (incomingUpdatedAt == existing.updatedAt) {
          // Equal timestamp: perform a non-destructive additive/backfill merge.
          Value<String> mergedPhotoIds = const Value.absent();
          if (entry.photoIdsJson.present) {
            final localIds = parsePhotoIdsList(existing.photoIdsJson);
            final incomingIds = parsePhotoIdsList(entry.photoIdsJson.value);
            final unionIds = <String>[
              ...localIds,
              ...incomingIds.where((id) => !localIds.contains(id)),
            ].take(kMaxPhotosPerNote).toList();
            mergedPhotoIds = Value(jsonEncode(unionIds));
          }
          final mergedIsDeleted =
              existing.isDeleted || (entry.isDeleted.present && entry.isDeleted.value);
          final nextVersion =
              incomingVersion > existing.version ? incomingVersion : existing.version;
          await (update(incidentNotes)..where((t) => t.id.equals(existing.id))).write(
            IncidentNotesCompanion(
              editHistoryJson: Value(encodeNoteEditHistory(mergedHistory)),
              reportsJson: Value(encodeNoteReports(mergedReports)),
              forJudges: entry.forJudges.present
                  ? Value(existing.forJudges || entry.forJudges.value)
                  : const Value.absent(),
              photoIdsJson: mergedPhotoIds,
              isDeleted: Value(mergedIsDeleted),
              version: Value(nextVersion),
              isSynced: Value(existing.isSynced),
            ),
          );
          continue;
        }

        final mergedEntry = entry.copyWith(
          editHistoryJson: Value(encodeNoteEditHistory(mergedHistory)),
          reportsJson: Value(encodeNoteReports(mergedReports)),
        );

        await (update(incidentNotes)..where((t) => t.id.equals(existing.id)))
            .write(mergedEntry);
      }

      if (nameObservations.isNotEmpty) {
        await _upsertRefereeNamesUnwrapped(nameObservations);
      }
    });
  }

  // Get latest version number for notes of a tournament SKU
  Future<int> getLatestNoteVersion(String sku) async {
    final maxVer = incidentNotes.version.max();
    final query = selectOnly(incidentNotes)
      ..addColumns([maxVer])
      ..where(incidentNotes.sku.equals(sku));
    final row = await query.getSingleOrNull();
    return row?.read(maxVer) ?? 0;
  }

  // --- Note Photos DAO Methods ---

  Stream<List<NotePhoto>> watchPhotosForNote(String noteId) {
    return (select(notePhotos)
          ..where((tbl) => tbl.noteId.equals(noteId) & tbl.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<List<NotePhoto>> getPhotosForNote(String noteId) {
    return (select(notePhotos)
          ..where((tbl) => tbl.noteId.equals(noteId) & tbl.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<List<NotePhoto>> getUnsyncedPhotosForSku(String sku) {
    return (select(notePhotos)
          ..where((tbl) => tbl.sku.equals(sku) & tbl.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<List<NotePhoto>> getPendingDownloadPhotosForSku(String sku) {
    return (select(notePhotos)
          ..where((tbl) =>
              tbl.sku.equals(sku) &
              tbl.isDeleted.equals(false) &
              tbl.serverExpired.equals(false) &
              tbl.bytes.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<void> insertLocalPhotos(List<NotePhotosCompanion> entries) async {
    if (entries.isEmpty) return;
    await batch((b) {
      b.insertAllOnConflictUpdate(notePhotos, entries);
    });
  }

  Future<void> markPhotoSynced(String id) async {
    await (update(notePhotos)..where((tbl) => tbl.id.equals(id))).write(
      const NotePhotosCompanion(isSynced: Value(true)),
    );
  }

  Future<void> markPhotosDeletedLocally(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(notePhotos)..where((tbl) => tbl.id.isIn(ids))).write(
      const NotePhotosCompanion(
        isDeleted: Value(true),
        isSynced: Value(false),
        bytes: Value(null),
      ),
    );
  }

  Future<void> markPhotosDeletedForNote(String noteId) async {
    await (update(notePhotos)..where((tbl) => tbl.noteId.equals(noteId))).write(
      const NotePhotosCompanion(
        isDeleted: Value(true),
        isSynced: Value(false),
        bytes: Value(null),
      ),
    );
  }

  Future<void> saveDownloadedPhotoBytes({
    required String id,
    required Uint8List bytes,
    String mimeType = 'image/jpeg',
  }) async {
    await (update(notePhotos)..where((tbl) => tbl.id.equals(id))).write(
      NotePhotosCompanion(
        bytes: Value(bytes),
        sizeBytes: Value(bytes.lengthInBytes),
        mimeType: Value(mimeType),
        isSynced: const Value(true),
        serverExpired: const Value(false),
      ),
    );
  }

  Future<void> markPhotoServerExpired(String id) async {
    await (update(notePhotos)..where((tbl) => tbl.id.equals(id))).write(
      const NotePhotosCompanion(
        serverExpired: Value(true),
        isSynced: Value(true),
      ),
    );
  }

  Future<void> reconcileRemoteNotePhotos({
    required String noteId,
    required String sku,
    required List<String> photoIds,
    required int createdAt,
    required bool noteIsDeleted,
  }) async {
    final existing = await (select(notePhotos)..where((t) => t.noteId.equals(noteId))).get();
    final existingById = {for (final p in existing) p.id: p};

    if (noteIsDeleted) {
      await (update(notePhotos)..where((t) => t.noteId.equals(noteId))).write(
        const NotePhotosCompanion(isDeleted: Value(true), isSynced: Value(true), bytes: Value(null)),
      );
      return;
    }

    final activeSet = photoIds.take(kMaxPhotosPerNote).toSet();
    final toInsert = <NotePhotosCompanion>[];
    for (final pid in activeSet) {
      final row = existingById[pid];
      if (row == null) {
        toInsert.add(
          NotePhotosCompanion.insert(
            id: pid,
            noteId: noteId,
            sku: sku,
            createdAt: createdAt,
            isSynced: const Value(true),
            isDeleted: const Value(false),
            serverExpired: const Value(false),
          ),
        );
      } else if (row.isDeleted && row.isSynced) {
        await (update(notePhotos)..where((t) => t.id.equals(pid))).write(
          const NotePhotosCompanion(isDeleted: Value(false)),
        );
      }
    }

    if (toInsert.isNotEmpty) {
      await batch((b) {
        b.insertAll(notePhotos, toInsert, mode: InsertMode.insertOrIgnore);
      });
    }

    // Mark synced local photos that are no longer in the note's photoIds as deleted
    final removedIds = existing
        .where((p) => !activeSet.contains(p.id) && p.isSynced && !p.isDeleted)
        .map((p) => p.id)
        .toList();
    if (removedIds.isNotEmpty) {
      await (update(notePhotos)..where((t) => t.id.isIn(removedIds))).write(
        const NotePhotosCompanion(isDeleted: Value(true), bytes: Value(null)),
      );
    }
  }

  // --- Events DAO Methods ---

  // Stream of recent visible events
  Stream<List<Event>> watchRecentEvents({int limit = 10}) {
    return (select(events)
          ..where((tbl) => tbl.isHidden.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
          ..limit(limit))
        .watch();
  }

  // Get a single event by SKU
  Future<Event?> getEventBySku(String sku) {
    return (select(events)..where((tbl) => tbl.sku.equals(sku))).getSingleOrNull();
  }

  // Stream a single event by SKU for reactive UI updates
  Stream<Event?> watchEventBySku(String sku) {
    return (select(events)..where((tbl) => tbl.sku.equals(sku))).watchSingleOrNull();
  }

  // Upsert an event record
  Future<void> upsertEvent(EventsCompanion entry) {
    return into(events).insertOnConflictUpdate(entry);
  }

  // Hide an event from recent history
  Future<void> hideEvent(String sku) {
    return (update(events)..where((tbl) => tbl.sku.equals(sku))).write(
      const EventsCompanion(isHidden: Value(true)),
    );
  }

  // Update event share state (isShared, shareId, role, etc.)
  Future<void> updateEventShareState(
    String sku, {
    required bool isShared,
    String? shareId,
    String? shareRole,
    String? adminRefereeName,
    String? adminDeviceId,
    Value<String?> shareSessionToken = const Value.absent(),
    Value<String?> shareAdminToken = const Value.absent(),
    Value<int?> escalateToDqThreshold = const Value.absent(),
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final effectiveSessionToken = !isShared && !shareSessionToken.present
        ? const Value<String?>(null)
        : shareSessionToken;
    final effectiveAdminToken = !isShared && !shareAdminToken.present
        ? const Value<String?>(null)
        : shareAdminToken;
    final updatedRows = await (update(events)..where((tbl) => tbl.sku.equals(sku))).write(
      EventsCompanion(
        isShared: Value(isShared),
        shareId: Value(shareId),
        shareRole: Value(shareRole),
        shareSessionToken: effectiveSessionToken,
        shareAdminToken: effectiveAdminToken,
        adminRefereeName: Value(adminRefereeName),
        adminDeviceId: Value(adminDeviceId),
        escalateToDqThreshold: escalateToDqThreshold,
        updatedAt: Value(now),
      ),
    );
    if (updatedRows == 0 && isShared) {
      await into(events).insertOnConflictUpdate(
        EventsCompanion.insert(
          sku: sku,
          name: sku,
          program: getSkuProgram(sku),
          season: '',
          startDate: '',
          endDate: '',
          isShared: Value(isShared),
          shareId: Value(shareId),
          shareRole: Value(shareRole),
          shareSessionToken: effectiveSessionToken,
          shareAdminToken: effectiveAdminToken,
          adminRefereeName: Value(adminRefereeName),
          adminDeviceId: Value(adminDeviceId),
          escalateToDqThreshold: escalateToDqThreshold,
          updatedAt: now,
        ),
      );
    }
  }

  // Update the per-event Escalate to DQ threshold (null = inherit global default, 0 = Off)
  Future<void> updateEventEscalateToDqThreshold(String sku, int? threshold) async {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedRows = await (update(events)..where((tbl) => tbl.sku.equals(cleanSku))).write(
      EventsCompanion(
        escalateToDqThreshold: Value(threshold),
        updatedAt: Value(now),
      ),
    );
    if (updatedRows == 0) {
      await into(events).insertOnConflictUpdate(
        EventsCompanion.insert(
          sku: cleanSku,
          name: cleanSku,
          program: getSkuProgram(cleanSku),
          season: '',
          startDate: '',
          endDate: '',
          escalateToDqThreshold: Value(threshold),
          updatedAt: now,
        ),
      );
    }
  }

  // Check if an event is currently marked as shared
  Future<bool> isEventShared(String sku) async {
    final event = await getEventBySku(sku);
    return event?.isShared ?? false;
  }

  // Get all events currently marked as shared
  Future<List<Event>> getSharedEvents() {
    return (select(events)..where((tbl) => tbl.isShared.equals(true))).get();
  }

  // Update admin referee name for an event
  Future<void> updateAdminRefereeName(String sku, String adminRefereeName) async {
    await (update(events)..where((tbl) => tbl.sku.equals(sku))).write(
      EventsCompanion(
        adminRefereeName: Value(adminRefereeName),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  // Unhide an event in history
  Future<void> unhideEvent(String sku) {
    return (update(events)..where((tbl) => tbl.sku.equals(sku))).write(
      const EventsCompanion(isHidden: Value(false)),
    );
  }

  // Delete an event record and associated cached photos
  Future<void> deleteEvent(String sku) async {
    await transaction(() async {
      await (delete(notePhotos)..where((tbl) => tbl.sku.equals(sku))).go();
      await (delete(events)..where((tbl) => tbl.sku.equals(sku))).go();
    });
  }

  // --- Teams DAO Methods ---
  Stream<List<Team>> watchTeamsForSku(String sku) {
    return (select(teams)
          ..where((tbl) => tbl.sku.equals(sku)))
        .watch()
        .map((list) => List<Team>.from(list)..sort(compareTeams));
  }

  Future<List<Team>> getTeamsForSku(String sku) async {
    final list = await (select(teams)
          ..where((tbl) => tbl.sku.equals(sku)))
        .get();
    return List<Team>.from(list)..sort(compareTeams);
  }

  Future<void> upsertTeams(List<TeamsCompanion> entries) async {
    await batch((batch) {
      for (final entry in entries) {
        batch.insert(
          teams,
          entry,
          onConflict: DoUpdate(
            (old) => entry,
            target: [teams.teamNumber, teams.sku],
          ),
        );
      }
    });
  }

  // --- Matches DAO Methods ---
  Stream<List<Matche>> watchMatchesForSku(String sku) {
    return (select(matches)
          ..where((tbl) => tbl.sku.equals(sku)))
        .watch()
        .map((list) => List<Matche>.from(list)..sort(compareMatches));
  }

  Future<List<Matche>> getMatchesForSku(String sku) async {
    final list = await (select(matches)
          ..where((tbl) => tbl.sku.equals(sku)))
        .get();
    return List<Matche>.from(list)..sort(compareMatches);
  }

  static int _lastArchiveTimestamp = 0;
  static final RegExp _archiveMetaRegex = RegExp(r'_old_(\d+)(?:_n(\d+))?$');

  int _nextArchiveTimestamp([int minTimestamp = 0]) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var candidate = now > minTimestamp ? now : minTimestamp;
    if (candidate <= _lastArchiveTimestamp) {
      candidate = _lastArchiveTimestamp + 1;
    }
    _lastArchiveTimestamp = candidate;
    return candidate;
  }

  ({int? timestamp, int? notesCount}) _parseArchiveMeta(String matchId) {
    final m = _archiveMetaRegex.firstMatch(matchId);
    if (m == null) return (timestamp: null, notesCount: null);
    return (
      timestamp: int.tryParse(m.group(1) ?? ''),
      notesCount: m.group(2) != null ? int.tryParse(m.group(2)!) : null,
    );
  }

  List<String> _normalizeTeamsList(String teamsJson) {
    try {
      final decoded = jsonDecode(teamsJson);
      if (decoded is List) {
        final list = decoded
            .map((e) => e.toString().trim().toUpperCase())
            .where((s) => s.isNotEmpty)
            .toList()
          ..sort(compareTeamNumbers);
        return list;
      }
    } catch (_) {}
    return const [];
  }

  bool _stringListEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _isSameScheduleData({
    required String redJsonA,
    required String blueJsonA,
    required String? fieldA,
    required String? timeA,
    required String redJsonB,
    required String blueJsonB,
    required String? fieldB,
    required String? timeB,
  }) {
    final redA = _normalizeTeamsList(redJsonA);
    final redB = _normalizeTeamsList(redJsonB);
    if (!_stringListEquals(redA, redB)) return false;

    final blueA = _normalizeTeamsList(blueJsonA);
    final blueB = _normalizeTeamsList(blueJsonB);
    if (!_stringListEquals(blueA, blueB)) return false;

    final normFieldA = (fieldA ?? '').trim();
    final normFieldB = (fieldB ?? '').trim();
    if (normFieldA != normFieldB) return false;

    final normTimeA = (timeA ?? '').trim();
    final normTimeB = (timeB ?? '').trim();
    if (normTimeA != normTimeB) return false;

    return true;
  }

  bool _isIncomingMoreRecent(MatchesCompanion previous, MatchesCompanion candidate) {
    final prevId = int.tryParse(previous.matchId.value.trim());
    final candId = int.tryParse(candidate.matchId.value.trim());
    if (prevId != null && candId != null && prevId != candId) {
      return candId > prevId;
    }
    return true;
  }

  ({bool hasNotes, int totalMatchingNotes, int maxNoteCreatedAt}) _checkNotesForActiveMatch(
    Matche activeMatch,
    List<Matche> existingOldMatches,
    List<IncidentNote> notesForSku,
  ) {
    final baseName = stripOldScheduleSuffix(activeMatch.name);
    final matchCanonical = normalizeMatchName(baseName).trim().toUpperCase();
    final matchShortName = formatMatchShortName(baseName).trim().toUpperCase();
    final matchShortCode = getMatchShortCode(baseName).trim().toUpperCase();
    final matchIdUpper = activeMatch.matchId.trim().toUpperCase();

    final matchingNotes = notesForSku.where((note) {
      final raw = note.matchId?.trim();
      if (raw == null || raw.isEmpty) return false;
      if (isOldScheduleMatch(raw)) return false;
      final rawUpper = raw.toUpperCase();
      if (rawUpper == matchIdUpper) return true;
      final noteCanonical = normalizeMatchName(raw).trim().toUpperCase();
      if (noteCanonical.isNotEmpty && noteCanonical == matchCanonical) return true;
      if (formatMatchShortName(raw).trim().toUpperCase() == matchShortName) return true;
      if (getMatchShortCode(raw).trim().toUpperCase() == matchShortCode) return true;
      return false;
    }).toList();

    if (matchingNotes.isEmpty) {
      return (hasNotes: false, totalMatchingNotes: 0, maxNoteCreatedAt: 0);
    }

    int maxNoteCreatedAt = 0;
    for (final n in matchingNotes) {
      if (n.createdAt > maxNoteCreatedAt) {
        maxNoteCreatedAt = n.createdAt;
      }
    }

    if (existingOldMatches.isEmpty) {
      return (
        hasNotes: true,
        totalMatchingNotes: matchingNotes.length,
        maxNoteCreatedAt: maxNoteCreatedAt,
      );
    }

    int maxArchivedAt = 0;
    int maxArchivedNotesCount = 0;
    bool hasArchiveNotesCountMeta = false;
    final Set<String> oldTeams = {};
    for (final oldM in existingOldMatches) {
      final meta = _parseArchiveMeta(oldM.matchId);
      if (meta.timestamp != null && meta.timestamp! > maxArchivedAt) {
        maxArchivedAt = meta.timestamp!;
      }
      if (meta.notesCount != null) {
        hasArchiveNotesCountMeta = true;
        if (meta.notesCount! > maxArchivedNotesCount) {
          maxArchivedNotesCount = meta.notesCount!;
        }
      }
      oldTeams.addAll(_normalizeTeamsList(oldM.redTeamsJson));
      oldTeams.addAll(_normalizeTeamsList(oldM.blueTeamsJson));
    }

    if (hasArchiveNotesCountMeta && matchingNotes.length > maxArchivedNotesCount) {
      return (
        hasNotes: true,
        totalMatchingNotes: matchingNotes.length,
        maxNoteCreatedAt: maxNoteCreatedAt,
      );
    }

    final Set<String> activeTeams = {
      ..._normalizeTeamsList(activeMatch.redTeamsJson),
      ..._normalizeTeamsList(activeMatch.blueTeamsJson),
    };

    for (final note in matchingNotes) {
      if (maxArchivedAt > 0 && note.createdAt > maxArchivedAt) {
        return (
          hasNotes: true,
          totalMatchingNotes: matchingNotes.length,
          maxNoteCreatedAt: maxNoteCreatedAt,
        );
      }
      final noteTeam = note.teamNumber.trim().toUpperCase();
      if (noteTeam.isNotEmpty && activeTeams.contains(noteTeam) && !oldTeams.contains(noteTeam)) {
        return (
          hasNotes: true,
          totalMatchingNotes: matchingNotes.length,
          maxNoteCreatedAt: maxNoteCreatedAt,
        );
      }
    }

    return (
      hasNotes: false,
      totalMatchingNotes: matchingNotes.length,
      maxNoteCreatedAt: maxNoteCreatedAt,
    );
  }

  Future<int> upsertMatches(List<MatchesCompanion> entries) async {
    if (entries.isEmpty) return 0;

    return transaction(() async {
      int changedCount = 0;

      // Group incoming entries by SKU
      final Map<String, List<MatchesCompanion>> entriesBySku = {};
      for (final entry in entries) {
        if (!entry.sku.present || !entry.matchId.present || !entry.name.present) {
          continue;
        }
        final sku = entry.sku.value;
        if (sku.trim().isEmpty) continue;
        entriesBySku.putIfAbsent(sku, () => []).add(entry);
      }

      for (final skuEntry in entriesBySku.entries) {
        final sku = skuEntry.key;
        final skuEntries = skuEntry.value;

        final List<MatchesCompanion> explicitOldEntries = [];
        final Map<({int divisionId, String canonicalName}), MatchesCompanion> deduplicatedActive = {};

        for (final entry in skuEntries) {
          final rawName = entry.name.value;
          if (isOldScheduleMatch(rawName)) {
            explicitOldEntries.add(entry);
            continue;
          }
          final divId = entry.divisionId.present ? entry.divisionId.value : 1;
          final baseName = stripOldScheduleSuffix(rawName);
          final canonical = normalizeMatchName(baseName).trim().toUpperCase();
          final key = (divisionId: divId, canonicalName: canonical);

          final prev = deduplicatedActive[key];
          if (prev == null || _isIncomingMoreRecent(prev, entry)) {
            deduplicatedActive[key] = entry;
          }
        }

        for (final oldEntry in explicitOldEntries) {
          await into(matches).insertOnConflictUpdate(oldEntry);
        }

        if (deduplicatedActive.isEmpty) continue;

        final existingMatches = await (select(matches)
              ..where((tbl) => tbl.sku.equals(sku)))
            .get();
        final activeNotes = await (select(incidentNotes)
              ..where((tbl) => tbl.sku.equals(sku) & tbl.isDeleted.equals(false)))
            .get();

        // Index existing matches by (divisionId, canonicalBaseName)
        final Map<({int divisionId, String canonicalName}), List<Matche>> existingByKey = {};
        for (final m in existingMatches) {
          final baseName = stripOldScheduleSuffix(m.name);
          final canonical = normalizeMatchName(baseName).trim().toUpperCase();
          final key = (divisionId: m.divisionId, canonicalName: canonical);
          existingByKey.putIfAbsent(key, () => []).add(m);
        }

        for (final activeEntry in deduplicatedActive.entries) {
          final key = activeEntry.key;
          final incoming = activeEntry.value;
          final incomingRed = incoming.redTeamsJson.present ? incoming.redTeamsJson.value : '[]';
          final incomingBlue = incoming.blueTeamsJson.present ? incoming.blueTeamsJson.value : '[]';
          final incomingField = incoming.field.present ? incoming.field.value : null;
          final incomingTime = incoming.scheduledTime.present ? incoming.scheduledTime.value : null;

          final slotExisting = existingByKey[key] ?? const <Matche>[];
          final List<Matche> existingOldMatches = [];
          final List<Matche> existingActiveMatches = [];

          for (final m in slotExisting) {
            if (isOldScheduleMatch(m.name)) {
              existingOldMatches.add(m);
            } else {
              existingActiveMatches.add(m);
            }
          }

          if (existingActiveMatches.isEmpty) {
            await into(matches).insertOnConflictUpdate(incoming);
            changedCount++;
            continue;
          }

          // If there were already duplicate active rows in DB for this slot, clean them up first
          if (existingActiveMatches.length > 1) {
            for (final candidate in existingActiveMatches) {
              final sameAsIncoming = _isSameScheduleData(
                redJsonA: candidate.redTeamsJson,
                blueJsonA: candidate.blueTeamsJson,
                fieldA: candidate.field,
                timeA: candidate.scheduledTime,
                redJsonB: incomingRed,
                blueJsonB: incomingBlue,
                fieldB: incomingField,
                timeB: incomingTime,
              );
              if (!sameAsIncoming) {
                final notesCheck = _checkNotesForActiveMatch(
                  candidate,
                  existingOldMatches,
                  activeNotes,
                );
                final alreadyInOld = existingOldMatches.any(
                  (oldM) => _isSameScheduleData(
                    redJsonA: oldM.redTeamsJson,
                    blueJsonA: oldM.blueTeamsJson,
                    fieldA: oldM.field,
                    timeA: oldM.scheduledTime,
                    redJsonB: candidate.redTeamsJson,
                    blueJsonB: candidate.blueTeamsJson,
                    fieldB: candidate.field,
                    timeB: candidate.scheduledTime,
                  ),
                );
                if (notesCheck.hasNotes && !alreadyInOld) {
                  final archiveTs = _nextArchiveTimestamp(notesCheck.maxNoteCreatedAt);
                  final archivedId = '${candidate.matchId}_old_${archiveTs}_n${notesCheck.totalMatchingNotes}';
                  final archivedName = markMatchAsOldSchedule(candidate.name);
                  final archivedRow = candidate.copyWith(
                    matchId: archivedId,
                    name: archivedName,
                  );
                  await into(matches).insertOnConflictUpdate(archivedRow.toCompanion(false));
                  existingOldMatches.add(archivedRow);
                }
              }
            }

            // Pick a single primary active row (preferring one matching incoming, else the last one)
            Matche primary = existingActiveMatches.last;
            for (final candidate in existingActiveMatches.reversed) {
              if (_isSameScheduleData(
                redJsonA: candidate.redTeamsJson,
                blueJsonA: candidate.blueTeamsJson,
                fieldA: candidate.field,
                timeA: candidate.scheduledTime,
                redJsonB: incomingRed,
                blueJsonB: incomingBlue,
                fieldB: incomingField,
                timeB: incomingTime,
              )) {
                primary = candidate;
                break;
              }
            }

            for (final candidate in existingActiveMatches) {
              if (candidate.matchId != primary.matchId) {
                await (delete(matches)
                      ..where((t) =>
                          t.sku.equals(sku) & t.matchId.equals(candidate.matchId)))
                    .go();
              }
            }
            existingActiveMatches
              ..clear()
              ..add(primary);
          }

          final existingActive = existingActiveMatches.single;
          final isSameSchedule = _isSameScheduleData(
            redJsonA: existingActive.redTeamsJson,
            blueJsonA: existingActive.blueTeamsJson,
            fieldA: existingActive.field,
            timeA: existingActive.scheduledTime,
            redJsonB: incomingRed,
            blueJsonB: incomingBlue,
            fieldB: incomingField,
            timeB: incomingTime,
          );

          if (isSameSchedule) {
            // Data is all the same -> no schedule change.
            // If scores were updated in incoming, update scores silently on the existing record.
            final newRedScore = incoming.redScore.present ? incoming.redScore.value : existingActive.redScore;
            final newBlueScore = incoming.blueScore.present ? incoming.blueScore.value : existingActive.blueScore;
            if (newRedScore != existingActive.redScore || newBlueScore != existingActive.blueScore) {
              await (update(matches)
                    ..where((t) =>
                        t.sku.equals(sku) & t.matchId.equals(existingActive.matchId)))
                  .write(
                MatchesCompanion(
                  redScore: Value(newRedScore),
                  blueScore: Value(newBlueScore),
                ),
              );
            }
            continue;
          }

          // Schedule data has changed (e.g. teams have changed)
          final notesCheck = _checkNotesForActiveMatch(
            existingActive,
            existingOldMatches,
            activeNotes,
          );

          if (notesCheck.hasNotes) {
            // Match already has notes attached: keep old match as "(Old schedule)" and load new one
            await (delete(matches)
                  ..where((t) =>
                      t.sku.equals(sku) & t.matchId.equals(existingActive.matchId)))
                .go();

            final alreadyInOld = existingOldMatches.any(
              (oldM) => _isSameScheduleData(
                redJsonA: oldM.redTeamsJson,
                blueJsonA: oldM.blueTeamsJson,
                fieldA: oldM.field,
                timeA: oldM.scheduledTime,
                redJsonB: existingActive.redTeamsJson,
                blueJsonB: existingActive.blueTeamsJson,
                fieldB: existingActive.field,
                timeB: existingActive.scheduledTime,
              ),
            );

            if (!alreadyInOld) {
              final archiveTs = _nextArchiveTimestamp(notesCheck.maxNoteCreatedAt);
              final archivedId = '${existingActive.matchId}_old_${archiveTs}_n${notesCheck.totalMatchingNotes}';
              final archivedName = markMatchAsOldSchedule(existingActive.name);
              await into(matches).insertOnConflictUpdate(
                MatchesCompanion(
                  matchId: Value(archivedId),
                  sku: Value(existingActive.sku),
                  divisionId: Value(existingActive.divisionId),
                  name: Value(archivedName),
                  field: Value(existingActive.field),
                  scheduledTime: Value(existingActive.scheduledTime),
                  redTeamsJson: Value(existingActive.redTeamsJson),
                  blueTeamsJson: Value(existingActive.blueTeamsJson),
                  redScore: Value(existingActive.redScore),
                  blueScore: Value(existingActive.blueScore),
                ),
              );
            }

            await into(matches).insertOnConflictUpdate(incoming);
            changedCount++;
          } else {
            // No notes attached: replace with the most recent version
            if (existingActive.matchId != incoming.matchId.value) {
              await (delete(matches)
                    ..where((t) =>
                        t.sku.equals(sku) & t.matchId.equals(existingActive.matchId)))
                  .go();
            }
            await into(matches).insertOnConflictUpdate(incoming);
            changedCount++;
          }
        }
      }

      return changedCount;
    });
  }

  // Clear all tournament data for a SKU
  Future<void> clearTournamentData(String sku) async {
    await (delete(matches)..where((tbl) => tbl.sku.equals(sku))).go();
    await (delete(teams)..where((tbl) => tbl.sku.equals(sku))).go();
  }
}
