import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../incidents/models/note_edit_entry.dart';
import '../../incidents/state/incident_controller.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/widgets/for_judges_badge.dart';
import '../../incidents/widgets/note_edit_history_sheet.dart';
import '../../incidents/widgets/note_photo_strip.dart';
import '../../incidents/widgets/severity_badge.dart';
import '../state/team_controller.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../event_selection/state/event_controller.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/models/rule_model.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../../core/widgets/sheet_drag_handle.dart';

class TeamListScreen extends StatefulWidget {
  final bool showAppBar;

  const TeamListScreen({
    super.key,
    this.showAppBar = true,
  });

  @override
  State<TeamListScreen> createState() => _TeamListScreenState();
}

class _TeamListScreenState extends State<TeamListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final notesAsync = ref.watch(activeTournamentNotesProvider);
        final registeredTeamsAsync = ref.watch(activeTournamentTeamsProvider);
        final settings = ref.watch(syncSettingsProvider);
        final isReloading = ref.watch(teamListControllerProvider);
        final sortState = ref.watch(teamSortProvider);
        final activeEventAsync = ref.watch(activeEventProvider);
        final colorScheme = Theme.of(context).colorScheme;
        final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
        final season = activeEventAsync.value?.season ?? '2026-2027';
        final ruleset = getGameRuleset(
          program,
          season,
          locale: Localizations.maybeLocaleOf(context),
        );
        final textScale = MediaQuery.textScalerOf(context).scale(11.0) / 11.0;
        final badgeHeightEstimate = (11.0 * textScale * 1.25) + 6.0;
        final badgeTopOffset = -(badgeHeightEstimate * 0.45);
        final outerTopPadding = (badgeHeightEstimate * 0.45) + 4.0;
        final cardTopPadding = (badgeHeightEstimate * 0.55) + 6.0;

        return Scaffold(
          appBar: widget.showAppBar
              ? RoboRefAppBar(
                  title: Text(
                    context.l10n.workspaceTitleTeamHistories,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    IconButton(
                      icon: isReloading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Theme.of(context).appBarTheme.foregroundColor,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.refresh),
                      tooltip: context.l10n.workspaceRefreshTeamsTooltip,
                      onPressed: isReloading
                          ? null
                          : () async {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(context.l10n.workspaceCheckingTeamUpdates),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                              final result = await ref.read(teamListControllerProvider.notifier).refreshTeams();
                              if (context.mounted) {
                                if (result.success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        result.teamsCount > 0
                                            ? context.l10n.workspaceUpdatedTeams(result.teamsCount)
                                            : context.l10n.workspaceTeamListUpToDate,
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(result.errorMessage ?? context.l10n.workspaceFailedToUpdateTeams),
                                      backgroundColor: Theme.of(context).colorScheme.error,
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                }
                              }
                            },
                    ),
                    if (settings.experimentalFeaturesEnabled)
                      IconButton(
                        icon: const Icon(Icons.download),
                        tooltip: context.l10n.workspaceImportTeamsTooltip,
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                            ),
                            builder: (ctx) => const EventImportSheet(),
                          );
                        },
                      ),
                  ],
                )
              : null,
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: context.l10n.teamListSearchHint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: context.l10n.commonClearSearch,
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _search = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (val) => setState(() => _search = val.trim()),
                ),
              ),
              _buildSortBar(context, ref, sortState),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    final result = await ref.read(teamListControllerProvider.notifier).refreshTeams();
                    if (context.mounted) {
                      if (result.success) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              result.teamsCount > 0
                                  ? context.l10n.workspaceUpdatedTeams(result.teamsCount)
                                  : context.l10n.workspaceTeamListUpToDate,
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(result.errorMessage ?? context.l10n.workspaceFailedToUpdateTeams),
                            backgroundColor: Theme.of(context).colorScheme.error,
                            duration: const Duration(seconds: 3),
                          ),
                        );
                      }
                    }
                  },
                  child: notesAsync.when(
                    skipLoadingOnReload: true,
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (err, _) => LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: Center(child: Text(context.l10n.teamListErrorLoading('$err'))),
                        ),
                      ),
                    ),
                    data: (notes) {
                      final registeredTeams = registeredTeamsAsync.value ?? [];
                      final Map<String, List<IncidentNote>> teamNotes = {};
                      for (final note in notes) {
                        teamNotes.putIfAbsent(note.teamNumber, () => []).add(note);
                      }

                      final Map<String, Team> teamByNumber = {
                        for (final t in registeredTeams) t.teamNumber: t,
                      };

                      final Set<String> allTeamNumbers = {
                        ...teamNotes.keys,
                        ...teamByNumber.keys,
                      };

                      final entries = allTeamNumbers.map((teamNum) {
                        final registered = teamByNumber[teamNum];
                        return TeamListEntry(
                          teamNumber: teamNum,
                          teamName: registered?.teamName,
                          school: registered?.organization,
                          rank: registered?.rank,
                        );
                      }).where((entry) {
                        return matchesTeamSearch(
                          query: _search,
                          teamNumber: entry.teamNumber,
                          teamName: entry.teamName,
                          school: entry.school,
                        );
                      }).toList()
                        ..sort(
                          (a, b) => compareTeamEntries(
                            a,
                            b,
                            sortBy: sortState.field,
                            ascending: sortState.ascending,
                          ),
                        );

                      if (entries.isEmpty) {
                        return LayoutBuilder(
                          builder: (context, constraints) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: constraints.maxHeight),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Symbols.groups,
                                        size: 64,
                                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        _search.isEmpty
                                            ? context.l10n.teamListEmpty
                                            : context.l10n.teamListNoTeamsMatching(_search),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 16),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final team = entry.teamNumber;
                          final list = teamNotes[team] ?? [];
                          final teamName = normalizeTeamDisplayName(entry.teamName, team);
                          final school = normalizeTeamSchool(entry.school);
                          final teamRank = entry.rank;
                          final issueEntries = aggregateTeamIssues(list, ruleset: ruleset);

                          return Padding(
                            padding: EdgeInsetsDirectional.only(
                              top: outerTopPadding,
                              bottom: 4,
                              start: 4,
                            ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Card(
                                  key: ValueKey('team_card_$team'),
                                  margin: EdgeInsets.zero,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      _showTeamHistory(
                                        context,
                                        team,
                                        list,
                                        teamName: teamName,
                                        school: school,
                                      );
                                    },
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(14, cardTopPadding, 14, 12),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      flex: teamName != null ? 0 : 1,
                                                      child: Text(
                                                        team,
                                                        key: ValueKey('team_card_number_$team'),
                                                        style: const TextStyle(
                                                          fontSize: 16,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                    if (teamName != null) ...[
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: Text(
                                                          teamName,
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            color: colorScheme.onSurfaceVariant,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                if (school != null) ...[
                                                  const SizedBox(height: 3),
                                                  Row(
                                                    children: [
                                                      ExcludeSemantics(
                                                        child: Icon(
                                                          Icons.group_outlined,
                                                          size: 14,
                                                          color: colorScheme.onSurfaceVariant,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Expanded(
                                                        child: Text(
                                                          school,
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            color: colorScheme.onSurfaceVariant,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                                if (issueEntries.isEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    context.l10n.teamListNoteCount(0),
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: colorScheme.onSurfaceVariant,
                                                    ),
                                                  ),
                                                ] else ...[
                                                  const SizedBox(height: 6),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children: issueEntries
                                                        .map(
                                                          (issueEntry) => _buildIssuePill(
                                                            context: context,
                                                            ruleset: ruleset,
                                                            entry: issueEntry,
                                                          ),
                                                        )
                                                        .toList(),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          ExcludeSemantics(
                                            child: Icon(
                                              Icons.chevron_right,
                                              color: colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                PositionedDirectional(
                                  top: badgeTopOffset,
                                  start: -4,
                                  child: IgnorePointer(
                                    ignoring: true,
                                    child: _buildRankBadge(context, team, teamRank),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _sortFieldLabel(BuildContext context, TeamSortField field) {
    switch (field) {
      case TeamSortField.number:
        return context.l10n.teamListSortOptionNumber;
      case TeamSortField.rank:
        return context.l10n.teamListSortOptionRank;
      case TeamSortField.name:
        return context.l10n.teamListSortOptionName;
      case TeamSortField.school:
        return context.l10n.teamListSortOptionSchool;
    }
  }

  Widget _buildSortBar(
    BuildContext context,
    WidgetRef ref,
    TeamSortState sortState,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.sort,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              for (final field in TeamSortField.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: Builder(
                    builder: (context) {
                      final isSelected = sortState.field == field;
                      final label = _sortFieldLabel(context, field);
                      final tooltip = isSelected
                          ? (sortState.ascending
                              ? context.l10n.teamListSortFieldActiveAscendingTooltip(label)
                              : context.l10n.teamListSortFieldActiveDescendingTooltip(label))
                          : context.l10n.teamListSortFieldTooltip(label);

                      return ChoiceChip(
                        key: ValueKey('team_sort_chip_${field.name}'),
                        selected: isSelected,
                        showCheckmark: false,
                        tooltip: tooltip,
                        backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                        selectedColor: colorScheme.primaryContainer,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: isSelected
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurface,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(label),
                            if (isSelected) ...[
                              const SizedBox(width: 4),
                              ExcludeSemantics(
                                child: Icon(
                                  sortState.ascending
                                      ? Icons.arrow_upward
                                      : Icons.arrow_downward,
                                  size: 14,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ],
                        ),
                        onSelected: (_) {
                          ref.read(teamSortProvider.notifier).selectSortField(field);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRankBadge(BuildContext context, String teamNumber, int? teamRank) {
    final colorScheme = Theme.of(context).colorScheme;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;

    if (teamRank == null) {
      return Semantics(
        container: true,
        label: context.l10n.teamListUnrankedSemantics,
        excludeSemantics: true,
        child: Container(
          key: ValueKey('team_rank_badge_$teamNumber'),
          constraints: const BoxConstraints(minWidth: 24),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: scaffoldBg, width: 1.5),
          ),
          child: Text(
            '-',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurfaceVariant,
              height: 1.15,
            ),
          ),
        ),
      );
    }

    final langCode = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
    final suffix = langCode == 'en' ? getOrdinalSuffix(teamRank) : '';

    return Semantics(
      container: true,
      label: context.l10n.teamListRankSemantics(teamRank, suffix),
      excludeSemantics: true,
      child: Container(
        key: ValueKey('team_rank_badge_$teamNumber'),
        constraints: const BoxConstraints(minWidth: 24),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: scaffoldBg, width: 1.5),
        ),
        child: Text(
          '$teamRank$suffix',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: colorScheme.onPrimaryContainer,
            height: 1.15,
          ),
        ),
      ),
    );
  }

  Widget _buildIssuePill({
    required BuildContext context,
    required GameRuleset ruleset,
    required TeamIssuePillEntry entry,
  }) {
    final Color bg;
    final Color fg;
    final String typeLabel = localizeSeverity(context, entry.severity);

    switch (entry.severity.toLowerCase()) {
      case 'major':
        bg = Colors.red.shade900;
        fg = Colors.white;
        break;
      case 'minor':
        bg = Colors.yellow.shade600;
        fg = Colors.black87;
        break;
      case 'inspection':
        bg = Colors.teal.shade700;
        fg = Colors.white;
        break;
      case 'disabled':
        bg = Colors.purple.shade700;
        fg = Colors.white;
        break;
      case 'general':
      default:
        bg = Colors.blueGrey.shade100;
        fg = Colors.blueGrey.shade900;
        break;
    }

    final hasRuleCode = entry.ruleCode != null && entry.ruleCode!.isNotEmpty;
    final displayText = hasRuleCode
        ? context.l10n.teamListIssuePillWithRule(entry.count, typeLabel, entry.ruleCode!)
        : context.l10n.teamListIssuePillNoRule(entry.count, typeLabel);

    final matchedRule = hasRuleCode ? ruleset.findRule(entry.ruleCode!) : null;
    final summary = matchedRule?.summary;
    final tooltipMessage = summary != null && summary.isNotEmpty
        ? '$typeLabel ${matchedRule!.code}: $summary (${entry.count})'
        : displayText;

    final semanticsLabel = hasRuleCode
        ? context.l10n.teamListIssuePillSemanticsWithRule(typeLabel, entry.ruleCode!, entry.count)
        : context.l10n.teamListIssuePillSemanticsNoRule(typeLabel, entry.count);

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

  void _showTeamHistory(
    BuildContext context,
    String teamNumber,
    List<IncidentNote> notes, {
    String? teamName,
    String? school,
  }) {
    final subtitleParts = <String>[
      if (teamName != null && teamName.isNotEmpty) teamName,
      if (school != null && school.isNotEmpty) school,
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(16),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetDragHandle(color: Colors.grey.shade300),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ctx.l10n.teamListTeamHistoryTitle(teamNumber),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        if (subtitleParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitleParts.join(' • '),
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        builder: (c) => AddIncidentSheet(initialTeam: teamNumber),
                      );
                    },
                    icon: const Icon(Symbols.note_stack_add, size: 18),
                    label: Text(ctx.l10n.commonAddNote),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (notes.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(ctx.l10n.teamListNoNotesForTeam),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: notes.length,
                    separatorBuilder: (c, i) => const Divider(),
                    itemBuilder: (c, i) {
                      final note = notes[i];
                      List<dynamic> ruleCodes = [];
                      try {
                        ruleCodes = jsonDecode(note.ruleCodesJson);
                      } catch (_) {}
                      final editHistory = parseNoteEditHistory(note.editHistoryJson);

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    note.matchId != null && note.matchId!.isNotEmpty
                                        ? formatMatchShortName(note.matchId!)
                                        : c.l10n.teamListGeneralNote,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      if (note.forJudges) const ForJudgesBadge(),
                                      SeverityBadge(severity: note.severity),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (ruleCodes.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                c.l10n.teamListRulesList(ruleCodes.join(', ')),
                                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                            if (note.notes.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(note.notes),
                            ],
                            NotePhotoStrip(note: note, thumbnailSize: 56),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: NoteAttributionColumn(
                                    note: note,
                                    editHistory: editHistory,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (editHistory.isNotEmpty)
                                      IconButton(
                                        icon: const Icon(Icons.history, size: 18),
                                        tooltip: c.l10n.incidentsEditHistoryTooltip,
                                        onPressed: () => NoteEditHistorySheet.show(c, note: note),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 18),
                                      tooltip: c.l10n.incidentsEditNoteTooltip,
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        showModalBottomSheet(
                                          context: context,
                                          isScrollControlled: true,
                                          useSafeArea: true,
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                                          ),
                                          builder: (sheetCtx) => AddIncidentSheet(existingNote: note),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
