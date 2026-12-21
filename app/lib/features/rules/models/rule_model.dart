// Pre-compiled regular expression constant to avoid repeated regex compilation
// when stripping rule bracket formatting across rule lookups and UI lists.
final _bracketsRegex = RegExp(r'[<>]');

class RuleModel {
  final String code;
  final String title;
  final String description;
  final String group;
  final String? link;
  final String? qaQuery;

  const RuleModel({
    required this.code,
    required this.title,
    required this.description,
    required this.group,
    this.link,
    this.qaQuery,
  });

  /// Clean alphanumeric rule code without brackets, e.g. "SG1", "GG2", "G1".
  String get cleanCode => code.replaceAll(_bracketsRegex, '');

  /// Formatted code with angle brackets, e.g. `<SG1>`.
  String get formattedCode => code.startsWith('<') && code.endsWith('>') ? code : '<$code>';

  /// Quick Reference Guide summary of the rule.
  String get summary => title;

  /// User-facing display label with code and summary, e.g. `<SG1> Starting a Match`.
  String get displayLabel => '$formattedCode $title';
}

/// Fallback default "Most Common Rule Violations" codes used when a season
/// and program does not have a season-specific configuration.
const List<String> kFallbackDefaultCommonRuleCodes = [
  'SG1',
  'SG2',
  'GG2',
  'GG14',
  'G1',
  'S1',
  'R1',
  'T1',
];

class GameRuleset {
  final String gameTitle;
  final String season;
  final String program;
  final String version;
  final String manualUrl;
  final String qaUrl;
  final List<RuleModel> rules;
  final List<String> defaultCommonRuleCodes;

  const GameRuleset({
    required this.gameTitle,
    required this.season,
    required this.program,
    this.version = 'Version 2.2',
    required this.manualUrl,
    required this.qaUrl,
    required this.rules,
    this.defaultCommonRuleCodes = const [],
  });

  /// Return a copy of this ruleset with optional overrides.
  GameRuleset copyWith({
    List<String>? defaultCommonRuleCodes,
  }) {
    return GameRuleset(
      gameTitle: gameTitle,
      season: season,
      program: program,
      version: version,
      manualUrl: manualUrl,
      qaUrl: qaUrl,
      rules: rules,
      defaultCommonRuleCodes:
          defaultCommonRuleCodes ?? this.defaultCommonRuleCodes,
    );
  }

  /// Look up a rule by code (e.g. `<SG1>`, `SG1`, `sg1`, or `<GG2>`).
  RuleModel? findRule(String ruleCode) {
    final clean = ruleCode.replaceAll(_bracketsRegex, '').trim().toUpperCase();
    if (clean.isEmpty) return null;
    for (final r in rules) {
      if (r.cleanCode.toUpperCase() == clean) {
        return r;
      }
    }
    return null;
  }

  /// Get the Quick Reference summary for a given rule code string.
  String? getSummaryForCode(String ruleCode) {
    return findRule(ruleCode)?.summary;
  }
}
