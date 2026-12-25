import 'dart:convert';
import 'package:flutter/foundation.dart' show listEquals;
import '../../database/app_database.dart';

const int kDefaultEscalateToDqThreshold = 3;
const int kMinEscalateToDqThreshold = 2;
const int kMaxEscalateToDqThreshold = 10;
const int kEscalateToDqOff = 0;

const List<int> kEscalateToDqOptions = [0, 2, 3, 4, 5, 6, 7, 8, 9, 10];

final _escalationRuleBracketsRegex = RegExp(r'[<>]');

/// Normalizes a rule code for per-rule escalation counting (strips `<`/`>`, trims, uppercases).
String normalizeEscalationRuleCode(String rawCode) {
  return rawCode.replaceAll(_escalationRuleBracketsRegex, '').trim().toUpperCase();
}

/// Decodes a note's `ruleCodesJson` into a deduplicated set of normalized rule codes.
Set<String> extractNormalizedRuleCodes(String ruleCodesJson) {
  final Set<String> codes = {};
  try {
    final decoded = jsonDecode(ruleCodesJson);
    if (decoded is List) {
      for (final item in decoded) {
        if (item == null) continue;
        final normalized = normalizeEscalationRuleCode(item.toString());
        if (normalized.isNotEmpty) {
          codes.add(normalized);
        }
      }
    }
  } catch (_) {}
  return codes;
}

/// Normalizes an Escalate-to-DQ threshold value.
///
/// - `null` falls back to [fallback] (itself normalized).
/// - `<= 0` represents Off ([kEscalateToDqOff]).
/// - Positive values are clamped to
///   [[kMinEscalateToDqThreshold], [kMaxEscalateToDqThreshold]].
int normalizeEscalateToDqThreshold(
  int? raw, {
  int fallback = kDefaultEscalateToDqThreshold,
}) {
  if (raw == null) {
    if (fallback <= 0) return kEscalateToDqOff;
    return fallback.clamp(kMinEscalateToDqThreshold, kMaxEscalateToDqThreshold);
  }
  if (raw <= 0) return kEscalateToDqOff;
  return raw.clamp(kMinEscalateToDqThreshold, kMaxEscalateToDqThreshold);
}

/// Parses a dynamic JSON value into a normalized threshold, or `null` if
/// absent or unparseable.
int? parseNullableEscalateToDqThreshold(dynamic raw) {
  if (raw == null) return null;
  int? parsed;
  if (raw is int) {
    parsed = raw;
  } else if (raw is num) {
    parsed = raw.toInt();
  } else if (raw is String) {
    parsed = int.tryParse(raw.trim());
  }
  if (parsed == null) return null;
  return normalizeEscalateToDqThreshold(parsed);
}

enum EscalationLevel {
  none,
  approaching,
  recommended,
}

class RuleEscalationEntry {
  final String ruleCode;
  final int minorCount;
  final EscalationLevel level;

  const RuleEscalationEntry({
    required this.ruleCode,
    required this.minorCount,
    required this.level,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RuleEscalationEntry &&
        other.ruleCode == ruleCode &&
        other.minorCount == minorCount &&
        other.level == level;
  }

  @override
  int get hashCode => Object.hash(ruleCode, minorCount, level);
}

class TeamEscalationStatus {
  final int minorCount;
  final int threshold;
  final EscalationLevel level;
  final List<RuleEscalationEntry> triggeringRules;

  const TeamEscalationStatus({
    required this.minorCount,
    required this.threshold,
    required this.level,
    this.triggeringRules = const [],
  });

  bool get isEnabled => threshold >= kMinEscalateToDqThreshold;
  bool get isApproaching => level == EscalationLevel.approaching;
  bool get isRecommended => level == EscalationLevel.recommended;
  bool get hasWarning => level != EscalationLevel.none;
  String? get primaryRuleCode =>
      triggeringRules.isNotEmpty ? triggeringRules.first.ruleCode : null;
  String get formattedRuleCodes =>
      triggeringRules.map((r) => r.ruleCode).join(', ');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TeamEscalationStatus &&
        other.minorCount == minorCount &&
        other.threshold == threshold &&
        other.level == level &&
        listEquals(other.triggeringRules, triggeringRules);
  }

  @override
  int get hashCode => Object.hash(
        minorCount,
        threshold,
        level,
        Object.hashAll(triggeringRules),
      );
}

int _compareRuleEscalationEntries(
  RuleEscalationEntry a,
  RuleEscalationEntry b,
) {
  final countDiff = b.minorCount.compareTo(a.minorCount);
  if (countDiff != 0) return countDiff;
  return a.ruleCode.compareTo(b.ruleCode);
}

/// Counts non-deleted minor violation notes for [teamNumber] grouped by
/// normalized rule code.
///
/// Duplicate occurrences of the same rule code within a single note are counted
/// once. Minor notes without any rule codes do not contribute to any rule count.
Map<String, int> countTeamMinorViolationsByRule(
  Iterable<IncidentNote> notes, {
  required String teamNumber,
  String? excludeNoteId,
}) {
  final target = teamNumber.trim().toUpperCase();
  if (target.isEmpty) return const {};

  final Map<String, int> counts = {};
  for (final note in notes) {
    if (note.isDeleted) continue;
    if (excludeNoteId != null && note.id == excludeNoteId) continue;
    if (note.teamNumber.trim().toUpperCase() != target) continue;
    if (note.severity.trim().toLowerCase() != 'minor') continue;

    for (final code in extractNormalizedRuleCodes(note.ruleCodesJson)) {
      counts[code] = (counts[code] ?? 0) + 1;
    }
  }
  return counts;
}

/// Evaluates a team's escalation status based on repeated minor violations of
/// the same rule against [threshold].
TeamEscalationStatus evaluateTeamEscalationByRule({
  required Map<String, int> minorCountsByRule,
  required int threshold,
}) {
  if (threshold < kMinEscalateToDqThreshold || minorCountsByRule.isEmpty) {
    return TeamEscalationStatus(
      minorCount: 0,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }

  final List<RuleEscalationEntry> recommended = [];
  final List<RuleEscalationEntry> approaching = [];
  var maxCount = 0;

  for (final entry in minorCountsByRule.entries) {
    final code = normalizeEscalationRuleCode(entry.key);
    final count = entry.value;
    if (code.isEmpty || count <= 0) continue;
    if (count > maxCount) {
      maxCount = count;
    }
    if (count >= threshold) {
      recommended.add(
        RuleEscalationEntry(
          ruleCode: code,
          minorCount: count,
          level: EscalationLevel.recommended,
        ),
      );
    } else if (count == threshold - 1) {
      approaching.add(
        RuleEscalationEntry(
          ruleCode: code,
          minorCount: count,
          level: EscalationLevel.approaching,
        ),
      );
    }
  }

  if (recommended.isNotEmpty) {
    recommended.sort(_compareRuleEscalationEntries);
    return TeamEscalationStatus(
      minorCount: recommended.first.minorCount,
      threshold: threshold,
      level: EscalationLevel.recommended,
      triggeringRules: recommended,
    );
  }

  if (approaching.isNotEmpty) {
    approaching.sort(_compareRuleEscalationEntries);
    return TeamEscalationStatus(
      minorCount: approaching.first.minorCount,
      threshold: threshold,
      level: EscalationLevel.approaching,
      triggeringRules: approaching,
    );
  }

  return TeamEscalationStatus(
    minorCount: maxCount,
    threshold: threshold,
    level: EscalationLevel.none,
  );
}

/// Evaluates whether saving a pending note as [selectedSeverity] with
/// [selectedRuleCodes] reaches or exceeds [threshold] for any individual rule
/// given [priorMinorCountsByRule].
TeamEscalationStatus evaluatePendingNoteEscalationByRule({
  required Map<String, int> priorMinorCountsByRule,
  required Iterable<String> selectedRuleCodes,
  required String selectedSeverity,
  required int threshold,
}) {
  if (threshold < kMinEscalateToDqThreshold ||
      selectedSeverity.trim().toLowerCase() != 'minor') {
    return TeamEscalationStatus(
      minorCount: 0,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }

  final Set<String> normalizedSelected = {};
  for (final raw in selectedRuleCodes) {
    final code = normalizeEscalationRuleCode(raw);
    if (code.isNotEmpty) {
      normalizedSelected.add(code);
    }
  }
  if (normalizedSelected.isEmpty) {
    return TeamEscalationStatus(
      minorCount: 0,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }

  final List<RuleEscalationEntry> triggered = [];
  for (final code in normalizedSelected) {
    final projected = (priorMinorCountsByRule[code] ?? 0) + 1;
    if (projected >= threshold) {
      triggered.add(
        RuleEscalationEntry(
          ruleCode: code,
          minorCount: projected,
          level: EscalationLevel.recommended,
        ),
      );
    }
  }

  if (triggered.isEmpty) {
    return TeamEscalationStatus(
      minorCount: 0,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }

  triggered.sort(_compareRuleEscalationEntries);
  return TeamEscalationStatus(
    minorCount: triggered.first.minorCount,
    threshold: threshold,
    level: EscalationLevel.recommended,
    triggeringRules: triggered,
  );
}
