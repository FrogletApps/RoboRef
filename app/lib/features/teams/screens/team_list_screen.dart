import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../database/app_database.dart';
import '../../incidents/state/incident_controller.dart';
import '../state/team_controller.dart';
import '../widgets/team_details_sheet.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../event_selection/state/event_controller.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/models/rule_model.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../matches/widgets/match_details_sheet.dart';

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
  final GlobalKey _listPaneKey = GlobalKey();
  final ScrollController _listScrollController = ScrollController();
  String _search = '';
  String? _selectedTeamNumber;
  Matche? _drillDownMatch;
  String? _drillDownForTeamNumber;
  Route<dynamic>? _activeModalSheetRoute;
  bool _wasTwoPane = false;

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final notesAsync = ref.watch(activeTournamentNotesProvider);
        final registeredTeamsAsync = ref.watch(activeTournamentTeamsProvider);
        final settings = ref.watch(syncSettingsProvider);
        final experimentalFeaturesEnabled =
            ref.watch(effectiveExperimentalFeaturesEnabledProvider);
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

        final isTwoPane = WindowSizeClass.of(context).usesTwoPaneLayout;
        if (!_wasTwoPane && isTwoPane && _activeModalSheetRoute?.isActive == true) {
          final route = _activeModalSheetRoute!;
          _activeModalSheetRoute = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && route.isActive) {
              Navigator.of(context).removeRoute(route);
            }
          });
        }
        _wasTwoPane = isTwoPane;

        final allNotes = notesAsync.value ?? const <IncidentNote>[];
        final registeredTeams = registeredTeamsAsync.value ?? const <Team>[];
        final Map<String, List<IncidentNote>> teamNotes = {};
        for (final note in allNotes) {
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

        TeamListEntry? effectiveSelectedEntry;
        if (entries.isNotEmpty) {
          if (_selectedTeamNumber != null) {
            final selectedUpper = _selectedTeamNumber!.trim().toUpperCase();
            for (final entry in entries) {
              if (entry.teamNumber.trim().toUpperCase() == selectedUpper) {
                effectiveSelectedEntry = entry;
                break;
              }
            }
          }
          effectiveSelectedEntry ??= entries.first;
        }

        final listPane = Column(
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
                      key: const PageStorageKey<String>('team_list_view'),
                      controller: _listScrollController,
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
                        final isCardSelected = isTwoPane &&
                            effectiveSelectedEntry != null &&
                            effectiveSelectedEntry.teamNumber.trim().toUpperCase() ==
                                team.trim().toUpperCase();

                        final cardContent = Padding(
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
                                  color: isCardSelected
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        );

                        final inkWell = InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() {
                              _selectedTeamNumber = team;
                              _drillDownMatch = null;
                              _drillDownForTeamNumber = null;
                            });
                            if (!isTwoPane) {
                              Route<dynamic>? createdRoute;
                              showTeamDetailsSheet(
                                context,
                                teamNumber: team,
                                initialNotes: list,
                                teamName: teamName,
                                school: school,
                                onRouteCreated: (route) {
                                  createdRoute = route;
                                  _activeModalSheetRoute = route;
                                },
                              ).whenComplete(() {
                                if (_activeModalSheetRoute == createdRoute) {
                                  _activeModalSheetRoute = null;
                                }
                              });
                            }
                          },
                          child: cardContent,
                        );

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
                                color: isCardSelected
                                    ? masterDetailSelectedCardColor(context)
                                    : null,
                                shape: isCardSelected
                                    ? masterDetailSelectedCardShape(context)
                                    : null,
                                child: isCardSelected
                                    ? Semantics(
                                        selected: true,
                                        child: inkWell,
                                      )
                                    : inkWell,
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
        );

        final Widget detailPane;
        if (effectiveSelectedEntry == null) {
          detailPane = MasterDetailEmptyPane(
            icon: Symbols.groups,
            title: context.l10n.teamListSelectTeamPrompt,
            subtitle: context.l10n.teamListSelectTeamSubtitle,
          );
        } else if (_drillDownMatch != null &&
            _drillDownForTeamNumber?.trim().toUpperCase() ==
                effectiveSelectedEntry.teamNumber.trim().toUpperCase()) {
          final selectedEntry = effectiveSelectedEntry;
          final drillMatch = _drillDownMatch!;
          detailPane = MatchDetailsSheet(
            key: ValueKey('team_detail_match_${drillMatch.matchId}'),
            matchName: drillMatch.name,
            redTeams: parseMatchTeams(drillMatch.redTeamsJson),
            blueTeams: parseMatchTeams(drillMatch.blueTeamsJson),
            field: drillMatch.field,
            scheduledTime: drillMatch.scheduledTime,
            isInlinePane: true,
            backLabel: context.l10n.masterDetailBackToTeam(selectedEntry.teamNumber),
            onBack: () {
              setState(() {
                _drillDownMatch = null;
                _drillDownForTeamNumber = null;
              });
            },
            onTeamSelected: ({
              required teamNumber,
              required initialNotes,
              teamName,
              school,
            }) {
              setState(() {
                _selectedTeamNumber = teamNumber;
                _drillDownMatch = null;
                _drillDownForTeamNumber = null;
              });
            },
          );
        } else {
          final selectedEntry = effectiveSelectedEntry;
          detailPane = TeamDetailsSheet(
            key: const ValueKey('team_detail_pane'),
            teamNumber: selectedEntry.teamNumber,
            initialNotes: teamNotes[selectedEntry.teamNumber] ?? const <IncidentNote>[],
            teamName: normalizeTeamDisplayName(
              selectedEntry.teamName,
              selectedEntry.teamNumber,
            ),
            school: normalizeTeamSchool(selectedEntry.school),
            isInlinePane: true,
            onMatchSelected: (selectedMatch) {
              setState(() {
                _drillDownMatch = selectedMatch;
                _drillDownForTeamNumber = selectedEntry.teamNumber;
              });
            },
          );
        }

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
                    if (experimentalFeaturesEnabled)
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
          body: MasterDetailLayout(
            isTwoPane: isTwoPane,
            listPaneKey: _listPaneKey,
            listPane: listPane,
            detailPane: detailPane,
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
}
