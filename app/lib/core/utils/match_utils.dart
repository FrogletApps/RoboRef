import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../database/app_database.dart';
import '../l10n/l10n.dart';
import 'sku_utils.dart';
import 'team_utils.dart';

// Pre-compiled regular expression constants to optimize performance.
// Reusing compiled RegExp instances avoids repeated runtime compilation and memory allocations
// during frequent match list sorting operations (e.g. compareMatches executed in O(N log N)).
final _digitsRegex = RegExp(r'\d+');
final _practiceMatchRegex = RegExp(r'^(P\s*#?\d+|P\s*[-_]\s*\d+|P\s+\d+)');
final _roundOf16MatchRegex = RegExp(r'^(R\s*[-_]?\s*16|RO\s*[-_]?\s*16|R16)');
final _qfMatchRegex = RegExp(r'^(QF|Q-F|QTR)');
final _sfMatchRegex = RegExp(r'^(SF|S-F)');
final _finalsMatchRegex = RegExp(r'^(F\s*#?\d|F\s*[-_]\s*\d|F\s+\d)');
final _dashMatchRegex = RegExp(r'^\s*#?\s*\d+\s*-\s*\d+\s*$');
final _qualMatchRegex = RegExp(r'^(Q\s*#?\d+|Q\s*[-_]\s*\d+|Q\s+\d+)');
final _singleNumMatchRegex = RegExp(r'^\s*#?\s*\d+\s*$');

final _fShortMatchRegex = RegExp(r'^(F\s*#?\d|F\s*[-_]\s*\d|F\s+\d+)');

final _pCodeMatchRegex = RegExp(r'^P\s*#?\d+');
final _fCodeMatchRegex = RegExp(r'^F\s*#?\d+');

final _roundOrderPracticeRegex = RegExp(r'^(P\s*#?\s*|P\s*[-_]\s*|P\d|PRAC)');
final _roundOrderR16Regex = RegExp(r'^(R\s*[-_]?\s*16|RO\s*[-_]?\s*16|R16)');
final _roundOrderQfRegex = RegExp(r'^(QF|Q-F|QTR)');
final _roundOrderSfRegex = RegExp(r'^(SF|S-F)');
final _roundOrderFinalsRegex = RegExp(r'^(F\s*#?\s*|F\s*[-_]\s*|F\d)');
final _roundOrderMultiPartFinalsRegex = RegExp(r'^(MATCH\s*#?\s*|M\s*#?\s*|#\s*)?\d+\s*[-]\s*\d+$');
final _roundOrderQualRegex = RegExp(r'^(Q\s*#?\s*|Q\s*[-_]\s*|Q\d)');
final _roundOrderSingleNumRegex = RegExp(r'^(MATCH\s*#?\s*|M\s*#?\s*|#\s*)?\d+$');

final _chunksRegex = RegExp(r'(\d+|\D+)');

const String oldScheduleSuffix = ' (Old schedule)';
final _oldScheduleRegex = RegExp(r'\s*\(old schedule\)\s*$', caseSensitive: false);

/// Returns true if [matchName] is marked as belonging to an older match schedule.
bool isOldScheduleMatch(String? matchName) {
  if (matchName == null || matchName.isEmpty) return false;
  return _oldScheduleRegex.hasMatch(matchName.trim());
}

/// Removes any trailing "(Old schedule)" suffix from [matchName].
String stripOldScheduleSuffix(String? matchName) {
  if (matchName == null || matchName.isEmpty) return '';
  return matchName.trim().replaceAll(_oldScheduleRegex, '').trim();
}

/// Marks [matchName] with the "(Old schedule)" suffix if not already present.
String markMatchAsOldSchedule(String matchName) {
  final base = stripOldScheduleSuffix(matchName);
  if (base.isEmpty) return matchName;
  return '$base$oldScheduleSuffix';
}

/// Normalizes and standardizes match names across V5 and VEX IQ programs.
/// Converts RobotEvents and Tournament Manager variations (e.g. "Teamwork 1",
/// "Qual #1", "Teamwork Finals 1-1", "Match 1", "1-1") into consistent standard labels:
/// - Practice: "Practice 1"
/// - Qualification: "Qualification 1"
/// - Round of 16: "R16 1-1"
/// - Quarterfinals: "QF 1-1"
/// - Semifinals: "SF 1-1"
/// - Finals: "Finals 1-1" (or "Finals 1")
String normalizeMatchName(String? rawName, {int? round, int? instance, int? matchnum}) {
  if (rawName != null && isOldScheduleMatch(rawName)) {
    final baseNormalized = normalizeMatchName(
      stripOldScheduleSuffix(rawName),
      round: round,
      instance: instance,
      matchnum: matchnum,
    );
    return baseNormalized.isEmpty ? '' : '$baseNormalized$oldScheduleSuffix';
  }

  if (rawName == null || rawName.trim().isEmpty) {
    if (round != null) {
      final inst = instance ?? 1;
      final num = matchnum ?? 1;
      switch (round) {
        case 1:
          return 'Practice $num';
        case 2:
          return 'Qualification $num';
        case 3:
          return 'QF $inst-$num';
        case 4:
          return 'SF $inst-$num';
        case 5:
        case 6:
          return 'Finals $inst-$num';
        case 7:
          return 'Finals $num';
        case 8:
          return 'RR $inst-$num';
      }
    }
    return '';
  }

  final trimmed = rawName.trim();
  final upper = trimmed.toUpperCase();

  // If explicit round info is provided from RobotEvents API
  if (round != null) {
    final inst = instance ?? 1;
    final numMatch = _digitsRegex.firstMatch(trimmed);
    final num = matchnum ??
        (numMatch != null ? int.parse(numMatch.group(0)!) : 1);
    switch (round) {
      case 1:
        return 'Practice $num';
      case 2:
        return 'Qualification $num';
      case 3:
        return 'QF $inst-$num';
      case 4:
        return 'SF $inst-$num';
      case 5:
        return 'Finals $inst-$num';
      case 6:
        if (upper.contains('FINAL') || upper.contains('TEAMWORK')) {
          return 'Finals $inst-$num';
        }
        return 'R16 $inst-$num';
      case 7:
        return 'Finals $num';
      case 8:
        return 'RR $inst-$num';
    }
  }

  final numbers = _digitsRegex
      .allMatches(trimmed)
      .map((m) => int.tryParse(m.group(0)!) ?? 0)
      .toList();

  // 1. Practice matches
  if (upper.contains('PRACTICE') ||
      upper.contains('PRAC') ||
      _practiceMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'Practice $num';
  }

  // 2. Round of 16
  if (upper.contains('ROUND OF 16') ||
      upper.contains('ROUND OF SIXTEEN') ||
      _roundOf16MatchRegex.hasMatch(upper)) {
    if (numbers.length >= 3) {
      return 'R16 ${numbers[1]}-${numbers[2]}';
    } else if (numbers.length == 2) {
      return 'R16 1-${numbers[1]}';
    }
    return 'R16 1-1';
  }

  // 3. Quarterfinals
  if (upper.contains('QUARTER') || _qfMatchRegex.hasMatch(upper)) {
    if (numbers.length >= 2) {
      return 'QF ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'QF 1-${numbers[0]}';
    }
    return 'QF 1-1';
  }

  // 4. Semifinals
  if (upper.contains('SEMI') || _sfMatchRegex.hasMatch(upper)) {
    if (numbers.length >= 2) {
      return 'SF ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'SF 1-${numbers[0]}';
    }
    return 'SF 1-1';
  }

  // 5. Finals (including "Teamwork Finals 1-1", "Finals 1-1", "Final 1-1", "F 1-1", "1-1", "Match 1-1")
  if (upper.contains('FINAL') ||
      _finalsMatchRegex.hasMatch(upper) ||
      (numbers.length >= 2 &&
          (upper.startsWith('TEAMWORK') ||
              upper.startsWith('MATCH') ||
              _dashMatchRegex.hasMatch(upper)))) {
    if (numbers.length >= 2) {
      return 'Finals ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'Finals ${numbers[0]}';
    }
    return 'Finals 1-1';
  }

  // 6. Qualification (including "Teamwork 1", "Teamwork #1", "Match 1", "Qual #1", "Qualification 1", "Q1", "Q 1")
  if (upper.contains('QUAL') ||
      upper.contains('TEAMWORK') ||
      upper.startsWith('MATCH') ||
      _qualMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'Qualification $num';
  }

  // 7. Standalone single number "1", "2", "#1" -> Qualification
  if (_singleNumMatchRegex.hasMatch(trimmed) && numbers.length == 1) {
    return 'Qualification ${numbers.first}';
  }

  return trimmed;
}

/// Formats a match name into standard abbreviated competition display format:
/// - Qualification: "Q 1", "Q 12"
/// - Finals: "F 1-1", "F 1-2" (or "F 1")
/// - Practice: "P 1", "P 10"
/// - Round of 16: "R16 1-1"
/// - Quarterfinals: "QF 1-1"
/// - Semifinals: "SF 1-1"
/// - Round Robin: "RR 1-1"
String formatMatchShortName(String? matchName) {
  if (matchName == null || matchName.trim().isEmpty) return '';
  if (isOldScheduleMatch(matchName)) {
    final baseShort = formatMatchShortName(stripOldScheduleSuffix(matchName));
    return baseShort.isEmpty ? '' : '$baseShort$oldScheduleSuffix';
  }
  final trimmed = matchName.trim();
  final upper = trimmed.toUpperCase();

  final numbers = _digitsRegex
      .allMatches(trimmed)
      .map((m) => int.tryParse(m.group(0)!) ?? 0)
      .toList();

  // 1. Practice
  if (upper.startsWith('PRACTICE') ||
      upper.startsWith('PRAC') ||
      _practiceMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'P $num';
  }

  // 2. Round of 16
  if (upper.startsWith('R16') ||
      upper.startsWith('RO16') ||
      upper.contains('ROUND OF 16') ||
      upper.contains('ROUND OF SIXTEEN')) {
    if (numbers.length >= 3) {
      return 'R16 ${numbers[1]}-${numbers[2]}';
    } else if (numbers.length == 2) {
      return 'R16 1-${numbers[1]}';
    }
    return 'R16 1-1';
  }

  // 3. Quarterfinals
  if (upper.startsWith('QF') || upper.startsWith('QTR') || upper.contains('QUARTER')) {
    if (numbers.length >= 2) {
      return 'QF ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'QF 1-${numbers[0]}';
    }
    return 'QF 1-1';
  }

  // 4. Semifinals
  if (upper.startsWith('SF') || upper.contains('SEMI')) {
    if (numbers.length >= 2) {
      return 'SF ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'SF 1-${numbers[0]}';
    }
    return 'SF 1-1';
  }

  // 5. Finals (including "Teamwork Finals 1-1", "Finals 1-1", "Final 1-1", "F 1-1", "1-1", "Match 1-1")
  if (upper.startsWith('FINAL') ||
      _fShortMatchRegex.hasMatch(upper) ||
      (numbers.length >= 2 &&
          (upper.startsWith('TEAMWORK') ||
              upper.startsWith('MATCH') ||
              _dashMatchRegex.hasMatch(upper)))) {
    if (numbers.length >= 2) {
      return 'F ${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'F ${numbers[0]}';
    }
    return 'F 1-1';
  }

  // 6. Qualification (including "Teamwork 1", "Teamwork #1", "Match 1", "Qual #1", "Qualification 1", "Q1", "Q 1")
  if (upper.startsWith('QUAL') ||
      upper.startsWith('TEAMWORK') ||
      upper.startsWith('MATCH') ||
      _qualMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'Q $num';
  }

  // 7. Standalone single number "1", "#1" -> Q 1
  if (_singleNumMatchRegex.hasMatch(trimmed) && numbers.length == 1) {
    return 'Q ${numbers.first}';
  }

  return trimmed;
}

/// Returns a compact short code for a match name (e.g. "Qualification 12" -> "Q12", "Finals 1-1" -> "F1-1")
String getMatchShortCode(String? matchName) {
  if (matchName == null || matchName.trim().isEmpty) return '';
  if (isOldScheduleMatch(matchName)) {
    final baseCode = getMatchShortCode(stripOldScheduleSuffix(matchName));
    return baseCode.isEmpty ? '' : '$baseCode$oldScheduleSuffix';
  }
  final trimmed = matchName.trim();
  final upper = trimmed.toUpperCase();

  final numbers = _digitsRegex
      .allMatches(trimmed)
      .map((m) => int.tryParse(m.group(0)!) ?? 0)
      .toList();

  if (upper.startsWith('QUAL') ||
      upper.startsWith('TEAMWORK') ||
      _qualMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'Q$num';
  }

  if (upper.startsWith('PRACTICE') || upper.startsWith('PRAC') || _pCodeMatchRegex.hasMatch(upper)) {
    final num = numbers.isNotEmpty ? numbers.first : 1;
    return 'P$num';
  }

  if (upper.startsWith('FINAL') || _fCodeMatchRegex.hasMatch(upper)) {
    if (numbers.length >= 2) {
      return 'F${numbers[0]}-${numbers[1]}';
    } else if (numbers.length == 1) {
      return 'F${numbers[0]}';
    }
    return 'F1-1';
  }

  if (upper.startsWith('R16') || upper.contains('ROUND OF 16')) {
    if (numbers.length >= 3) {
      return 'R16 ${numbers[1]}-${numbers[2]}';
    } else if (numbers.length == 2) {
      return 'R16 1-${numbers[1]}';
    }
    return 'R16 1-1';
  }

  if (upper.startsWith('QF') || upper.contains('QUARTER')) {
    if (numbers.length >= 2) {
      return 'QF ${numbers[0]}-${numbers[1]}';
    }
    return 'QF 1-1';
  }

  if (upper.startsWith('SF') || upper.contains('SEMI')) {
    if (numbers.length >= 2) {
      return 'SF ${numbers[0]}-${numbers[1]}';
    }
    return 'SF 1-1';
  }

  return trimmed;
}

/// Represents the parsed and formatted date and time parts for a match schedule.
class MatchScheduledDateTime {
  final String? date;
  final String? time;

  const MatchScheduledDateTime({this.date, this.time});
}

/// Formats a match's scheduled time string into separate localized date and time strings.
///
/// Converts UTC and offset timestamps to the user's local timezone.
/// Formats date and time according to the user's native locale and 12/24-hour preference.
MatchScheduledDateTime formatMatchScheduleDateTime(
  String? scheduledTimeStr, {
  BuildContext? context,
  String? locale,
  bool? use24HourFormat,
}) {
  if (scheduledTimeStr == null || scheduledTimeStr.trim().isEmpty) {
    return const MatchScheduledDateTime();
  }

  final trimmed = scheduledTimeStr.trim();
  final targetLocale = (locale != null && locale.isNotEmpty && locale != 'en')
      ? locale
      : getUserLocale(context);

  final is24Hour = use24HourFormat ??
      (context != null ? MediaQuery.maybeAlwaysUse24HourFormatOf(context) : null);

  MatchScheduledDateTime formatLocal(DateTime localDt) {
    String formattedDate;
    try {
      formattedDate = DateFormat.MMMd(targetLocale).format(localDt);
    } catch (_) {
      try {
        formattedDate = DateFormat.MMMd().format(localDt);
      } catch (_) {
        formattedDate = '${localDt.day} ${_monthName(localDt.month)}';
      }
    }

    String formattedTime;
    try {
      final timeFormatter = is24Hour == true
          ? DateFormat.Hm(targetLocale)
          : (is24Hour == false
              ? DateFormat.jm(targetLocale)
              : DateFormat.jm(targetLocale));
      formattedTime = timeFormatter.format(localDt);
    } catch (_) {
      try {
        formattedTime = DateFormat.jm().format(localDt);
      } catch (_) {
        final hour = localDt.hour;
        final minute = localDt.minute.toString().padLeft(2, '0');
        formattedTime = '$hour:$minute';
      }
    }

    return MatchScheduledDateTime(date: formattedDate, time: formattedTime);
  }

  // 1. Standard ISO-8601 or DateTime.tryParse (converts UTC / offset to local timezone)
  final parsed = DateTime.tryParse(trimmed);
  if (parsed != null) {
    return formatLocal(parsed.toLocal());
  }

  // 2. Common full date-time patterns
  final customDatePatterns = [
    'yyyy-MM-dd HH:mm:ss',
    'yyyy-MM-dd HH:mm',
    'yyyy-MM-ddTHH:mm:ss',
    'MM/dd/yyyy hh:mm:ss a',
    'MM/dd/yyyy hh:mm a',
    'MM/dd/yyyy HH:mm',
    'dd/MM/yyyy HH:mm',
    'dd/MM/yyyy hh:mm a',
    'yyyy/MM/dd HH:mm',
  ];

  for (final pattern in customDatePatterns) {
    try {
      final dt = DateFormat(pattern).parseLoose(trimmed);
      return formatLocal(dt.toLocal());
    } catch (_) {}
  }

  // 3. Time-only patterns (e.g. '09:00 AM', '14:30', '9:15')
  final timePatterns = [
    'hh:mm:ss a',
    'h:mm:ss a',
    'hh:mm a',
    'h:mm a',
    'HH:mm:ss',
    'HH:mm',
    'H:mm',
  ];

  for (final pattern in timePatterns) {
    try {
      final dt = DateFormat(pattern).parseLoose(trimmed);
      String formattedTime;
      try {
        final timeFormatter = is24Hour == true
            ? DateFormat.Hm(targetLocale)
            : (is24Hour == false
                ? DateFormat.jm(targetLocale)
                : DateFormat.jm(targetLocale));
        formattedTime = timeFormatter.format(dt);
      } catch (_) {
        formattedTime = DateFormat.jm().format(dt);
      }
      return MatchScheduledDateTime(date: null, time: formattedTime);
    } catch (_) {}
  }

  // Fallback: return raw string as time
  return MatchScheduledDateTime(date: null, time: trimmed);
}

String _monthName(int month) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (month >= 1 && month <= 12) return months[month - 1];
  return '';
}

/// Round order definition for chronological tournament progression:
/// 1. Practice
/// 2. Qualification
/// 3. Round of 16
/// 4. Quarterfinals
/// 5. Semifinals
/// 6. Finals
/// 7. Round Robin / Top N
/// 99. Other / Unknown
int getMatchRoundOrder(String? matchName) {
  if (matchName == null || matchName.trim().isEmpty) return 99;
  final stripped = stripOldScheduleSuffix(matchName);
  if (stripped.isEmpty) return 99;
  final upper = stripped.toUpperCase();

  // 1. Practice matches:
  // e.g. "Practice 1", "Practice #1", "Prac 1", "P 1", "P1", "P-1", "P_1", "P#1"
  if (_roundOrderPracticeRegex.hasMatch(upper) ||
      upper.contains('PRACTICE') ||
      upper.contains('PRAC')) {
    return 1;
  }

  // 2. Round of 16:
  // e.g. "Round of 16 1-1", "RO16 1-1", "R16 1-1", "R16-1", "R16 #1"
  if (upper.contains('ROUND OF 16') ||
      upper.contains('ROUND OF SIXTEEN') ||
      _roundOrderR16Regex.hasMatch(upper)) {
    return 3;
  }

  // 3. Quarterfinals:
  // e.g. "Quarterfinal 1-1", "Quarterfinals 1-1", "Quarter-final 1-1", "QF 1-1", "QF1-1", "QTR 1"
  if (upper.contains('QUARTER') ||
      _roundOrderQfRegex.hasMatch(upper)) {
    return 4;
  }

  // 4. Semifinals:
  // e.g. "Semifinal 1-1", "Semifinals 1-1", "Semi-final 1-1", "SF 1-1", "SF1-1", "SF 1"
  if (upper.contains('SEMI') ||
      _roundOrderSfRegex.hasMatch(upper)) {
    return 5;
  }

  // 6. Finals (VEX IQ Finals 1-1 onwards, V5RC Finals 1-1, Finals 1, F 1-1, 1-1, etc.):
  // e.g. "Final 1-1", "Finals 1-1", "Finals 1", "F 1-1", "F1-1", "F1", "F 1", "F#1", "1-1", "1-2", "#1-1"
  if (_roundOrderFinalsRegex.hasMatch(upper) ||
      upper.contains('FINAL') ||
      _roundOrderMultiPartFinalsRegex.hasMatch(upper)) {
    return 6;
  }

  // 5. Qualification matches:
  // e.g. "Qualification 1", "Qualifier 1", "Quals 1", "Qual 1", "Q 1", "Q1", "Q-1", "Q#1", "Teamwork 1", "Match 1"
  if (_roundOrderQualRegex.hasMatch(upper) ||
      upper.contains('QUAL') ||
      upper.contains('TEAMWORK') ||
      _roundOrderSingleNumRegex.hasMatch(upper)) {
    return 2;
  }

  // 7. Top N / Round Robin:
  if (upper.contains('ROUND ROBIN') ||
      upper.contains('ROUND-ROBIN') ||
      upper.startsWith('RR') ||
      upper.contains('TOP ')) {
    return 7;
  }

  return 99;
}

/// Broad match categories used for filtering the match schedule.
enum MatchRoundType { practice, qualification, finals }

/// Returns the broad [MatchRoundType] for [matchName], or null if unknown.
/// Elimination rounds (Round of 16, Quarterfinals, Semifinals, Finals and
/// Round Robin / Top N) are all grouped under [MatchRoundType.finals].
MatchRoundType? getMatchRoundType(String? matchName) {
  final order = getMatchRoundOrder(matchName);
  if (order == 1) return MatchRoundType.practice;
  if (order == 2) return MatchRoundType.qualification;
  if (order >= 3 && order <= 7) return MatchRoundType.finals;
  return null;
}

/// Compares two match names chronologically:
/// - Rounds: Practice -> Qualification -> Round of 16 -> Quarterfinals -> Semifinals -> Finals
/// - Within the same round: Natural numeric comparison (e.g. Q1 < Q2 < Q9 < Q10 < Q99)
/// - Multi-part match numbers: (e.g. QF 1-1 < QF 1-2 < QF 2-1 < QF 10-1)
int compareMatchNames(String? a, String? b) {
  if (a == null && b == null) return 0;
  if (a == null || a.trim().isEmpty) return 1;
  if (b == null || b.trim().isEmpty) return -1;

  final strA = a.trim();
  final strB = b.trim();
  if (strA == strB) return 0;

  final isOldA = isOldScheduleMatch(strA);
  final isOldB = isOldScheduleMatch(strB);
  final baseA = stripOldScheduleSuffix(strA);
  final baseB = stripOldScheduleSuffix(strB);

  final roundA = getMatchRoundOrder(baseA);
  final roundB = getMatchRoundOrder(baseB);

  if (roundA != roundB) {
    return roundA.compareTo(roundB);
  }

  // Same round: compare sequence of extracted numbers
  final numsA = _extractMatchNumbers(baseA);
  final numsB = _extractMatchNumbers(baseB);

  final minLen = numsA.length < numsB.length ? numsA.length : numsB.length;
  for (int i = 0; i < minLen; i++) {
    final diff = numsA[i].compareTo(numsB[i]);
    if (diff != 0) return diff;
  }

  if (numsA.length != numsB.length) {
    return numsA.length.compareTo(numsB.length);
  }

  if (roundA == 99) {
    final baseDiff = _naturalCompareStrings(baseA, baseB);
    if (baseDiff != 0) return baseDiff;
  }

  if (isOldA != isOldB) {
    return isOldA ? -1 : 1;
  }

  // Fallback natural string comparison
  return _naturalCompareStrings(strA, strB);
}

/// Compares two Drift [Matche] entities by:
/// 1. Division ID
/// 2. Chronological match name order
/// 3. Scheduled time / matchId (if tied)
int compareMatches(Matche a, Matche b) {
  if (a.divisionId != b.divisionId) {
    return a.divisionId.compareTo(b.divisionId);
  }

  final nameCompare = compareMatchNames(a.name, b.name);
  if (nameCompare != 0) return nameCompare;

  if (a.scheduledTime != null && b.scheduledTime != null) {
    final timeCompare = a.scheduledTime!.compareTo(b.scheduledTime!);
    if (timeCompare != 0) return timeCompare;
  } else if (a.scheduledTime != null) {
    return -1;
  } else if (b.scheduledTime != null) {
    return 1;
  }

  return a.matchId.compareTo(b.matchId);
}

List<int> _extractMatchNumbers(String name) {
  return _digitsRegex
      .allMatches(name)
      .map((m) => int.tryParse(m.group(0)!) ?? 0)
      .toList();
}

int _naturalCompareStrings(String a, String b) {
  final chunksA = _splitChunks(a);
  final chunksB = _splitChunks(b);

  final minLen = chunksA.length < chunksB.length ? chunksA.length : chunksB.length;
  for (int i = 0; i < minLen; i++) {
    final chunkA = chunksA[i];
    final chunkB = chunksB[i];

    if (chunkA.isNumber && chunkB.isNumber) {
      final numDiff = chunkA.numValue.compareTo(chunkB.numValue);
      if (numDiff != 0) return numDiff;
    } else if (chunkA.isNumber && !chunkB.isNumber) {
      return -1;
    } else if (!chunkA.isNumber && chunkB.isNumber) {
      return 1;
    } else {
      final textDiff = chunkA.textValue.toUpperCase().compareTo(chunkB.textValue.toUpperCase());
      if (textDiff != 0) return textDiff;
      final exact = chunkA.textValue.compareTo(chunkB.textValue);
      if (exact != 0) return exact;
    }
  }

  if (chunksA.length != chunksB.length) {
    return chunksA.length.compareTo(chunksB.length);
  }

  return a.compareTo(b);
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

List<_Chunk> _splitChunks(String str) {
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

/// Localizes a canonical match name (from [normalizeMatchName]) for UI display,
/// while preserving canonical English names in database storage and sorting.
String localizeMatchName(BuildContext context, String rawMatchName) {
  final isOld = isOldScheduleMatch(rawMatchName);
  final baseRaw = stripOldScheduleSuffix(rawMatchName);
  final normalized = normalizeMatchName(baseRaw);
  if (normalized.isEmpty) return '';
  final l10n = context.l10n;

  String localized = normalized;
  if (normalized.startsWith('Practice ')) {
    final num = int.tryParse(normalized.substring('Practice '.length).trim());
    if (num != null) localized = l10n.matchNamePractice(num);
  } else if (normalized.startsWith('Qualification ')) {
    final num = int.tryParse(normalized.substring('Qualification '.length).trim());
    if (num != null) localized = l10n.matchNameQualification(num);
  } else if (normalized.startsWith('Finals ')) {
    final rest = normalized.substring('Finals '.length).trim();
    final parts = rest.split('-');
    if (parts.length == 2) {
      final inst = int.tryParse(parts[0]);
      final num = int.tryParse(parts[1]);
      if (inst != null && num != null) {
        localized = l10n.matchNameFinalsInstance(inst, num);
      }
    } else {
      final num = int.tryParse(rest);
      if (num != null) localized = l10n.matchNameFinals(num);
    }
  }
  return isOld ? l10n.matchScheduleOldSchedule(localized) : localized;
}

/// Safely decodes a match alliance JSON array into trimmed, naturally sorted team numbers.
List<String> parseMatchTeams(String teamsJson) {
  try {
    final decoded = jsonDecode(teamsJson);
    if (decoded is List) {
      return decoded
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList()
        ..sort(compareTeamNumbers);
    }
  } catch (_) {}
  return const [];
}

/// Returns true if [teamNumber] appears as an exact (case-insensitive, trimmed)
/// entry on either alliance of [match].
bool matchIncludesTeam(Matche match, String teamNumber) {
  final target = teamNumber.trim().toUpperCase();
  if (target.isEmpty) return false;

  final redTeams = parseMatchTeams(match.redTeamsJson);
  if (redTeams.any((t) => t.toUpperCase() == target)) {
    return true;
  }

  final blueTeams = parseMatchTeams(match.blueTeamsJson);
  return blueTeams.any((t) => t.toUpperCase() == target);
}

/// Returns all matches containing [teamNumber], sorted chronologically via [compareMatches].
List<Matche> filterMatchesForTeam(Iterable<Matche> matches, String teamNumber) {
  return matches.where((m) => matchIncludesTeam(m, teamNumber)).toList()
    ..sort(compareMatches);
}

final _whitespaceRegex = RegExp(r'\s+');

/// Returns true if [a] and [b] refer to the same match across raw, compact,
/// normalized, short-name, and short-code formats, enforcing old-schedule parity.
bool matchNamesEquivalent(String? a, String? b) {
  final first = a?.trim() ?? '';
  final second = b?.trim() ?? '';
  if (first.isEmpty || second.isEmpty) return false;

  if (isOldScheduleMatch(first) != isOldScheduleMatch(second)) {
    return false;
  }

  final firstBase = stripOldScheduleSuffix(first);
  final secondBase = stripOldScheduleSuffix(second);
  if (firstBase.isEmpty || secondBase.isEmpty) return false;

  final firstUpper = firstBase.toUpperCase();
  final secondUpper = secondBase.toUpperCase();
  if (firstUpper == secondUpper) return true;

  final firstCompact = firstUpper.replaceAll(_whitespaceRegex, '');
  final secondCompact = secondUpper.replaceAll(_whitespaceRegex, '');
  if (firstCompact == secondCompact) return true;

  final firstNormalized = normalizeMatchName(firstBase).trim().toUpperCase();
  final secondNormalized = normalizeMatchName(secondBase).trim().toUpperCase();
  if (firstNormalized.isNotEmpty && firstNormalized == secondNormalized) {
    return true;
  }

  final firstShort = formatMatchShortName(firstBase).trim().toUpperCase();
  final secondShort = formatMatchShortName(secondBase).trim().toUpperCase();
  if (firstShort.isNotEmpty && firstShort == secondShort) {
    return true;
  }

  final firstCode = getMatchShortCode(firstBase).trim().toUpperCase().replaceAll(_whitespaceRegex, '');
  final secondCode = getMatchShortCode(secondBase).trim().toUpperCase().replaceAll(_whitespaceRegex, '');
  if (firstCode.isNotEmpty && firstCode == secondCode) {
    return true;
  }

  return false;
}

/// Returns true if [match] matches [matchQuery] by raw name, compact name,
/// normalized name, short name, or short code, enforcing old-schedule parity.
///
/// Intentionally does not compare against [Matche.matchId] so numeric API IDs
/// cannot collide with user-entered match numbers (e.g. typing "1").
bool matchesMatchQuery(Matche match, String matchQuery) {
  return matchNamesEquivalent(match.name, matchQuery);
}

/// Returns all matches matching [matchQuery], sorted chronologically via [compareMatches].
List<Matche> findMatchingMatches(Iterable<Matche> matches, String matchQuery) {
  return matches.where((m) => matchesMatchQuery(m, matchQuery)).toList()
    ..sort(compareMatches);
}

/// Collects all unique (case-insensitive) team numbers assigned to [matches],
/// preserving red-then-blue alliance order for each match.
List<String> collectAssignedTeamsForMatches(Iterable<Matche> matches) {
  final seen = <String>{};
  final result = <String>[];
  for (final match in matches) {
    final teams = [
      ...parseMatchTeams(match.redTeamsJson),
      ...parseMatchTeams(match.blueTeamsJson),
    ];
    for (final team in teams) {
      if (seen.add(team.toUpperCase())) {
        result.add(team);
      }
    }
  }
  return result;
}

/// Result of checking whether a team played in a selected match.
class TeamMatchValidationResult {
  final bool isMismatch;
  final List<Matche> matchedMatches;
  final List<String> assignedTeams;

  const TeamMatchValidationResult({
    required this.isMismatch,
    this.matchedMatches = const [],
    this.assignedTeams = const [],
  });
}

/// Checks whether [teamNumber] played in the match identified by [matchId].
///
/// Returns `isMismatch: false` when no team or match is provided, no match in
/// [matches] matches [matchId], [teamNumber] is in any matching match (e.g.
/// multi-division events sharing a match name), or any matching match has no
/// teams assigned yet.
TeamMatchValidationResult validateTeamInMatch({
  required Iterable<Matche> matches,
  required String teamNumber,
  required String? matchId,
}) {
  final cleanTeam = teamNumber.trim();
  final cleanMatch = matchId?.trim() ?? '';
  if (cleanTeam.isEmpty || cleanMatch.isEmpty) {
    return const TeamMatchValidationResult(isMismatch: false);
  }

  final matched = findMatchingMatches(matches, cleanMatch);
  if (matched.isEmpty) {
    return const TeamMatchValidationResult(isMismatch: false);
  }

  final assignedTeams = collectAssignedTeamsForMatches(matched);
  if (matched.any((m) => matchIncludesTeam(m, cleanTeam))) {
    return TeamMatchValidationResult(
      isMismatch: false,
      matchedMatches: matched,
      assignedTeams: assignedTeams,
    );
  }

  if (matched.any(
    (m) => parseMatchTeams(m.redTeamsJson).isEmpty && parseMatchTeams(m.blueTeamsJson).isEmpty,
  )) {
    return TeamMatchValidationResult(
      isMismatch: false,
      matchedMatches: matched,
      assignedTeams: assignedTeams,
    );
  }

  return TeamMatchValidationResult(
    isMismatch: true,
    matchedMatches: matched,
    assignedTeams: assignedTeams,
  );
}


