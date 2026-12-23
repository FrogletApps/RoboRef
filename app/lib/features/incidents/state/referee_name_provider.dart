import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../event_selection/state/event_controller.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../sharing/state/share_controller.dart';
import '../models/note_edit_entry.dart';
import '../models/note_report_entry.dart';
import 'incident_controller.dart';

/// Streams the persisted `RefereeNames` rows (display name + share join order) from Drift.
final persistedRefereeEntriesProvider = StreamProvider.autoDispose<List<RefereeName>>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      return db.watchRefereeEntries();
    } catch (_) {
      return Stream.value(const <RefereeName>[]);
    }
  },
  retry: (_, __) => null,
);

/// Streams the persisted `deviceId -> refereeName` mapping from Drift.
final persistedRefereeNamesProvider = StreamProvider.autoDispose<Map<String, String>>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      return db.watchRefereeNameMap();
    } catch (_) {
      return Stream.value(const <String, String>{});
    }
  },
  retry: (_, __) => null,
);

/// Deterministically disambiguates duplicate referee names across distinct device UUIDs.
///
/// When two or more distinct `deviceId`s share the same base name (case-insensitive,
/// trimmed), appends ` - 1`, ` - 2`, ... in deterministic order:
/// 1. Share admin (`adminDeviceId`) first
/// 2. Known order hint ascending (e.g. share session `joinedAt` or earliest activity)
/// 3. Lexicographical `deviceId` tie-breaker
///
/// Unique names are returned unchanged with no number suffix.
Map<String, String> disambiguateRefereeNames({
  required Map<String, String> baseNamesByDeviceId,
  Map<String, int> orderHintByDeviceId = const {},
  String? adminDeviceId,
}) {
  final cleanAdminId = adminDeviceId?.trim() ?? '';
  final normalizedEntries = <String, String>{};
  final groupsByLowerName = <String, List<String>>{};

  for (final entry in baseNamesByDeviceId.entries) {
    final id = entry.key.trim();
    final name = entry.value.trim();
    if (id.isEmpty || name.isEmpty) continue;
    normalizedEntries[id] = name;
    groupsByLowerName.putIfAbsent(name.toLowerCase(), () => <String>[]).add(id);
  }

  final result = <String, String>{};
  final reservedLowerNames = <String>{};

  // First pass: assign unique names unchanged and reserve them against generated suffixes.
  for (final group in groupsByLowerName.values) {
    if (group.length == 1) {
      final id = group.single;
      final name = normalizedEntries[id]!;
      result[id] = name;
      reservedLowerNames.add(name.toLowerCase());
    }
  }

  int compareDevices(String a, String b) {
    final aIsAdmin = cleanAdminId.isNotEmpty && a == cleanAdminId;
    final bIsAdmin = cleanAdminId.isNotEmpty && b == cleanAdminId;
    if (aIsAdmin != bIsAdmin) return aIsAdmin ? -1 : 1;

    final aOrder = orderHintByDeviceId[a];
    final bOrder = orderHintByDeviceId[b];
    if (aOrder != null && bOrder != null && aOrder != bOrder) {
      return aOrder.compareTo(bOrder);
    }
    if (aOrder != null && bOrder == null) return -1;
    if (aOrder == null && bOrder != null) return 1;

    return a.compareTo(b);
  }

  // Second pass: deterministically number each duplicate-name group.
  final duplicateGroups = groupsByLowerName.entries
      .where((e) => e.value.length > 1)
      .toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  for (final groupEntry in duplicateGroups) {
    final sortedIds = List<String>.from(groupEntry.value)..sort(compareDevices);
    var nextNumber = 1;
    for (final id in sortedIds) {
      final baseName = normalizedEntries[id]!;
      while (reservedLowerNames.contains('${baseName.toLowerCase()} - $nextNumber')) {
        nextNumber++;
      }
      final disambiguated = '$baseName - $nextNumber';
      result[id] = disambiguated;
      reservedLowerNames.add(disambiguated.toLowerCase());
      nextNumber++;
    }
  }

  return result;
}

class RefereeNameResolutionState {
  /// Base (user-editable, unsuffixed) names for all known device UUIDs.
  final Map<String, String> baseNamesByDeviceId;

  /// Disambiguated display names for devices participating in the active event,
  /// plus base names for any other known devices.
  final Map<String, String> displayNamesByDeviceId;

  /// Ordering hints (share `joinedAt` or earliest note/edit timestamp) per device UUID.
  final Map<String, int> orderHintByDeviceId;

  /// Active event's share admin device UUID, if any.
  final String? adminDeviceId;

  /// Device UUIDs currently participating in the active event's disambiguation scope.
  final Set<String> activeEventDeviceIds;

  const RefereeNameResolutionState({
    this.baseNamesByDeviceId = const {},
    this.displayNamesByDeviceId = const {},
    this.orderHintByDeviceId = const {},
    this.adminDeviceId,
    this.activeEventDeviceIds = const {},
  });

  /// Returns the non-editable disambiguation suffix (e.g. ` - 1`) for [deviceId],
  /// or `null` if the referee's name is currently unique.
  String? disambiguationSuffixFor(String? deviceId) {
    final cleanId = deviceId?.trim() ?? '';
    if (cleanId.isEmpty) return null;
    final base = baseNamesByDeviceId[cleanId]?.trim();
    final display = displayNamesByDeviceId[cleanId]?.trim();
    if (base == null || base.isEmpty || display == null || display.isEmpty) {
      return null;
    }
    if (display.length > base.length && display.startsWith(base)) {
      return display.substring(base.length);
    }
    return null;
  }

  /// Resolves display names ensuring that all device UUIDs referenced by [note],
  /// [editHistory], and [reports] are included in disambiguation (even when rendered
  /// standalone outside an active event note stream).
  Map<String, String> displayNamesForNote({
    required IncidentNote note,
    required List<NoteEditEntry> editHistory,
    List<NoteReportEntry> reports = const [],
  }) {
    final missingIds = <String, String>{};
    final extraOrderHints = <String, int>{};

    void checkActor(String rawId, String rawName, int timestamp) {
      final id = rawId.trim();
      if (id.isEmpty || activeEventDeviceIds.contains(id)) return;
      final knownBase = baseNamesByDeviceId[id]?.trim();
      final name = (knownBase != null && knownBase.isNotEmpty)
          ? knownBase
          : rawName.trim();
      if (name.isEmpty) return;
      missingIds.putIfAbsent(id, () => name);
      if (timestamp > 0) {
        final prev = extraOrderHints[id];
        if (prev == null || timestamp < prev) {
          extraOrderHints[id] = timestamp;
        }
      }
    }

    checkActor(note.deviceId, note.refereeName, note.createdAt);
    for (final edit in editHistory) {
      checkActor(edit.editedByDeviceId, edit.editedBy, edit.editedAt);
    }
    for (final report in reports) {
      checkActor(report.reportedByDeviceId, report.reportedBy, report.reportedAt);
    }

    if (missingIds.isEmpty) {
      return displayNamesByDeviceId;
    }

    final combinedEventBaseNames = <String, String>{};
    for (final id in activeEventDeviceIds) {
      final base = baseNamesByDeviceId[id];
      if (base != null && base.isNotEmpty) {
        combinedEventBaseNames[id] = base;
      }
    }
    combinedEventBaseNames.addAll(missingIds);

    final combinedOrderHints = <String, int>{
      ...orderHintByDeviceId,
      for (final e in extraOrderHints.entries)
        if (!orderHintByDeviceId.containsKey(e.key)) e.key: e.value,
    };

    final recomputed = disambiguateRefereeNames(
      baseNamesByDeviceId: combinedEventBaseNames,
      orderHintByDeviceId: combinedOrderHints,
      adminDeviceId: adminDeviceId,
    );

    return {
      ...displayNamesByDeviceId,
      ...recomputed,
    };
  }
}

/// Full resolution state (base names, event-scoped disambiguated names, and suffixes).
final refereeNameResolutionProvider =
    Provider.autoDispose<RefereeNameResolutionState>((ref) {
  final baseNames = <String, String>{};
  final orderHints = <String, int>{};
  final activeEventDeviceIds = <String>{};
  String? adminDeviceId;

  // 1. Persisted Drift RefereeNames table
  final persistedEntries = ref.watch(persistedRefereeEntriesProvider).value;
  if (persistedEntries != null) {
    for (final row in persistedEntries) {
      final id = row.deviceId.trim();
      final name = row.refereeName.trim();
      if (id.isNotEmpty && name.isNotEmpty) {
        baseNames[id] = name;
        if (row.joinedAt != null && row.joinedAt! > 0) {
          orderHints[id] = row.joinedAt!;
        }
      }
    }
  }

  // 2. Active event record (for persisted adminDeviceId / shared status offline)
  var isActiveEventShared = false;
  try {
    final activeEvent = ref.watch(activeEventProvider).value;
    if (activeEvent != null) {
      if (activeEvent.isShared) {
        isActiveEventShared = true;
      }
      final eventAdminId = activeEvent.adminDeviceId?.trim() ?? '';
      final eventAdminName = activeEvent.adminRefereeName?.trim() ?? '';
      if (eventAdminId.isNotEmpty) {
        adminDeviceId = eventAdminId;
        activeEventDeviceIds.add(eventAdminId);
        if (eventAdminName.isNotEmpty && !baseNames.containsKey(eventAdminId)) {
          baseNames[eventAdminId] = eventAdminName;
        }
      }
    }
  } catch (_) {}

  // 3. Active tournament notes (all creators, editors, and reporters in the current event)
  final noteFirstActivity = <String, int>{};
  try {
    final notes = ref.watch(rawActiveTournamentNotesProvider).value;
    if (notes != null) {
      for (final note in notes) {
        final creatorId = note.deviceId.trim();
        final creatorName = note.refereeName.trim();
        if (creatorId.isNotEmpty) {
          activeEventDeviceIds.add(creatorId);
          if (creatorName.isNotEmpty && !baseNames.containsKey(creatorId)) {
            baseNames[creatorId] = creatorName;
          }
          if (note.createdAt > 0) {
            final prev = noteFirstActivity[creatorId];
            if (prev == null || note.createdAt < prev) {
              noteFirstActivity[creatorId] = note.createdAt;
            }
          }
        }
        for (final edit in parseNoteEditHistory(note.editHistoryJson)) {
          final editorId = edit.editedByDeviceId.trim();
          final editorName = edit.editedBy.trim();
          if (editorId.isNotEmpty) {
            activeEventDeviceIds.add(editorId);
            if (editorName.isNotEmpty && !baseNames.containsKey(editorId)) {
              baseNames[editorId] = editorName;
            }
            if (edit.editedAt > 0) {
              final prev = noteFirstActivity[editorId];
              if (prev == null || edit.editedAt < prev) {
                noteFirstActivity[editorId] = edit.editedAt;
              }
            }
          }
        }
        for (final report in parseNoteReports(note.reportsJson)) {
          final reporterId = report.reportedByDeviceId.trim();
          final reporterName = report.reportedBy.trim();
          if (reporterId.isNotEmpty) {
            activeEventDeviceIds.add(reporterId);
            if (reporterName.isNotEmpty && !baseNames.containsKey(reporterId)) {
              baseNames[reporterId] = reporterName;
            }
            if (report.reportedAt > 0) {
              final prev = noteFirstActivity[reporterId];
              if (prev == null || report.reportedAt < prev) {
                noteFirstActivity[reporterId] = report.reportedAt;
              }
            }
          }
        }
      }
    }
  } catch (_) {}

  // 4. Live share session participants and admin (overrides persisted names & join order)
  try {
    final shareState = ref.watch(shareControllerProvider);
    if (shareState.isShared) {
      isActiveEventShared = true;
    }
    final shareAdminId = shareState.adminDeviceId?.trim() ?? '';
    final shareAdminName = shareState.adminRefereeName?.trim() ?? '';
    if (shareAdminId.isNotEmpty) {
      adminDeviceId = shareAdminId;
      activeEventDeviceIds.add(shareAdminId);
      if (shareAdminName.isNotEmpty) {
        baseNames[shareAdminId] = shareAdminName;
      }
    }
    for (final participant in shareState.participants) {
      final pId = participant.deviceId.trim();
      final pName = participant.refereeName.trim();
      if (pId.isNotEmpty) {
        activeEventDeviceIds.add(pId);
        if (pName.isNotEmpty) {
          baseNames[pId] = pName;
        }
        if (participant.joinedAt > 0) {
          orderHints[pId] = participant.joinedAt;
        }
      }
    }
  } catch (_) {}

  // 5. Local referee's own active display name (always authoritative for this device)
  try {
    final settings = ref.watch(syncSettingsProvider);
    final localId = settings.deviceId.trim();
    final localName = settings.refereeName.trim();
    if (localId.isNotEmpty && localName.isNotEmpty) {
      baseNames[localId] = localName;
      if (isActiveEventShared) {
        activeEventDeviceIds.add(localId);
      }
    }
  } catch (_) {}

  // Fill order hints from note activity only when no share joinedAt is known
  for (final entry in noteFirstActivity.entries) {
    orderHints.putIfAbsent(entry.key, () => entry.value);
  }

  // Disambiguate only within the active event's participating referees
  final eventBaseNames = <String, String>{};
  for (final id in activeEventDeviceIds) {
    final name = baseNames[id];
    if (name != null && name.isNotEmpty) {
      eventBaseNames[id] = name;
    }
  }

  final disambiguatedEventNames = disambiguateRefereeNames(
    baseNamesByDeviceId: eventBaseNames,
    orderHintByDeviceId: orderHints,
    adminDeviceId: adminDeviceId,
  );

  final displayNames = <String, String>{
    ...baseNames,
    ...disambiguatedEventNames,
  };

  return RefereeNameResolutionState(
    baseNamesByDeviceId: baseNames,
    displayNamesByDeviceId: displayNames,
    orderHintByDeviceId: orderHints,
    adminDeviceId: adminDeviceId,
    activeEventDeviceIds: activeEventDeviceIds,
  );
});

/// Reactive lookup map from referee UUID (`deviceId`) to the latest disambiguated display name.
final refereeNameMapProvider = Provider.autoDispose<Map<String, String>>((ref) {
  return ref.watch(refereeNameResolutionProvider).displayNamesByDeviceId;
});

/// Returns the non-editable disambiguation suffix (e.g. ` - 1`) for the local referee
/// in the active event, or `null` if their display name is currently unique.
final localRefereeDisambiguationSuffixProvider =
    Provider.autoDispose<String?>((ref) {
  try {
    final settings = ref.watch(syncSettingsProvider);
    final resolution = ref.watch(refereeNameResolutionProvider);
    return resolution.disambiguationSuffixFor(settings.deviceId);
  } catch (_) {
    return null;
  }
});

/// Resolves a referee's display name for [deviceId] using [refereeNames],
/// falling back to the stored snapshot [fallbackName] when no mapping exists.
String resolveRefereeName({
  required String? deviceId,
  required String fallbackName,
  required Map<String, String> refereeNames,
}) {
  final cleanId = deviceId?.trim() ?? '';
  if (cleanId.isNotEmpty) {
    final mapped = refereeNames[cleanId]?.trim();
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
  }
  return fallbackName;
}
