import 'package:flutter/foundation.dart' show listEquals;
import '../../database/app_database.dart';
import 'escalation_utils.dart';
import 'match_utils.dart';

/// Returns `true` if [severity] represents a minor or major violation.
bool isViolationSeverity(String severity) {
  final normalized = severity.trim().toLowerCase();
  return normalized == 'minor' || normalized == 'major';
}

/// Normalizes a match identifier for equality comparison across formats
/// (e.g. `'Q12'`, `'Q 12'`, `'Qualification 12'`, and `'Qual #12'`).
///
/// Entries marked `(Old schedule)` remain distinct from current schedule matches.
String normalizeMatchKeyForComparison(String? rawMatchId) {
  if (rawMatchId == null) return '';
  final trimmed = rawMatchId.trim();
  if (trimmed.isEmpty) return '';
  return normalizeMatchName(trimmed).trim().toUpperCase();
}

enum MatchViolationConflictKind {
  none,
  mixedMajorAndMinor,
  duplicateMinor,
  duplicateMajor,
}

class SameMatchViolationConflict {
  final MatchViolationConflictKind kind;
  final String teamNumber;
  final String matchDisplayName;
  final String pendingSeverity;
  final int existingMinorCount;
  final int existingMajorCount;
  final List<String> conflictingRuleCodes;

  const SameMatchViolationConflict({
    required this.kind,
    required this.teamNumber,
    required this.matchDisplayName,
    required this.pendingSeverity,
    required this.existingMinorCount,
    required this.existingMajorCount,
    this.conflictingRuleCodes = const [],
  });

  const SameMatchViolationConflict.none()
      : kind = MatchViolationConflictKind.none,
        teamNumber = '',
        matchDisplayName = '',
        pendingSeverity = '',
        existingMinorCount = 0,
        existingMajorCount = 0,
        conflictingRuleCodes = const [];

  bool get hasConflict => kind != MatchViolationConflictKind.none;
  int get existingViolationCount => existingMinorCount + existingMajorCount;
  String get formattedRuleCodes => conflictingRuleCodes.join(', ');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SameMatchViolationConflict &&
        other.kind == kind &&
        other.teamNumber == teamNumber &&
        other.matchDisplayName == matchDisplayName &&
        other.pendingSeverity == pendingSeverity &&
        other.existingMinorCount == existingMinorCount &&
        other.existingMajorCount == existingMajorCount &&
        listEquals(other.conflictingRuleCodes, conflictingRuleCodes);
  }

  @override
  int get hashCode => Object.hash(
        kind,
        teamNumber,
        matchDisplayName,
        pendingSeverity,
        existingMinorCount,
        existingMajorCount,
        Object.hashAll(conflictingRuleCodes),
      );
}

/// Evaluates whether saving a `minor` or `major` violation for [teamNumber] on
/// [matchId] with [pendingRuleCodes] conflicts with existing non-deleted
/// `minor` or `major` violations logged for the same team, same match, and at
/// least one overlapping normalized rule code.
///
/// When [editingNote] is supplied and its normalized `(teamNumber, matchId, severity)`
/// tuple is unchanged, only newly added rule codes are checked for conflicts so
/// editing text, photos, flags, or removing rules does not re-prompt the user.
SameMatchViolationConflict evaluateSameMatchViolationConflict({
  required Iterable<IncidentNote> existingNotes,
  required String teamNumber,
  required String? matchId,
  required String pendingSeverity,
  required Iterable<String> pendingRuleCodes,
  IncidentNote? editingNote,
}) {
  final cleanTeam = teamNumber.trim().toUpperCase();
  final cleanMatchKey = normalizeMatchKeyForComparison(matchId);
  final cleanSeverity = pendingSeverity.trim().toLowerCase();

  if (cleanTeam.isEmpty ||
      cleanMatchKey.isEmpty ||
      !isViolationSeverity(cleanSeverity)) {
    return const SameMatchViolationConflict.none();
  }

  final normalizedPendingRules = <String>{};
  for (final raw in pendingRuleCodes) {
    final normalized = normalizeEscalationRuleCode(raw);
    if (normalized.isNotEmpty) {
      normalizedPendingRules.add(normalized);
    }
  }
  if (normalizedPendingRules.isEmpty) {
    return const SameMatchViolationConflict.none();
  }

  Set<String> candidateRuleCodes = normalizedPendingRules;
  if (editingNote != null) {
    final editingTeam = editingNote.teamNumber.trim().toUpperCase();
    final editingMatchKey = normalizeMatchKeyForComparison(editingNote.matchId);
    final editingSeverity = editingNote.severity.trim().toLowerCase();
    if (editingTeam == cleanTeam &&
        editingMatchKey == cleanMatchKey &&
        editingSeverity == cleanSeverity) {
      final editingRules = extractNormalizedRuleCodes(editingNote.ruleCodesJson);
      candidateRuleCodes = normalizedPendingRules.difference(editingRules);
      if (candidateRuleCodes.isEmpty) {
        return const SameMatchViolationConflict.none();
      }
    }
  }

  var existingMinorCount = 0;
  var existingMajorCount = 0;
  final matchedRuleCodes = <String>{};

  for (final note in existingNotes) {
    if (note.isDeleted) continue;
    if (editingNote != null && note.id == editingNote.id) continue;
    if (note.teamNumber.trim().toUpperCase() != cleanTeam) continue;
    if (normalizeMatchKeyForComparison(note.matchId) != cleanMatchKey) continue;

    final noteSeverity = note.severity.trim().toLowerCase();
    if (!isViolationSeverity(noteSeverity)) continue;

    final noteRules = extractNormalizedRuleCodes(note.ruleCodesJson);
    final overlap = noteRules.intersection(candidateRuleCodes);
    if (overlap.isEmpty) continue;

    matchedRuleCodes.addAll(overlap);
    if (noteSeverity == 'minor') {
      existingMinorCount++;
    } else {
      existingMajorCount++;
    }
  }

  if (existingMinorCount == 0 && existingMajorCount == 0) {
    return const SameMatchViolationConflict.none();
  }

  final MatchViolationConflictKind kind;
  if (cleanSeverity == 'minor') {
    kind = existingMajorCount > 0
        ? MatchViolationConflictKind.mixedMajorAndMinor
        : MatchViolationConflictKind.duplicateMinor;
  } else {
    kind = existingMinorCount > 0
        ? MatchViolationConflictKind.mixedMajorAndMinor
        : MatchViolationConflictKind.duplicateMajor;
  }

  final formatted = formatMatchShortName(matchId);
  final displayMatch = formatted.isNotEmpty ? formatted : matchId!.trim();
  final sortedRules = matchedRuleCodes.toList()..sort();

  return SameMatchViolationConflict(
    kind: kind,
    teamNumber: cleanTeam,
    matchDisplayName: displayMatch,
    pendingSeverity: cleanSeverity,
    existingMinorCount: existingMinorCount,
    existingMajorCount: existingMajorCount,
    conflictingRuleCodes: sortedRules,
  );
}
