import 'dart:convert';

class NoteValueChange<T> {
  final T from;
  final T to;

  const NoteValueChange({
    required this.from,
    required this.to,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! NoteValueChange<T>) return false;
    if (from is List && to is List && other.from is List && other.to is List) {
      return _listEquals(from as List, other.from as List) &&
          _listEquals(to as List, other.to as List);
    }
    return from == other.from && to == other.to;
  }

  @override
  int get hashCode => Object.hash(from, to);
}

class NoteEditChanges {
  final NoteValueChange<String>? teamNumber;
  final NoteValueChange<String?>? matchId;
  final NoteValueChange<String>? severity;
  final NoteValueChange<List<String>>? ruleCodes;
  final NoteValueChange<String>? notes;
  final NoteValueChange<int>? photoCount;
  final NoteValueChange<bool>? forJudges;

  const NoteEditChanges({
    this.teamNumber,
    this.matchId,
    this.severity,
    this.ruleCodes,
    this.notes,
    this.photoCount,
    this.forJudges,
  });

  bool get isEmpty =>
      teamNumber == null &&
      matchId == null &&
      severity == null &&
      ruleCodes == null &&
      notes == null &&
      photoCount == null &&
      forJudges == null;

  bool get isNotEmpty => !isEmpty;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (teamNumber != null) {
      map['teamNumber'] = {'from': teamNumber!.from, 'to': teamNumber!.to};
    }
    if (matchId != null) {
      map['matchId'] = {'from': matchId!.from, 'to': matchId!.to};
    }
    if (severity != null) {
      map['severity'] = {'from': severity!.from, 'to': severity!.to};
    }
    if (ruleCodes != null) {
      map['ruleCodes'] = {'from': ruleCodes!.from, 'to': ruleCodes!.to};
    }
    if (notes != null) {
      map['notes'] = {'from': notes!.from, 'to': notes!.to};
    }
    if (photoCount != null) {
      map['photoCount'] = {'from': photoCount!.from, 'to': photoCount!.to};
    }
    if (forJudges != null) {
      map['forJudges'] = {'from': forJudges!.from, 'to': forJudges!.to};
    }
    return map;
  }

  factory NoteEditChanges.fromJson(Map<String, dynamic> json) {
    NoteValueChange<String>? parseStringChange(dynamic raw) {
      if (raw is! Map) return null;
      return NoteValueChange<String>(
        from: raw['from']?.toString() ?? '',
        to: raw['to']?.toString() ?? '',
      );
    }

    NoteValueChange<String?>? parseNullableStringChange(dynamic raw) {
      if (raw is! Map) return null;
      return NoteValueChange<String?>(
        from: raw['from']?.toString(),
        to: raw['to']?.toString(),
      );
    }

    NoteValueChange<List<String>>? parseRuleCodesChange(dynamic raw) {
      if (raw is! Map) return null;
      List<String> toStringList(dynamic v) {
        if (v is List) {
          return v.map((e) => e.toString()).toList();
        }
        return const [];
      }

      return NoteValueChange<List<String>>(
        from: toStringList(raw['from']),
        to: toStringList(raw['to']),
      );
    }

    NoteValueChange<int>? parseIntChange(dynamic raw) {
      if (raw is! Map) return null;
      int parseInt(dynamic v) =>
          v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;
      return NoteValueChange<int>(
        from: parseInt(raw['from']),
        to: parseInt(raw['to']),
      );
    }

    NoteValueChange<bool>? parseBoolChange(dynamic raw) {
      if (raw is! Map) return null;
      bool parseBool(dynamic v) {
        if (v is bool) return v;
        if (v is num) return v != 0;
        return v?.toString().trim().toLowerCase() == 'true';
      }

      return NoteValueChange<bool>(
        from: parseBool(raw['from']),
        to: parseBool(raw['to']),
      );
    }

    return NoteEditChanges(
      teamNumber: parseStringChange(json['teamNumber']),
      matchId: parseNullableStringChange(json['matchId']),
      severity: parseStringChange(json['severity']),
      ruleCodes: parseRuleCodesChange(json['ruleCodes']),
      notes: parseStringChange(json['notes']),
      photoCount: parseIntChange(json['photoCount']),
      forJudges: parseBoolChange(json['forJudges']),
    );
  }
}

class NoteEditEntry {
  final String editedBy;
  final String editedByDeviceId;
  final int editedAt;
  final NoteEditChanges changes;

  const NoteEditEntry({
    required this.editedBy,
    required this.editedByDeviceId,
    required this.editedAt,
    required this.changes,
  });

  Map<String, dynamic> toJson() {
    return {
      'editedBy': editedBy,
      'editedByDeviceId': editedByDeviceId,
      'editedAt': editedAt,
      'changes': changes.toJson(),
    };
  }

  factory NoteEditEntry.fromJson(Map<String, dynamic> json) {
    final changesRaw = json['changes'];
    final changesMap = changesRaw is Map
        ? Map<String, dynamic>.from(changesRaw)
        : const <String, dynamic>{};

    final editedAtRaw = json['editedAt'];
    final editedAt = editedAtRaw is num
        ? editedAtRaw.toInt()
        : int.tryParse(editedAtRaw?.toString() ?? '') ?? 0;

    return NoteEditEntry(
      editedBy: json['editedBy']?.toString() ?? '',
      editedByDeviceId: json['editedByDeviceId']?.toString() ?? '',
      editedAt: editedAt,
      changes: NoteEditChanges.fromJson(changesMap),
    );
  }
}

List<String> parseRuleCodesList(String? ruleCodesJson) {
  if (ruleCodesJson == null || ruleCodesJson.trim().isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(ruleCodesJson);
    if (decoded is List) {
      return decoded
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
  } catch (_) {}
  return const [];
}

List<String> _normalizeRuleCodesForComparison(List<String> codes) {
  final seen = <String>{};
  final normalized = <String>[];
  for (final code in codes) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) continue;
    final key = trimmed.toUpperCase();
    if (seen.add(key)) {
      normalized.add(trimmed);
    }
  }
  return normalized;
}

bool _ruleCodeSetsEqual(List<String> a, List<String> b) {
  final setA = a.map((e) => e.trim().toUpperCase()).where((e) => e.isNotEmpty).toSet();
  final setB = b.map((e) => e.trim().toUpperCase()).where((e) => e.isNotEmpty).toSet();
  return setA.length == setB.length && setA.containsAll(setB);
}

NoteEditChanges computeNoteEditChanges({
  required String oldTeamNumber,
  required String newTeamNumber,
  required String? oldMatchId,
  required String? newMatchId,
  required String oldSeverity,
  required String newSeverity,
  required List<String> oldRuleCodes,
  required List<String> newRuleCodes,
  required String oldNotes,
  required String newNotes,
  List<String>? oldPhotoIds,
  List<String>? newPhotoIds,
  bool? oldForJudges,
  bool? newForJudges,
}) {
  final cleanOldTeam = oldTeamNumber.trim().toUpperCase();
  final cleanNewTeam = newTeamNumber.trim().toUpperCase();

  final cleanOldMatch = (oldMatchId == null || oldMatchId.trim().isEmpty)
      ? null
      : oldMatchId.trim().toUpperCase();
  final cleanNewMatch = (newMatchId == null || newMatchId.trim().isEmpty)
      ? null
      : newMatchId.trim().toUpperCase();

  final cleanOldSeverity = oldSeverity.trim().toLowerCase();
  final cleanNewSeverity = newSeverity.trim().toLowerCase();

  final cleanOldRules = _normalizeRuleCodesForComparison(oldRuleCodes);
  final cleanNewRules = _normalizeRuleCodesForComparison(newRuleCodes);

  final cleanOldNotes = oldNotes.trim();
  final cleanNewNotes = newNotes.trim();

  NoteValueChange<int>? photoChange;
  if (oldPhotoIds != null && newPhotoIds != null) {
    final oldSet = oldPhotoIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final newSet = newPhotoIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final photosChanged = oldSet.length != newSet.length || !oldSet.containsAll(newSet);
    if (photosChanged) {
      photoChange = NoteValueChange<int>(from: oldSet.length, to: newSet.length);
    }
  }

  return NoteEditChanges(
    teamNumber: cleanOldTeam != cleanNewTeam
        ? NoteValueChange<String>(from: cleanOldTeam, to: cleanNewTeam)
        : null,
    matchId: cleanOldMatch != cleanNewMatch
        ? NoteValueChange<String?>(from: cleanOldMatch, to: cleanNewMatch)
        : null,
    severity: cleanOldSeverity != cleanNewSeverity
        ? NoteValueChange<String>(from: cleanOldSeverity, to: cleanNewSeverity)
        : null,
    ruleCodes: !_ruleCodeSetsEqual(cleanOldRules, cleanNewRules)
        ? NoteValueChange<List<String>>(from: cleanOldRules, to: cleanNewRules)
        : null,
    notes: cleanOldNotes != cleanNewNotes
        ? NoteValueChange<String>(from: cleanOldNotes, to: cleanNewNotes)
        : null,
    photoCount: photoChange,
    forJudges: (oldForJudges != null &&
            newForJudges != null &&
            oldForJudges != newForJudges)
        ? NoteValueChange<bool>(from: oldForJudges, to: newForJudges)
        : null,
  );
}

List<NoteEditEntry> parseNoteEditHistory(String? editHistoryJson) {
  if (editHistoryJson == null || editHistoryJson.trim().isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(editHistoryJson);
    return parseNoteEditHistoryDynamic(decoded);
  } catch (_) {
    return const [];
  }
}

List<NoteEditEntry> parseNoteEditHistoryDynamic(dynamic raw) {
  if (raw == null) return const [];
  dynamic decoded = raw;
  if (raw is String) {
    if (raw.trim().isEmpty) return const [];
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const [];
    }
  }
  if (decoded is! List) return const [];

  final entries = <NoteEditEntry>[];
  for (final item in decoded) {
    if (item is Map) {
      entries.add(NoteEditEntry.fromJson(Map<String, dynamic>.from(item)));
    }
  }
  entries.sort((a, b) => a.editedAt.compareTo(b.editedAt));
  return entries;
}

String encodeNoteEditHistory(List<NoteEditEntry> entries) {
  final sorted = List<NoteEditEntry>.from(entries)
    ..sort((a, b) => a.editedAt.compareTo(b.editedAt));
  return jsonEncode(sorted.map((e) => e.toJson()).toList());
}

List<NoteEditEntry> mergeNoteEditHistories(
  List<NoteEditEntry> local,
  List<NoteEditEntry> remote,
) {
  if (local.isEmpty && remote.isEmpty) return const [];
  if (local.isEmpty) {
    return List<NoteEditEntry>.from(remote)
      ..sort((a, b) => a.editedAt.compareTo(b.editedAt));
  }
  if (remote.isEmpty) {
    return List<NoteEditEntry>.from(local)
      ..sort((a, b) => a.editedAt.compareTo(b.editedAt));
  }

  final mergedByKey = <String, NoteEditEntry>{};
  String keyFor(NoteEditEntry e) =>
      '${e.editedAt}|${e.editedByDeviceId}|${e.editedBy}';

  for (final entry in local) {
    mergedByKey[keyFor(entry)] = entry;
  }
  for (final entry in remote) {
    mergedByKey[keyFor(entry)] = entry;
  }

  final merged = mergedByKey.values.toList()
    ..sort((a, b) => a.editedAt.compareTo(b.editedAt));
  return merged;
}

bool _listEquals(List a, List b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
