import 'dart:convert';

import '../../database/app_database.dart';
import '../../features/rules/models/rule_model.dart';

// Pre-compiled regular expression constant to optimize team number sorting performance.
// Reusing a single compiled RegExp instance eliminates repeated compilation overhead
// during natural team ordering comparisons (O(N log N)).
final _chunksRegex = RegExp(r'(\d+|\D+)');

/// Returns the English ordinal suffix ('st', 'nd', 'rd', 'th') for a given integer rank.
String getOrdinalSuffix(int number) {
  final abs = number.abs();
  final mod100 = abs % 100;
  if (mod100 >= 11 && mod100 <= 13) {
    return 'th';
  }
  switch (abs % 10) {
    case 1:
      return 'st';
    case 2:
      return 'nd';
    case 3:
      return 'rd';
    default:
      return 'th';
  }
}

/// Compares two team numbers using natural ordering:
/// - Numeric team numbers are ordered by their integer value first (e.g. '96F' < '1016X').
/// - Letter suffixes are compared alphabetically (e.g. '96A' < '96B').
/// - Numeric teams precede purely non-numeric team names (e.g. '96F' < 'AURA').
/// - Purely non-numeric team names are compared alphabetically (e.g. 'AURA' < 'BLRS').
int compareTeamNumbers(String? a, String? b) {
  if (a == null && b == null) return 0;
  if (a == null || a.trim().isEmpty) return 1;
  if (b == null || b.trim().isEmpty) return -1;

  final strA = a.trim();
  final strB = b.trim();

  if (strA == strB) return 0;

  final chunksA = _splitIntoChunks(strA);
  final chunksB = _splitIntoChunks(strB);

  final minLen = chunksA.length < chunksB.length ? chunksA.length : chunksB.length;
  for (int i = 0; i < minLen; i++) {
    final chunkA = chunksA[i];
    final chunkB = chunksB[i];

    if (chunkA.isNumber && chunkB.isNumber) {
      final numCompare = chunkA.numValue.compareTo(chunkB.numValue);
      if (numCompare != 0) return numCompare;
    } else if (chunkA.isNumber && !chunkB.isNumber) {
      return -1;
    } else if (!chunkA.isNumber && chunkB.isNumber) {
      return 1;
    } else {
      final caseInsensitive = chunkA.textValue.toUpperCase().compareTo(chunkB.textValue.toUpperCase());
      if (caseInsensitive != 0) return caseInsensitive;
      final exact = chunkA.textValue.compareTo(chunkB.textValue);
      if (exact != 0) return exact;
    }
  }

  final lengthCompare = chunksA.length.compareTo(chunksB.length);
  if (lengthCompare != 0) return lengthCompare;

  return strA.compareTo(strB);
}

/// Sort criteria available on the Team List screen.
enum TeamSortField {
  number,
  rank,
  name,
  school,
}

/// Lightweight view model representing a team entry on the Team List screen,
/// combining registered tournament metadata with incident note presence.
class TeamListEntry {
  final String teamNumber;
  final String? teamName;
  final String? school;
  final int? rank;

  const TeamListEntry({
    required this.teamNumber,
    this.teamName,
    this.school,
    this.rank,
  });
}

/// Returns a trimmed custom display name for a team, or `null` if missing or
/// equal to the default fallback (`"Team <teamNumber>"`).
String? normalizeTeamDisplayName(String? teamName, String teamNumber) {
  final trimmed = teamName?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed == 'Team ${teamNumber.trim()}') return null;
  return trimmed;
}

/// Returns a trimmed school/organization name, or `null` if missing or blank.
String? normalizeTeamSchool(String? organization) {
  final trimmed = organization?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

/// Returns true if the given team matches [query] on team number, custom team
/// name, or school/organization (case-insensitive substring match).
bool matchesTeamSearch({
  required String query,
  required String teamNumber,
  String? teamName,
  String? school,
}) {
  final cleanQuery = query.trim().toLowerCase();
  if (cleanQuery.isEmpty) return true;

  if (teamNumber.trim().toLowerCase().contains(cleanQuery)) {
    return true;
  }

  final displayName = normalizeTeamDisplayName(teamName, teamNumber);
  if (displayName != null && displayName.toLowerCase().contains(cleanQuery)) {
    return true;
  }

  final normalizedSchool = normalizeTeamSchool(school);
  if (normalizedSchool != null &&
      normalizedSchool.toLowerCase().contains(cleanQuery)) {
    return true;
  }

  return false;
}

int _compareTextCaseInsensitive(String a, String b) {
  final lowerCmp = a.toLowerCase().compareTo(b.toLowerCase());
  if (lowerCmp != 0) return lowerCmp;
  return a.compareTo(b);
}

/// Compares two [TeamListEntry] items according to [sortBy] and [ascending].
///
/// Missing metadata (unranked, unnamed, or missing school) is always placed
/// after populated entries regardless of sort direction. Ties are broken
/// deterministically using natural team number ordering.
int compareTeamEntries(
  TeamListEntry a,
  TeamListEntry b, {
  required TeamSortField sortBy,
  bool ascending = true,
}) {
  switch (sortBy) {
    case TeamSortField.number:
      final cmp = compareTeamNumbers(a.teamNumber, b.teamNumber);
      return ascending ? cmp : -cmp;

    case TeamSortField.rank:
      final rankA = a.rank;
      final rankB = b.rank;
      if (rankA == null && rankB == null) {
        return compareTeamNumbers(a.teamNumber, b.teamNumber);
      }
      if (rankA == null) return 1;
      if (rankB == null) return -1;
      final cmp = rankA.compareTo(rankB);
      if (cmp != 0) return ascending ? cmp : -cmp;
      return compareTeamNumbers(a.teamNumber, b.teamNumber);

    case TeamSortField.name:
      final nameA = normalizeTeamDisplayName(a.teamName, a.teamNumber);
      final nameB = normalizeTeamDisplayName(b.teamName, b.teamNumber);
      if (nameA == null && nameB == null) {
        return compareTeamNumbers(a.teamNumber, b.teamNumber);
      }
      if (nameA == null) return 1;
      if (nameB == null) return -1;
      final cmp = _compareTextCaseInsensitive(nameA, nameB);
      if (cmp != 0) return ascending ? cmp : -cmp;
      return compareTeamNumbers(a.teamNumber, b.teamNumber);

    case TeamSortField.school:
      final schoolA = normalizeTeamSchool(a.school);
      final schoolB = normalizeTeamSchool(b.school);
      if (schoolA == null && schoolB == null) {
        return compareTeamNumbers(a.teamNumber, b.teamNumber);
      }
      if (schoolA == null) return 1;
      if (schoolB == null) return -1;
      final cmp = _compareTextCaseInsensitive(schoolA, schoolB);
      if (cmp != 0) return ascending ? cmp : -cmp;
      return compareTeamNumbers(a.teamNumber, b.teamNumber);
  }
}

/// Comparator for Drift [Team] database entities by natural team number order.
int compareTeams(Team a, Team b) {
  return compareTeamNumbers(a.teamNumber, b.teamNumber);
}

/// Priority order for issue pills displayed on the Team List screen:
/// Major -> Minor -> Inspection -> Disabled -> General.
const List<String> teamListIssueSeverityOrder = [
  'major',
  'minor',
  'inspection',
  'disabled',
  'general',
];

final _ruleBracketsRegex = RegExp(r'[<>]');

/// Categorized counts of incident notes for a team (Major, Minor, Other).
class TeamNoteSummaryCounts {
  final int major;
  final int minor;
  final int other;

  const TeamNoteSummaryCounts({
    this.major = 0,
    this.minor = 0,
    this.other = 0,
  });

  int get total => major + minor + other;
  bool get isEmpty => total == 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TeamNoteSummaryCounts &&
        other.major == major &&
        other.minor == minor &&
        other.other == this.other;
  }

  @override
  int get hashCode => Object.hash(major, minor, other);
}

/// Counts a team's incident notes into Major, Minor, and Other buckets.
TeamNoteSummaryCounts countTeamNotesByCategory(Iterable<IncidentNote> notes) {
  var major = 0;
  var minor = 0;
  var other = 0;

  for (final note in notes) {
    switch (note.severity.trim().toLowerCase()) {
      case 'major':
        major++;
        break;
      case 'minor':
        minor++;
        break;
      default:
        other++;
        break;
    }
  }

  return TeamNoteSummaryCounts(major: major, minor: minor, other: other);
}

/// Aggregated issue pill entry representing a severity + optional rule code and its occurrence count.
class TeamIssuePillEntry {
  final String severity;
  final String? ruleCode;
  final int count;

  const TeamIssuePillEntry({
    required this.severity,
    required this.ruleCode,
    required this.count,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TeamIssuePillEntry &&
        other.severity == severity &&
        other.ruleCode == ruleCode &&
        other.count == count;
  }

  @override
  int get hashCode => Object.hash(severity, ruleCode, count);
}

String _normalizeCleanRuleCode(String rawCode, GameRuleset? ruleset) {
  final matchedRule = ruleset?.findRule(rawCode);
  final candidate = matchedRule?.cleanCode ?? rawCode.replaceAll(_ruleBracketsRegex, '');
  return candidate.trim().toUpperCase();
}

/// Aggregates a team's incident notes into prioritized individual issue pills.
///
/// Priority order: Major -> Minor -> Inspection -> Disabled -> General.
/// Within each severity, entries with a rule code precede entries without one,
/// followed by descending count and ascending rule code.
List<TeamIssuePillEntry> aggregateTeamIssues(
  Iterable<IncidentNote> notes, {
  GameRuleset? ruleset,
}) {
  final Map<({String severity, String? ruleCode}), int> counts = {};

  for (final note in notes) {
    final rawSeverity = note.severity.trim().toLowerCase();
    final severity =
        teamListIssueSeverityOrder.contains(rawSeverity) ? rawSeverity : 'general';

    final List<String> noteRuleCodes = [];
    try {
      final decoded = jsonDecode(note.ruleCodesJson);
      if (decoded is List) {
        for (final item in decoded) {
          final rawCode = item.toString().trim();
          if (rawCode.isEmpty) continue;
          final cleanCode = _normalizeCleanRuleCode(rawCode, ruleset);
          if (cleanCode.isEmpty) continue;
          noteRuleCodes.add(cleanCode);
        }
      }
    } catch (_) {}

    if (noteRuleCodes.isEmpty) {
      final key = (severity: severity, ruleCode: null);
      counts[key] = (counts[key] ?? 0) + 1;
    } else {
      for (final code in noteRuleCodes) {
        final key = (severity: severity, ruleCode: code);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
  }

  final entries = counts.entries
      .map(
        (e) => TeamIssuePillEntry(
          severity: e.key.severity,
          ruleCode: e.key.ruleCode,
          count: e.value,
        ),
      )
      .toList()
    ..sort((a, b) {
      final sevDiff = teamListIssueSeverityOrder
          .indexOf(a.severity)
          .compareTo(teamListIssueSeverityOrder.indexOf(b.severity));
      if (sevDiff != 0) return sevDiff;
      if (a.ruleCode != null && b.ruleCode == null) return -1;
      if (a.ruleCode == null && b.ruleCode != null) return 1;
      final countDiff = b.count.compareTo(a.count);
      if (countDiff != 0) return countDiff;
      return (a.ruleCode ?? '').compareTo(b.ruleCode ?? '');
    });

  return entries;
}

class _Chunk {
  final bool isNumber;
  final BigInt numValue;
  final String textValue;

  _Chunk.number(this.numValue, this.textValue) : isNumber = true;
  _Chunk.text(this.textValue)
      : isNumber = false,
        numValue = BigInt.zero;
}

List<_Chunk> _splitIntoChunks(String str) {
  final List<_Chunk> chunks = [];
  final matches = _chunksRegex.allMatches(str);
  for (final m in matches) {
    final s = m.group(0)!;
    final b = BigInt.tryParse(s);
    if (b != null) {
      chunks.add(_Chunk.number(b, s));
    } else {
      chunks.add(_Chunk.text(s));
    }
  }
  return chunks;
}
