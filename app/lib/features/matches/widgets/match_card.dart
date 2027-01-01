import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../database/app_database.dart';

/// Builds a concise screen-reader summary for a match card.
String buildMatchCardSemanticsLabel(
  BuildContext context, {
  required String headerText,
  String? field,
  String? date,
  String? time,
  required List<String> redTeams,
  required List<String> blueTeams,
}) {
  final l10n = context.l10n;
  final title = headerText.toLowerCase().startsWith('match ')
      ? headerText
      : l10n.matchScheduleCardSemanticsTitle(headerText);
  final headerParts = <String>[
    title,
    if (field != null && field.trim().isNotEmpty) field.trim(),
    if (date != null && date.trim().isNotEmpty) date.trim(),
    if (time != null && time.trim().isNotEmpty) time.trim(),
  ];
  final sentences = <String>['${headerParts.join(', ')}.'];
  if (blueTeams.isEmpty && redTeams.isNotEmpty) {
    sentences.add(
      l10n.matchScheduleCardSemanticsSingleAlliance(redTeams.join(', ')),
    );
  } else {
    if (redTeams.isNotEmpty) {
      sentences.add(
        l10n.matchScheduleCardSemanticsRedAlliance(redTeams.join(', ')),
      );
    }
    if (blueTeams.isNotEmpty) {
      sentences.add(
        l10n.matchScheduleCardSemanticsBlueAlliance(blueTeams.join(', ')),
      );
    }
  }
  sentences.add(l10n.matchScheduleCardSemanticsHint);
  return sentences.join(' ');
}

/// Shared alliance label badge used by [MatchCard] and match details sheets.
Widget buildMatchAllianceLabel(
  String text,
  Color color, {
  Color? textColor,
  double? width = 44,
}) {
  return Container(
    constraints: width != null ? BoxConstraints(minWidth: width) : null,
    padding: const EdgeInsets.symmetric(
      horizontal: 6,
      vertical: 3,
    ),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      border: Border.all(color: color.withValues(alpha: 0.3)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Center(
      widthFactor: 1.0,
      child: Text(
        text,
        style: TextStyle(
          color: textColor ?? color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}

/// Shared team number pill used by [MatchCard] and match details sheets.
///
/// When [isHighlighted] is true, adds a high-contrast outer border and subtle
/// shadow while preserving the alliance background color, white text contrast,
/// and outer pill dimensions.
Widget buildMatchTeamPill(
  BuildContext context,
  String teamNumber,
  Color color, {
  bool isHighlighted = false,
}) {
  const pillStyle = TextStyle(
    fontWeight: FontWeight.bold,
    color: Colors.white,
    fontSize: 13,
  );
  final effectiveStyle = DefaultTextStyle.of(context).style.merge(pillStyle);
  final painter = TextPainter(
    text: TextSpan(text: '88888W', style: effectiveStyle),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final minWidth = painter.width.ceilToDouble() + 16.0;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return Container(
    key: isHighlighted ? ValueKey('highlighted_team_pill_$teamNumber') : null,
    constraints: BoxConstraints(minWidth: minWidth),
    padding: isHighlighted
        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 1)
        : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
      border: isHighlighted
          ? Border.all(
              color: isDark ? Colors.white : Colors.black87,
              width: 2,
            )
          : null,
      boxShadow: isHighlighted
          ? [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ]
          : null,
    ),
    child: Center(
      widthFactor: 1.0,
      child: Text(
        teamNumber,
        textAlign: TextAlign.center,
        maxLines: 1,
        style: pillStyle,
      ),
    ),
  );
}

/// Card widget displaying a single tournament match, its alliances/teams,
/// field assignment, and scheduled date/time.
class MatchCard extends StatelessWidget {
  final Matche match;
  final VoidCallback onTap;
  final String? highlightedTeamNumber;
  final bool isSelected;

  const MatchCard({
    super.key,
    required this.match,
    required this.onTap,
    this.highlightedTeamNumber,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final redTeams = parseMatchTeams(match.redTeamsJson);
    final blueTeams = parseMatchTeams(match.blueTeamsJson);
    final highlightedUpper = highlightedTeamNumber?.trim().toUpperCase();

    final scheduleInfo = formatMatchScheduleDateTime(
      match.scheduledTime,
      context: context,
    );
    final isOldSchedule = isOldScheduleMatch(match.name);
    final baseShortName = formatMatchShortName(stripOldScheduleSuffix(match.name));
    final headerText = isOldSchedule
        ? context.l10n.matchScheduleOldSchedule(baseShortName)
        : baseShortName;

    final matchSemanticsLabel = buildMatchCardSemanticsLabel(
      context,
      headerText: headerText,
      field: match.field,
      date: scheduleInfo.date,
      time: scheduleInfo.time,
      redTeams: redTeams,
      blueTeams: blueTeams,
    );

    final hasDate = scheduleInfo.date != null && scheduleInfo.date!.isNotEmpty;
    final hasTime = scheduleInfo.time != null && scheduleInfo.time!.isNotEmpty;
    final textScale = MediaQuery.textScalerOf(context).scale(11.0) / 11.0;
    final stackDateTime = textScale >= 1.5;

    bool isTeamHighlighted(String team) =>
        highlightedUpper != null &&
        highlightedUpper.isNotEmpty &&
        team.trim().toUpperCase() == highlightedUpper;

    return Card(
      color: isSelected ? masterDetailSelectedCardColor(context) : null,
      shape: isSelected ? masterDetailSelectedCardShape(context) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Semantics(
          button: true,
          selected: isSelected ? true : null,
          label: matchSemanticsLabel,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left side: Match number and Teams / Alliances
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headerText,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isOldSchedule ? colorScheme.onSurfaceVariant : null,
                          ),
                        ),
                        if (redTeams.isNotEmpty || blueTeams.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          if (blueTeams.isEmpty) ...[
                            // Single Alliance (e.g. VEX IQ Teamwork Challenge)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                buildMatchAllianceLabel(
                                  context.l10n.matchScheduleAllianceTeams,
                                  colorScheme.primary,
                                  width: 50,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: redTeams.map((team) {
                                      return buildMatchTeamPill(
                                        context,
                                        team,
                                        colorScheme.primary,
                                        isHighlighted: isTeamHighlighted(team),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            // Red Alliance
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...redTeams.map((team) {
                                  return buildMatchTeamPill(
                                    context,
                                    team,
                                    Colors.red.shade700,
                                    isHighlighted: isTeamHighlighted(team),
                                  );
                                }),
                                buildMatchAllianceLabel(
                                  context.l10n.matchScheduleAllianceRed,
                                  Colors.red.shade700,
                                  textColor: isDark ? Colors.red.shade200 : Colors.red.shade800,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),

                            // Blue Alliance
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...blueTeams.map((team) {
                                  return buildMatchTeamPill(
                                    context,
                                    team,
                                    Colors.blue.shade700,
                                    isHighlighted: isTeamHighlighted(team),
                                  );
                                }),
                                buildMatchAllianceLabel(
                                  context.l10n.matchScheduleAllianceBlue,
                                  Colors.blue.shade700,
                                  textColor: isDark ? Colors.blue.shade200 : Colors.blue.shade800,
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Right side: Field at top right, chevron in middle right, Date | Time at bottom right
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top right: Field name
                      if (match.field != null && match.field!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            match.field!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        const SizedBox.shrink(),

                      // Middle right: Trailing chevron aligned with field and date/time
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: ExcludeSemantics(
                          child: Icon(
                            Icons.chevron_right,
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),

                      // Bottom right: Inline Date | Time (stacks at large text scales)
                      if (hasDate || hasTime)
                        stackDateTime
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasDate)
                                    Text(
                                      scheduleInfo.date!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (hasTime) ...[
                                    if (hasDate) const SizedBox(height: 1),
                                    Text(
                                      scheduleInfo.time!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (hasDate)
                                    Text(
                                      scheduleInfo.date!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (hasDate && hasTime)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: ExcludeSemantics(
                                        child: Text(
                                          '|',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (hasTime)
                                    Text(
                                      scheduleInfo.time!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
