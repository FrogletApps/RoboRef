import '../../database/app_database.dart';

const int kDefaultEscalateToDqThreshold = 3;
const int kMinEscalateToDqThreshold = 2;
const int kMaxEscalateToDqThreshold = 10;
const int kEscalateToDqOff = 0;

const List<int> kEscalateToDqOptions = [0, 2, 3, 4, 5, 6, 7, 8, 9, 10];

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

class TeamEscalationStatus {
  final int minorCount;
  final int threshold;
  final EscalationLevel level;

  const TeamEscalationStatus({
    required this.minorCount,
    required this.threshold,
    required this.level,
  });

  bool get isEnabled => threshold >= kMinEscalateToDqThreshold;
  bool get isApproaching => level == EscalationLevel.approaching;
  bool get isRecommended => level == EscalationLevel.recommended;
  bool get hasWarning => level != EscalationLevel.none;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TeamEscalationStatus &&
        other.minorCount == minorCount &&
        other.threshold == threshold &&
        other.level == level;
  }

  @override
  int get hashCode => Object.hash(minorCount, threshold, level);
}

/// Counts non-deleted minor violation notes for [teamNumber] at an event.
int countTeamMinorViolations(
  Iterable<IncidentNote> notes, {
  required String teamNumber,
  String? excludeNoteId,
}) {
  final target = teamNumber.trim().toUpperCase();
  if (target.isEmpty) return 0;

  var count = 0;
  for (final note in notes) {
    if (note.isDeleted) continue;
    if (excludeNoteId != null && note.id == excludeNoteId) continue;
    if (note.teamNumber.trim().toUpperCase() != target) continue;
    if (note.severity.trim().toLowerCase() == 'minor') {
      count++;
    }
  }
  return count;
}

/// Evaluates a team's current escalation status given existing [minorCount]
/// and the active [threshold].
TeamEscalationStatus evaluateTeamEscalation({
  required int minorCount,
  required int threshold,
}) {
  if (threshold < kMinEscalateToDqThreshold || minorCount <= 0) {
    return TeamEscalationStatus(
      minorCount: minorCount,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }
  if (minorCount >= threshold) {
    return TeamEscalationStatus(
      minorCount: minorCount,
      threshold: threshold,
      level: EscalationLevel.recommended,
    );
  }
  if (minorCount == threshold - 1) {
    return TeamEscalationStatus(
      minorCount: minorCount,
      threshold: threshold,
      level: EscalationLevel.approaching,
    );
  }
  return TeamEscalationStatus(
    minorCount: minorCount,
    threshold: threshold,
    level: EscalationLevel.none,
  );
}

/// Evaluates whether saving a pending note as [selectedSeverity] reaches or
/// exceeds [threshold] given [priorMinorCount] for the team.
TeamEscalationStatus evaluatePendingNoteEscalation({
  required int priorMinorCount,
  required String selectedSeverity,
  required int threshold,
}) {
  if (threshold < kMinEscalateToDqThreshold ||
      selectedSeverity.trim().toLowerCase() != 'minor') {
    return TeamEscalationStatus(
      minorCount: priorMinorCount,
      threshold: threshold,
      level: EscalationLevel.none,
    );
  }
  final projected = priorMinorCount + 1;
  return TeamEscalationStatus(
    minorCount: projected,
    threshold: threshold,
    level: projected >= threshold
        ? EscalationLevel.recommended
        : EscalationLevel.none,
  );
}
