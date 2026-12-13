import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/match_controller.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../event_selection/state/event_controller.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/state/incident_controller.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/models/rule_model.dart';
import '../../../database/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/sheet_drag_handle.dart';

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
  String _searchQuery = '';
  MatchRoundType? _selectedRoundType;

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
        final settings = ref.watch(syncSettingsProvider);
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

        return Scaffold(
          appBar: widget.showAppBar
              ? AppBar(
                  title: Column(
                    children: [
                      Text(context.l10n.workspaceTitleMatchSchedule, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      Text(
                        settings.currentSku,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal, color: Colors.white70),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      icon: isReloading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      tooltip: context.l10n.workspaceRefreshMatchesTooltip,
                      onPressed: isReloading
                          ? null
                          : () => _handleRefreshMatches(context, ref),
                    ),
                    if (settings.experimentalFeaturesEnabled)
                      IconButton(
                        icon: const Icon(Icons.download),
                        tooltip: context.l10n.workspaceImportScheduleTooltip,
                        onPressed: () => _showImportSheet(context),
                      ),
                  ],
                )
              : null,
          body: Column(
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
                      final filtered = matches.where((m) {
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

                      if (filtered.isEmpty) {
                        return LayoutBuilder(
                          builder: (context, constraints) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: constraints.maxHeight),
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Symbols.format_list_numbered, size: 64, color: Colors.grey.shade400),
                                    const SizedBox(height: 12),
                                    Text(
                                      matches.isEmpty
                                          ? context.l10n.matchScheduleEmpty
                                          : context.l10n.matchScheduleNoMatchesMatching(_searchQuery),
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                                    ),
                                    if (matches.isEmpty) ...[
                                      const SizedBox(height: 16),
                                      FilledButton.tonalIcon(
                                        onPressed: isReloading
                                            ? null
                                            : () => _handleRefreshMatches(context, ref),
                                        style: FilledButton.styleFrom(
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
                                    if (settings.experimentalFeaturesEnabled) ...[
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
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      itemCount: filtered.length,
                      separatorBuilder: (ctx, i) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final match = filtered[index];
                        List<dynamic> redTeams = [];
                        List<dynamic> blueTeams = [];

                        try {
                          redTeams = (jsonDecode(match.redTeamsJson) as List).map((e) => e.toString()).toList()..sort(compareTeamNumbers);
                          blueTeams = (jsonDecode(match.blueTeamsJson) as List).map((e) => e.toString()).toList()..sort(compareTeamNumbers);
                        } catch (_) {}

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
                          redTeams: redTeams.map((e) => e.toString()).toList(),
                          blueTeams: blueTeams.map((e) => e.toString()).toList(),
                        );

                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _showMatchActions(context, match.name, redTeams, blueTeams),
                            child: Semantics(
                              button: true,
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
                                              color: isOldSchedule ? Colors.grey : null,
                                            ),
                                          ),
                                          if (redTeams.isNotEmpty || blueTeams.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            if (blueTeams.isEmpty) ...[
                                              // Single Alliance (e.g. VEX IQ Teamwork Challenge)
                                              Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  _buildAllianceLabel(context.l10n.matchScheduleAllianceTeams, Theme.of(context).colorScheme.primary, width: 50),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: redTeams.map((team) {
                                                        return _buildTeamPill(team.toString(), Theme.of(context).colorScheme.primary);
                                                      }).toList(),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ] else ...[
                                              // Red Alliance
                                              Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  _buildAllianceLabel(context.l10n.matchScheduleAllianceRed, Colors.red.shade700),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: redTeams.map((team) {
                                                        return _buildTeamPill(team.toString(), Colors.red.shade700);
                                                      }).toList(),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),

                                              // Blue Alliance
                                              Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  _buildAllianceLabel(context.l10n.matchScheduleAllianceBlue, Colors.blue.shade700),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: blueTeams.map((team) {
                                                        return _buildTeamPill(team.toString(), Colors.blue.shade700);
                                                      }).toList(),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // Right side: Field at top right, Date and Time at bottom right
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        // Top right: Field name
                                        if (match.field != null && match.field!.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              match.field!,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          )
                                        else
                                          const SizedBox.shrink(),

                                        // Bottom right: Date & Time
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (scheduleInfo.date != null && scheduleInfo.date!.isNotEmpty)
                                              Text(
                                                scheduleInfo.date!,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            if (scheduleInfo.time != null && scheduleInfo.time!.isNotEmpty) ...[
                                              if (scheduleInfo.date != null && scheduleInfo.date!.isNotEmpty)
                                                const SizedBox(height: 1),
                                              Text(
                                                scheduleInfo.time!,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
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

  Widget _buildAllianceLabel(String text, Color color, {double width = 44}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildTeamPill(String teamNumber, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teamNumber,
        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13),
      ),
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

  void _showMatchActions(BuildContext context, String matchName, List<dynamic> redTeams, List<dynamic> blueTeams) {
    final isOldSchedule = isOldScheduleMatch(matchName);
    final baseShortName = formatMatchShortName(stripOldScheduleSuffix(matchName));
    final displayMatchName = isOldSchedule
        ? context.l10n.matchScheduleOldSchedule(baseShortName)
        : baseShortName;
    final sortedRedTeams = List<String>.from(redTeams.map((e) => e.toString()))..sort(compareTeamNumbers);
    final sortedBlueTeams = List<String>.from(blueTeams.map((e) => e.toString()))..sort(compareTeamNumbers);
    final isSingleAlliance = sortedBlueTeams.isEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final notes = ref.watch(activeTournamentNotesProvider).value ?? [];
            final settings = ref.watch(syncSettingsProvider);
            final activeEventAsync = ref.watch(activeEventProvider);
            final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
            final season = activeEventAsync.value?.season ?? '2026-2027';
            final ruleset = getGameRuleset(
              program,
              season,
              locale: Localizations.maybeLocaleOf(context),
            );
            final fullMatchName = localizeMatchName(context, matchName);

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.8,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SheetDragHandle(color: Colors.grey.shade300),
                    const SizedBox(height: 12),
                    Text(
                      fullMatchName.isNotEmpty ? fullMatchName : displayMatchName,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isOldSchedule ? Colors.grey : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (sortedRedTeams.isEmpty && sortedBlueTeams.isEmpty)
                      Text(
                        context.l10n.matchScheduleNoTeamsAssigned,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      )
                    else
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ...sortedRedTeams.map((teamStr) => _buildMatchTeamDetailsCard(
                                    context: context,
                                    sheetContext: ctx,
                                    teamNumber: teamStr,
                                    displayMatchName: displayMatchName,
                                    allianceColor: isSingleAlliance
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.red.shade700,
                                    allianceSemanticsLabel: isSingleAlliance
                                        ? context.l10n.matchScheduleTeamCardSemanticsSingle(teamStr)
                                        : context.l10n.matchScheduleTeamCardSemanticsRed(teamStr),
                                    allNotes: notes,
                                    ruleset: ruleset,
                                  )),
                              ...sortedBlueTeams.map((teamStr) => _buildMatchTeamDetailsCard(
                                    context: context,
                                    sheetContext: ctx,
                                    teamNumber: teamStr,
                                    displayMatchName: displayMatchName,
                                    allianceColor: Colors.blue.shade700,
                                    allianceSemanticsLabel:
                                        context.l10n.matchScheduleTeamCardSemanticsBlue(teamStr),
                                    allNotes: notes,
                                    ruleset: ruleset,
                                  )),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMatchTeamDetailsCard({
    required BuildContext context,
    required BuildContext sheetContext,
    required String teamNumber,
    required String displayMatchName,
    required Color allianceColor,
    required String allianceSemanticsLabel,
    required List<IncidentNote> allNotes,
    required GameRuleset ruleset,
  }) {
    final teamUpper = teamNumber.trim().toUpperCase();
    final teamNotes = allNotes.where((n) => n.teamNumber.trim().toUpperCase() == teamUpper).toList();

    const severityOrder = ['major', 'disabled', 'minor', 'inspection', 'general'];
    final Map<({String severity, String? ruleCode}), int> violationCounts = {};

    for (final note in teamNotes) {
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
        final sevDiff = severityOrder.indexOf(a.key.severity).compareTo(severityOrder.indexOf(b.key.severity));
        if (sevDiff != 0) return sevDiff;
        if (a.key.ruleCode != null && b.key.ruleCode == null) return -1;
        if (a.key.ruleCode == null && b.key.ruleCode != null) return 1;
        final countDiff = b.value.compareTo(a.value);
        if (countDiff != 0) return countDiff;
        return (a.key.ruleCode ?? '').compareTo(b.key.ruleCode ?? '');
      });

    return Semantics(
      key: ValueKey('match_team_$teamNumber'),
      container: true,
      label: allianceSemanticsLabel,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: allianceColor.withValues(alpha: 0.3),
          ),
        ),
        child: _MatchTeamCardLayout(
          textDirection: Directionality.of(context),
          children: [
            ExcludeSemantics(
              child: _buildTeamPill(teamNumber, allianceColor),
            ),
            FilledButton.tonalIcon(
              key: ValueKey('add_note_$teamNumber'),
              onPressed: () {
                Navigator.pop(sheetContext);
                showModalBottomSheet(
                  context: context,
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
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            if (teamNotes.isEmpty)
              Text(
                context.l10n.matchScheduleNoNotesLogged,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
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
              ),
          ],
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
}

class _MatchTeamCardParentData extends ContainerBoxParentData<RenderBox> {}

/// Lays out a match team details card with `[teamPill, addNoteButton, content]`.
///
/// When `teamPill` and `content` both fit on a single row beside `addNoteButton`,
/// `addNoteButton` is centered vertically in the card. When `content` needs more
/// width (for example, multiple violation pills), `addNoteButton` moves up beside
/// `teamPill` so `content` can wrap across the full card width underneath it.
class _MatchTeamCardLayout extends MultiChildRenderObjectWidget {
  final TextDirection textDirection;

  const _MatchTeamCardLayout({
    required this.textDirection,
    required super.children,
  }) : assert(children.length == 3);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMatchTeamCardLayout(
      textDirection: textDirection,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMatchTeamCardLayout renderObject,
  ) {
    renderObject.textDirection = textDirection;
  }
}

class _RenderMatchTeamCardLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MatchTeamCardParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MatchTeamCardParentData> {
  static const double _horizontalSpacing = 12.0;
  static const double _verticalSpacing = 8.0;

  TextDirection _textDirection;

  _RenderMatchTeamCardLayout({
    required TextDirection textDirection,
  }) : _textDirection = textDirection;

  TextDirection get textDirection => _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MatchTeamCardParentData) {
      child.parentData = _MatchTeamCardParentData();
    }
  }

  (RenderBox teamPill, RenderBox addNoteButton, RenderBox content) _children() {
    final teamPill = firstChild!;
    final addNoteButton = childAfter(teamPill)!;
    final content = childAfter(addNoteButton)!;
    assert(childAfter(content) == null);
    return (teamPill, addNoteButton, content);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final (teamPill, addNoteButton, content) = _children();
    final hasBoundedWidth = constraints.hasBoundedWidth;
    final maxWidth = constraints.maxWidth;

    final addNoteSize = addNoteButton.getDryLayout(BoxConstraints(maxWidth: maxWidth));
    final teamPillSize = teamPill.getDryLayout(BoxConstraints(maxWidth: maxWidth));

    final sideWidth = hasBoundedWidth
        ? math.max(0.0, maxWidth - addNoteSize.width - _horizontalSpacing)
        : double.infinity;
    final singleLineContentSize = content.getDryLayout(const BoxConstraints());
    final fitsBesideButton =
        sideWidth > 0 &&
        teamPillSize.width <= sideWidth &&
        singleLineContentSize.width <= sideWidth;

    if (fitsBesideButton) {
      final contentSize = content.getDryLayout(BoxConstraints(maxWidth: sideWidth));
      final leftHeight = teamPillSize.height + _verticalSpacing + contentSize.height;
      final totalHeight = math.max(leftHeight, addNoteSize.height);
      final width = hasBoundedWidth
          ? maxWidth
          : math.max(teamPillSize.width, contentSize.width) +
              _horizontalSpacing +
              addNoteSize.width;
      return constraints.constrain(Size(width, totalHeight));
    }

    final contentSize = content.getDryLayout(BoxConstraints(maxWidth: maxWidth));
    final width = hasBoundedWidth
        ? maxWidth
        : math.max(
            teamPillSize.width + _horizontalSpacing + addNoteSize.width,
            contentSize.width,
          );
    if (teamPillSize.width + _horizontalSpacing + addNoteSize.width <= width) {
      final topRowHeight = math.max(teamPillSize.height, addNoteSize.height);
      final totalHeight = topRowHeight + _verticalSpacing + contentSize.height;
      return constraints.constrain(Size(width, totalHeight));
    }

    final totalHeight =
        teamPillSize.height +
        _verticalSpacing +
        addNoteSize.height +
        _verticalSpacing +
        contentSize.height;
    return constraints.constrain(Size(width, totalHeight));
  }

  @override
  void performLayout() {
    final (teamPill, addNoteButton, content) = _children();
    final hasBoundedWidth = constraints.hasBoundedWidth;
    final maxWidth = constraints.maxWidth;

    addNoteButton.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    teamPill.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    final addNoteSize = addNoteButton.size;
    final teamPillSize = teamPill.size;

    final sideWidth = hasBoundedWidth
        ? math.max(0.0, maxWidth - addNoteSize.width - _horizontalSpacing)
        : double.infinity;
    final singleLineContentSize = content.getDryLayout(const BoxConstraints());
    final fitsBesideButton =
        sideWidth > 0 &&
        teamPillSize.width <= sideWidth &&
        singleLineContentSize.width <= sideWidth;

    final isRtl = _textDirection == TextDirection.rtl;
    final teamPillParentData = teamPill.parentData! as _MatchTeamCardParentData;
    final addNoteParentData = addNoteButton.parentData! as _MatchTeamCardParentData;
    final contentParentData = content.parentData! as _MatchTeamCardParentData;

    if (fitsBesideButton) {
      content.layout(BoxConstraints(maxWidth: sideWidth), parentUsesSize: true);
      final contentSize = content.size;
      final leftHeight = teamPillSize.height + _verticalSpacing + contentSize.height;
      final totalHeight = math.max(leftHeight, addNoteSize.height);
      final width = hasBoundedWidth
          ? maxWidth
          : math.max(teamPillSize.width, contentSize.width) +
              _horizontalSpacing +
              addNoteSize.width;
      size = constraints.constrain(Size(width, totalHeight));

      final leftStartY = (size.height - leftHeight) / 2.0;
      final teamPillY = leftStartY;
      final contentY = leftStartY + teamPillSize.height + _verticalSpacing;
      final addNoteY = (size.height - addNoteSize.height) / 2.0;

      final teamPillX = isRtl ? size.width - teamPillSize.width : 0.0;
      final contentX = isRtl ? size.width - contentSize.width : 0.0;
      final addNoteX = isRtl ? 0.0 : size.width - addNoteSize.width;

      teamPillParentData.offset = Offset(teamPillX, teamPillY);
      addNoteParentData.offset = Offset(addNoteX, addNoteY);
      contentParentData.offset = Offset(contentX, contentY);
      return;
    }

    content.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    final contentSize = content.size;
    final width = hasBoundedWidth
        ? maxWidth
        : math.max(
            teamPillSize.width + _horizontalSpacing + addNoteSize.width,
            contentSize.width,
          );

    if (teamPillSize.width + _horizontalSpacing + addNoteSize.width <= width) {
      final topRowHeight = math.max(teamPillSize.height, addNoteSize.height);
      final totalHeight = topRowHeight + _verticalSpacing + contentSize.height;
      size = constraints.constrain(Size(width, totalHeight));

      final teamPillY = (topRowHeight - teamPillSize.height) / 2.0;
      final addNoteY = (topRowHeight - addNoteSize.height) / 2.0;
      final contentY = topRowHeight + _verticalSpacing;

      final teamPillX = isRtl ? size.width - teamPillSize.width : 0.0;
      final addNoteX = isRtl ? 0.0 : size.width - addNoteSize.width;
      final contentX = isRtl ? size.width - contentSize.width : 0.0;

      teamPillParentData.offset = Offset(teamPillX, teamPillY);
      addNoteParentData.offset = Offset(addNoteX, addNoteY);
      contentParentData.offset = Offset(contentX, contentY);
      return;
    }

    final addNoteY = teamPillSize.height + _verticalSpacing;
    final contentY = addNoteY + addNoteSize.height + _verticalSpacing;
    final totalHeight = contentY + contentSize.height;
    size = constraints.constrain(Size(width, totalHeight));

    final teamPillX = isRtl ? size.width - teamPillSize.width : 0.0;
    final addNoteX = isRtl ? size.width - addNoteSize.width : 0.0;
    final contentX = isRtl ? size.width - contentSize.width : 0.0;

    teamPillParentData.offset = Offset(teamPillX, 0.0);
    addNoteParentData.offset = Offset(addNoteX, addNoteY);
    contentParentData.offset = Offset(contentX, contentY);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final (teamPill, addNoteButton, content) = _children();
    return math.max(
      teamPill.getMinIntrinsicWidth(double.infinity),
      math.max(
        addNoteButton.getMinIntrinsicWidth(double.infinity),
        content.getMinIntrinsicWidth(double.infinity),
      ),
    );
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final (teamPill, addNoteButton, content) = _children();
    return math.max(
          teamPill.getMaxIntrinsicWidth(double.infinity),
          content.getMaxIntrinsicWidth(double.infinity),
        ) +
        _horizontalSpacing +
        addNoteButton.getMaxIntrinsicWidth(double.infinity);
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    return getDryLayout(BoxConstraints(maxWidth: width)).height;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    return getDryLayout(BoxConstraints(maxWidth: width)).height;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
