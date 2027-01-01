import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/match_controller.dart';
import '../widgets/match_card.dart';
import '../widgets/match_details_sheet.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../../database/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../teams/widgets/team_details_sheet.dart';

export '../widgets/match_card.dart' show buildMatchCardSemanticsLabel;

class MatchScheduleScreen extends StatefulWidget {
  final bool showAppBar;

  const MatchScheduleScreen({
    super.key,
    this.showAppBar = true,
  });

  @override
  State<MatchScheduleScreen> createState() => _MatchScheduleScreenState();
}

class _MatchScheduleScreenState extends State<MatchScheduleScreen> {
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey _listPaneKey = GlobalKey();
  final ScrollController _listScrollController = ScrollController();
  String _searchQuery = '';
  MatchRoundType? _selectedRoundType;
  String? _selectedMatchId;
  ({
    String teamNumber,
    List<IncidentNote> initialNotes,
    String? teamName,
    String? school,
  })? _drillDownTeam;
  String? _drillDownForMatchId;
  Route<dynamic>? _activeModalSheetRoute;
  bool _wasTwoPane = false;

  String _roundTypeLabel(BuildContext context, MatchRoundType type) {
    switch (type) {
      case MatchRoundType.practice:
        return context.l10n.matchScheduleFilterPractice;
      case MatchRoundType.qualification:
        return context.l10n.matchScheduleFilterQualifications;
      case MatchRoundType.finals:
        return context.l10n.matchScheduleFilterFinals;
    }
  }

  Widget _buildRoundTypeChip(
    BuildContext context, {
    required String label,
    required MatchRoundType? type,
  }) {
    final isSelected = _selectedRoundType == type;
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6.0),
      child: FilterChip(
        key: ValueKey('match_round_filter_${type?.name ?? 'all'}'),
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() {
            _selectedRoundType = selected ? type : null;
          });
        },
        showCheckmark: false,
        backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        selectedColor: colorScheme.primaryContainer,
        labelStyle: TextStyle(
          fontSize: 12,
          color: isSelected
              ? colorScheme.onPrimaryContainer
              : colorScheme.onSurface,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  Future<void> _handleRefreshMatches(
    BuildContext context,
    WidgetRef ref, {
    bool showCheckingSnackBar = true,
  }) async {
    if (showCheckingSnackBar) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.workspaceCheckingMatchUpdates),
          duration: const Duration(seconds: 1),
        ),
      );
    }
    final result = await ref.read(matchScheduleControllerProvider.notifier).refreshMatches();
    if (context.mounted) {
      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.matchesCount > 0
                  ? context.l10n.workspaceUpdatedMatches(result.matchesCount)
                  : context.l10n.workspaceMatchScheduleUpToDate,
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.errorMessage ?? context.l10n.workspaceFailedToUpdateMatches),
            backgroundColor: Theme.of(context).colorScheme.error,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final matchesAsync = ref.watch(activeTournamentMatchesProvider);
        final experimentalFeaturesEnabled =
            ref.watch(effectiveExperimentalFeaturesEnabledProvider);
        final isReloading = ref.watch(matchScheduleControllerProvider);

        // Only offer round types that actually exist in the schedule, and only
        // show the filter at all when there is more than one type to pick from.
        final allMatches = matchesAsync.value ?? const <Matche>[];
        final availableRoundTypes = <MatchRoundType>{
          for (final m in allMatches)
            if (getMatchRoundType(m.name) case final type?) type,
        };
        final roundTypeOptions = MatchRoundType.values
            .where(availableRoundTypes.contains)
            .toList();
        final showRoundFilter = roundTypeOptions.length > 1;
        final effectiveRoundType = showRoundFilter &&
                _selectedRoundType != null &&
                availableRoundTypes.contains(_selectedRoundType)
            ? _selectedRoundType
            : null;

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

        final filteredMatches = allMatches.where((m) {
          if (effectiveRoundType != null &&
              getMatchRoundType(m.name) != effectiveRoundType) {
            return false;
          }
          if (_searchQuery.isEmpty) return true;
          final nameUpper = m.name.toUpperCase();
          final shortCode = getMatchShortCode(m.name).toUpperCase();
          final cleanQuery = _searchQuery.replaceAll(' ', '');
          final nameMatch = nameUpper.contains(_searchQuery) ||
              shortCode.contains(_searchQuery) ||
              nameUpper.replaceAll(' ', '').contains(cleanQuery) ||
              shortCode.replaceAll(' ', '').contains(cleanQuery);
          final redMatch = m.redTeamsJson.toUpperCase().contains(_searchQuery);
          final blueMatch = m.blueTeamsJson.toUpperCase().contains(_searchQuery);
          return nameMatch || redMatch || blueMatch;
        }).toList();

        Matche? effectiveSelectedMatch;
        if (filteredMatches.isNotEmpty) {
          if (_selectedMatchId != null) {
            for (final m in filteredMatches) {
              if (m.matchId == _selectedMatchId) {
                effectiveSelectedMatch = m;
                break;
              }
            }
          }
          effectiveSelectedMatch ??= filteredMatches.first;
        }

        final listPane = Column(
          children: [
            // Search / Filter
            Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, showRoundFilter ? 6 : 12),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: context.l10n.matchScheduleSearchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          tooltip: context.l10n.commonClearSearch,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val.trim().toUpperCase()),
              ),
            ),

            // Match round type filter (Practice / Qualifications / Finals)
            if (showRoundFilter)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildRoundTypeChip(
                          context,
                          label: context.l10n.commonAll,
                          type: null,
                        ),
                        for (final type in roundTypeOptions)
                          _buildRoundTypeChip(
                            context,
                            label: _roundTypeLabel(context, type),
                            type: type,
                          ),
                      ],
                    ),
                  ),
                ),
              ),

            // Match List
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _handleRefreshMatches(context, ref, showCheckingSnackBar: false),
                child: matchesAsync.when(
                  skipLoadingOnReload: true,
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: Center(child: Text(context.l10n.matchScheduleErrorLoading('$err'))),
                      ),
                    ),
                  ),
                  data: (matches) {
                    if (filteredMatches.isEmpty) {
                      return LayoutBuilder(
                        builder: (context, constraints) => SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: constraints.maxHeight),
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Symbols.format_list_numbered,
                                    size: 64,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    matches.isEmpty
                                        ? context.l10n.matchScheduleEmpty
                                        : context.l10n.matchScheduleNoMatchesMatching(_searchQuery),
                                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 16),
                                  ),
                                  if (matches.isEmpty) ...[
                                    const SizedBox(height: 16),
                                    FilledButton.tonalIcon(
                                      onPressed: isReloading
                                          ? null
                                          : () => _handleRefreshMatches(context, ref),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                                        foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                                        minimumSize: const Size(0, 44),
                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                      ),
                                      icon: isReloading
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            )
                                          : const Icon(Icons.refresh),
                                      label: Text(
                                        isReloading
                                            ? context.l10n.matchScheduleCheckingButton
                                            : context.l10n.matchScheduleCheckButton,
                                      ),
                                    ),
                                  ],
                                  if (experimentalFeaturesEnabled) ...[
                                    const SizedBox(height: 12),
                                    ElevatedButton.icon(
                                      onPressed: () => _showImportSheet(context),
                                      icon: const Icon(Icons.cloud_download),
                                      label: Text(context.l10n.matchScheduleFetchOrImportButton),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      key: const PageStorageKey<String>('match_schedule_list'),
                      controller: _listScrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      itemCount: filteredMatches.length,
                      separatorBuilder: (ctx, i) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final match = filteredMatches[index];
                        final redTeams = parseMatchTeams(match.redTeamsJson);
                        final blueTeams = parseMatchTeams(match.blueTeamsJson);

                        return MatchCard(
                          match: match,
                          isSelected: isTwoPane &&
                              effectiveSelectedMatch?.matchId == match.matchId,
                          onTap: () {
                            setState(() {
                              _selectedMatchId = match.matchId;
                              _drillDownTeam = null;
                              _drillDownForMatchId = null;
                            });
                            if (!isTwoPane) {
                              Route<dynamic>? createdRoute;
                              showMatchDetailsSheet(
                                context,
                                matchName: match.name,
                                redTeams: redTeams,
                                blueTeams: blueTeams,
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
        if (effectiveSelectedMatch == null) {
          detailPane = MasterDetailEmptyPane(
            icon: Symbols.format_list_numbered,
            title: context.l10n.matchScheduleSelectMatchPrompt,
            subtitle: context.l10n.matchScheduleSelectMatchSubtitle,
          );
        } else if (_drillDownTeam != null &&
            _drillDownForMatchId == effectiveSelectedMatch.matchId) {
          final selectedMatch = effectiveSelectedMatch;
          final drillTeam = _drillDownTeam!;
          final baseShortName = formatMatchShortName(stripOldScheduleSuffix(selectedMatch.name));
          final backMatchName = isOldScheduleMatch(selectedMatch.name)
              ? context.l10n.matchScheduleOldSchedule(baseShortName)
              : baseShortName;
          detailPane = TeamDetailsSheet(
            key: ValueKey('match_detail_team_${drillTeam.teamNumber}'),
            teamNumber: drillTeam.teamNumber,
            initialNotes: drillTeam.initialNotes,
            teamName: drillTeam.teamName,
            school: drillTeam.school,
            isInlinePane: true,
            backLabel: context.l10n.masterDetailBackToMatch(backMatchName),
            onBack: () {
              setState(() {
                _drillDownTeam = null;
                _drillDownForMatchId = null;
              });
            },
            onMatchSelected: (selected) {
              setState(() {
                _selectedMatchId = selected.matchId;
                _drillDownTeam = null;
                _drillDownForMatchId = null;
              });
            },
          );
        } else {
          final selectedMatch = effectiveSelectedMatch;
          detailPane = MatchDetailsSheet(
            key: ValueKey('match_detail_pane_${selectedMatch.matchId}'),
            matchName: selectedMatch.name,
            redTeams: parseMatchTeams(selectedMatch.redTeamsJson),
            blueTeams: parseMatchTeams(selectedMatch.blueTeamsJson),
            field: selectedMatch.field,
            scheduledTime: selectedMatch.scheduledTime,
            isInlinePane: true,
            onTeamSelected: ({
              required teamNumber,
              required initialNotes,
              teamName,
              school,
            }) {
              setState(() {
                _drillDownTeam = (
                  teamNumber: teamNumber,
                  initialNotes: initialNotes,
                  teamName: teamName,
                  school: school,
                );
                _drillDownForMatchId = selectedMatch.matchId;
              });
            },
          );
        }

        return Scaffold(
          appBar: widget.showAppBar
              ? RoboRefAppBar(
                  title: Text(
                    context.l10n.workspaceTitleMatchSchedule,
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
                      tooltip: context.l10n.workspaceRefreshMatchesTooltip,
                      onPressed: isReloading
                          ? null
                          : () => _handleRefreshMatches(context, ref),
                    ),
                    if (experimentalFeaturesEnabled)
                      IconButton(
                        icon: const Icon(Icons.download),
                        tooltip: context.l10n.workspaceImportScheduleTooltip,
                        onPressed: () => _showImportSheet(context),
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

  void _showImportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => const EventImportSheet(),
    );
  }
}
