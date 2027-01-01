import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../../../database/app_database.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/state/incident_controller.dart';
import '../../incidents/widgets/escalation_recommendation_banner.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/models/rule_model.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../teams/state/team_controller.dart';
import '../../teams/widgets/team_details_sheet.dart';
import 'match_card.dart';

/// Callback invoked when tapping a team card inside [MatchDetailsSheet].
typedef MatchTeamSelectedCallback = void Function({
  required String teamNumber,
  required List<IncidentNote> initialNotes,
  String? teamName,
  String? school,
});

/// Opens the modal bottom sheet showing teams in a match, their match-specific
/// violation summaries, and quick Add Note actions.
Future<void> showMatchDetailsSheet(
  BuildContext context, {
  required String matchName,
  required List<String> redTeams,
  required List<String> blueTeams,
  ValueChanged<Route<dynamic>?>? onRouteCreated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      onRouteCreated?.call(ModalRoute.of(ctx));
      return MatchDetailsSheet(
        matchName: matchName,
        redTeams: redTeams,
        blueTeams: blueTeams,
        isInlinePane: false,
      );
    },
  );
}

/// Reusable match detail view rendered either inside a modal bottom sheet (`< 840dp`)
/// or inline in the trailing pane of a 2-pane layout (`>= 840dp`).
class MatchDetailsSheet extends ConsumerWidget {
  final String matchName;
  final List<String> redTeams;
  final List<String> blueTeams;
  final String? field;
  final String? scheduledTime;
  final bool isInlinePane;
  final VoidCallback? onBack;
  final String? backLabel;
  final MatchTeamSelectedCallback? onTeamSelected;

  const MatchDetailsSheet({
    super.key,
    required this.matchName,
    required this.redTeams,
    required this.blueTeams,
    this.field,
    this.scheduledTime,
    this.isInlinePane = false,
    this.onBack,
    this.backLabel,
    this.onTeamSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOldSchedule = isOldScheduleMatch(matchName);
    final baseShortName = formatMatchShortName(stripOldScheduleSuffix(matchName));
    final displayMatchName = isOldSchedule
        ? context.l10n.matchScheduleOldSchedule(baseShortName)
        : baseShortName;
    final sortedRedTeams = List<String>.from(redTeams)..sort(compareTeamNumbers);
    final sortedBlueTeams = List<String>.from(blueTeams)..sort(compareTeamNumbers);
    final isSingleAlliance = sortedBlueTeams.isEmpty;

    final notes = ref.watch(activeTournamentNotesProvider).value ?? [];
    final registeredTeams = ref.watch(activeTournamentTeamsProvider).value ?? const <Team>[];
    final Map<String, Team> teamByNumber = {
      for (final t in registeredTeams) t.teamNumber.trim().toUpperCase(): t,
    };
    final settings = ref.watch(syncSettingsProvider);
    final activeEventAsync = ref.watch(activeEventProvider);
    final escalateThreshold = ref.watch(activeEventEscalateToDqThresholdProvider);
    final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
    final season = activeEventAsync.value?.season ?? '2026-2027';
    final ruleset = getGameRuleset(
      program,
      season,
      locale: Localizations.maybeLocaleOf(context),
    );
    final fullMatchName = localizeMatchName(context, matchName);
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final metadataParts = <String>[];
    if (isInlinePane) {
      if (field != null && field!.trim().isNotEmpty) {
        metadataParts.add(field!.trim());
      }
      final scheduleInfo = formatMatchScheduleDateTime(scheduledTime, context: context);
      if (scheduleInfo.date != null && scheduleInfo.date!.isNotEmpty) {
        metadataParts.add(scheduleInfo.date!);
      }
      if (scheduleInfo.time != null && scheduleInfo.time!.isNotEmpty) {
        metadataParts.add(scheduleInfo.time!);
      }
    }

    final titleWidget = Text(
      fullMatchName.isNotEmpty ? fullMatchName : displayMatchName,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: isOldSchedule ? colorScheme.onSurfaceVariant : null,
      ),
    );

    final teamListContent = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...sortedRedTeams.map((teamStr) {
            final registered = teamByNumber[teamStr.trim().toUpperCase()];
            return _buildMatchTeamDetailsCard(
              context: context,
              isInlinePane: isInlinePane,
              teamNumber: teamStr,
              teamName: normalizeTeamDisplayName(registered?.teamName, teamStr),
              school: normalizeTeamSchool(registered?.organization),
              matchName: matchName,
              displayMatchName: displayMatchName,
              allianceColor: isSingleAlliance
                  ? colorScheme.primary
                  : Colors.red.shade700,
              allianceLabel: isSingleAlliance
                  ? null
                  : context.l10n.matchScheduleAllianceRed,
              allianceLabelTextColor: isSingleAlliance
                  ? null
                  : (isDark ? Colors.red.shade200 : Colors.red.shade800),
              allianceSemanticsLabel: isSingleAlliance
                  ? context.l10n.matchScheduleTeamCardSemanticsSingle(teamStr)
                  : context.l10n.matchScheduleTeamCardSemanticsRed(teamStr),
              allNotes: notes,
              ruleset: ruleset,
              escalateToDqThreshold: escalateThreshold,
              onTeamSelected: onTeamSelected,
            );
          }),
          ...sortedBlueTeams.map((teamStr) {
            final registered = teamByNumber[teamStr.trim().toUpperCase()];
            return _buildMatchTeamDetailsCard(
              context: context,
              isInlinePane: isInlinePane,
              teamNumber: teamStr,
              teamName: normalizeTeamDisplayName(registered?.teamName, teamStr),
              school: normalizeTeamSchool(registered?.organization),
              matchName: matchName,
              displayMatchName: displayMatchName,
              allianceColor: Colors.blue.shade700,
              allianceLabel: context.l10n.matchScheduleAllianceBlue,
              allianceLabelTextColor:
                  isDark ? Colors.blue.shade200 : Colors.blue.shade800,
              allianceSemanticsLabel:
                  context.l10n.matchScheduleTeamCardSemanticsBlue(teamStr),
              allNotes: notes,
              ruleset: ruleset,
              escalateToDqThreshold: escalateThreshold,
              onTeamSelected: onTeamSelected,
            );
          }),
        ],
      ),
    );

    final column = Column(
      mainAxisSize: isInlinePane ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isInlinePane) ...[
          SheetDragHandle(color: Colors.grey.shade300),
          const SizedBox(height: 12),
        ] else if (onBack != null) ...[
          MasterDetailBackHeader(
            label: backLabel ?? context.l10n.commonClose,
            onBack: onBack!,
          ),
          const SizedBox(height: 4),
        ],
        if (isInlinePane)
          Semantics(
            header: true,
            child: titleWidget,
          )
        else
          titleWidget,
        if (metadataParts.isNotEmpty) ...[
          const SizedBox(height: 4),
          Semantics(
            label: metadataParts.join(', '),
            excludeSemantics: true,
            child: Text(
              metadataParts.join(' · '),
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (sortedRedTeams.isEmpty && sortedBlueTeams.isEmpty)
          Text(
            context.l10n.matchScheduleNoTeamsAssigned,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          )
        else if (isInlinePane)
          Expanded(child: teamListContent)
        else
          Flexible(child: teamListContent),
      ],
    );

    if (isInlinePane) {
      return Padding(
        padding: const EdgeInsets.all(16.0),
        child: column,
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: column,
      ),
    );
  }
}

Widget _buildMatchTeamDetailsCard({
  required BuildContext context,
  required bool isInlinePane,
  required String teamNumber,
  String? teamName,
  String? school,
  required String matchName,
  required String displayMatchName,
  required Color allianceColor,
  String? allianceLabel,
  Color? allianceLabelTextColor,
  required String allianceSemanticsLabel,
  required List<IncidentNote> allNotes,
  required GameRuleset ruleset,
  required int escalateToDqThreshold,
  MatchTeamSelectedCallback? onTeamSelected,
}) {
  final teamUpper = teamNumber.trim().toUpperCase();
  final teamNotes =
      allNotes.where((n) => n.teamNumber.trim().toUpperCase() == teamUpper).toList();
  final matchTeamNotes = teamNotes
      .where((n) => !n.isDeleted && matchNamesEquivalent(n.matchId, matchName))
      .toList();
  final minorCountsByRule = countTeamMinorViolationsByRule(teamNotes, teamNumber: teamNumber);
  final escalationStatus = evaluateTeamEscalationByRule(
    minorCountsByRule: minorCountsByRule,
    threshold: escalateToDqThreshold,
  );

  const severityOrder = ['major', 'disabled', 'minor', 'inspection', 'general'];
  final Map<({String severity, String? ruleCode}), int> violationCounts = {};

  for (final note in matchTeamNotes) {
    final sev = note.severity.trim().toLowerCase();
    final normalizedSev = severityOrder.contains(sev) ? sev : 'general';

    final List<String> noteRuleCodes = [];
    try {
      final decoded = jsonDecode(note.ruleCodesJson);
      if (decoded is List) {
        for (final item in decoded) {
          final rawCode = item.toString().trim();
          if (rawCode.isEmpty) continue;
          final matchedRule = ruleset.findRule(rawCode);
          final code = matchedRule?.code ??
              (rawCode.startsWith('<') && rawCode.endsWith('>')
                  ? rawCode.toUpperCase()
                  : '<${rawCode.replaceAll(RegExp(r'[<>]'), '').toUpperCase()}>');
          noteRuleCodes.add(code);
        }
      }
    } catch (_) {}

    if (noteRuleCodes.isEmpty) {
      final key = (severity: normalizedSev, ruleCode: null);
      violationCounts[key] = (violationCounts[key] ?? 0) + 1;
    } else {
      for (final code in noteRuleCodes) {
        final key = (severity: normalizedSev, ruleCode: code);
        violationCounts[key] = (violationCounts[key] ?? 0) + 1;
      }
    }
  }

  final violationEntries = violationCounts.entries.toList()
    ..sort((a, b) {
      final sevDiff =
          severityOrder.indexOf(a.key.severity).compareTo(severityOrder.indexOf(b.key.severity));
      if (sevDiff != 0) return sevDiff;
      if (a.key.ruleCode != null && b.key.ruleCode == null) return -1;
      if (a.key.ruleCode == null && b.key.ruleCode != null) return 1;
      final countDiff = b.value.compareTo(a.value);
      if (countDiff != 0) return countDiff;
      return (a.key.ruleCode ?? '').compareTo(b.key.ruleCode ?? '');
    });

  final teamPill = ExcludeSemantics(
    child: Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        buildMatchTeamPill(context, teamNumber, allianceColor),
        if (allianceLabel != null)
          buildMatchAllianceLabel(
            allianceLabel,
            allianceColor,
            textColor: allianceLabelTextColor,
          ),
        Icon(
          Icons.chevron_right,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ],
    ),
  );
  final addNoteButton = FilledButton.tonalIcon(
    key: ValueKey('add_note_$teamNumber'),
    onPressed: () {
      BuildContext targetContext = context;
      if (!isInlinePane) {
        final navigator = Navigator.of(context);
        targetContext = navigator.context;
        navigator.pop();
      }
      showModalBottomSheet(
        context: targetContext,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (c) => AddIncidentSheet(
          initialMatch: displayMatchName,
          initialTeam: teamNumber,
        ),
      );
    },
    icon: const Icon(Symbols.note_stack_add, size: 16),
    label: Text(context.l10n.commonAddNote),
    style: FilledButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
  final notesContent = matchTeamNotes.isEmpty
      ? Text(
          context.l10n.matchScheduleNoNotesLogged,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        )
      : Wrap(
          spacing: 6,
          runSpacing: 4,
          children: violationEntries
              .map((entry) => _buildViolationPill(
                    context: context,
                    ruleset: ruleset,
                    severity: entry.key.severity,
                    ruleCode: entry.key.ruleCode,
                    count: entry.value,
                  ))
              .toList(),
        );
  final isLargeText = MediaQuery.textScalerOf(context).scale(14.0) / 14.0 >= 1.5;
  final centerAddNote = !isLargeText && violationEntries.length <= 1 && !escalationStatus.hasWarning;

  return Container(
    key: ValueKey('match_team_$teamNumber'),
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: allianceColor.withValues(alpha: 0.3),
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        container: true,
        button: true,
        label: allianceSemanticsLabel,
        hint: context.l10n.matchScheduleTeamCardSemanticsHint,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (onTeamSelected != null) {
              onTeamSelected(
                teamNumber: teamNumber,
                initialNotes: teamNotes,
                teamName: teamName,
                school: school,
              );
            } else {
              showTeamDetailsSheet(
                context,
                teamNumber: teamNumber,
                initialNotes: teamNotes,
                teamName: teamName,
                school: school,
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: isLargeText
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      teamPill,
                      const SizedBox(height: 8),
                      notesContent,
                      if (escalationStatus.hasWarning) ...[
                        const SizedBox(height: 6),
                        EscalationRecommendationBadge(
                          key: ValueKey('match_team_escalation_$teamNumber'),
                          status: escalationStatus,
                        ),
                      ],
                      const SizedBox(height: 8),
                      addNoteButton,
                    ],
                  )
                : centerAddNote
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            teamPill,
                            const SizedBox(height: 8),
                            notesContent,
                            if (escalationStatus.hasWarning) ...[
                              const SizedBox(height: 6),
                              EscalationRecommendationBadge(
                                key: ValueKey('match_team_escalation_$teamNumber'),
                                status: escalationStatus,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      addNoteButton,
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(child: teamPill),
                          const SizedBox(width: 8),
                          addNoteButton,
                        ],
                      ),
                      const SizedBox(height: 8),
                      notesContent,
                      if (escalationStatus.hasWarning) ...[
                        const SizedBox(height: 6),
                        EscalationRecommendationBadge(
                          key: ValueKey('match_team_escalation_$teamNumber'),
                          status: escalationStatus,
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildViolationPill({
  required BuildContext context,
  required GameRuleset ruleset,
  required String severity,
  required String? ruleCode,
  required int count,
}) {
  Color bg;
  Color fg;
  final String typeLabel = localizeSeverity(context, severity);

  switch (severity.toLowerCase()) {
    case 'major':
      bg = Colors.red.shade900;
      fg = Colors.white;
      break;
    case 'minor':
      bg = Colors.yellow.shade600;
      fg = Colors.black87;
      break;
    case 'disabled':
      bg = Colors.purple.shade700;
      fg = Colors.white;
      break;
    case 'inspection':
      bg = Colors.teal.shade700;
      fg = Colors.white;
      break;
    case 'general':
    default:
      bg = Colors.blueGrey.shade100;
      fg = Colors.blueGrey.shade900;
      break;
  }

  final displayText = ruleCode != null && ruleCode.isNotEmpty
      ? '$typeLabel $ruleCode ×$count'
      : '$typeLabel ×$count';

  final matchedRule = ruleCode != null ? ruleset.findRule(ruleCode) : null;
  final summary = matchedRule?.summary;
  final tooltipMessage = summary != null && summary.isNotEmpty
      ? '$typeLabel ${matchedRule!.code}: $summary ($count)'
      : displayText;

  final semanticsLabel = ruleCode != null && ruleCode.isNotEmpty
      ? context.l10n.matchScheduleViolationPillSemanticsWithRule(typeLabel, ruleCode, count)
      : context.l10n.matchScheduleViolationPillSemanticsNoRule(typeLabel, count);

  return Semantics(
    container: true,
    label: semanticsLabel,
    excludeSemantics: true,
    child: Tooltip(
      excludeFromSemantics: true,
      message: tooltipMessage,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          displayText,
          style: TextStyle(
            color: fg,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );
}
