import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../database/app_database.dart';
import '../models/note_edit_entry.dart';
import '../services/photo_constants.dart';
import '../services/photo_picker_service.dart';
import '../state/incident_controller.dart';
import '../widgets/escalation_recommendation_banner.dart';
import '../widgets/for_judges_badge.dart';
import '../widgets/note_edit_history_sheet.dart';
import '../widgets/note_photo_strip.dart';
import '../widgets/note_photo_viewer_dialog.dart';
import '../widgets/severity_badge.dart';
import '../widgets/rule_selection_sheet.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../event_selection/state/event_controller.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/models/rule_model.dart';
import '../../teams/state/team_controller.dart';
import '../../matches/state/match_controller.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/violation_warning_utils.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../../core/widgets/sheet_drag_handle.dart';

class IncidentLoggerScreen extends StatefulWidget {
  final bool showAppBar;

  const IncidentLoggerScreen({
    super.key,
    this.showAppBar = true,
  });

  @override
  State<IncidentLoggerScreen> createState() => _IncidentLoggerScreenState();
}

class _IncidentLoggerScreenState extends State<IncidentLoggerScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _onlyForJudges = false;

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
        final settings = ref.watch(syncSettingsProvider);
        final activeEventAsync = ref.watch(activeEventProvider);
        final isEventShared = activeEventAsync.value?.isShared ?? false;
        final localDeviceId = settings.deviceId.trim();
        final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
        final season = activeEventAsync.value?.season ?? '2026-2027';
        final ruleset = getGameRuleset(
          program,
          season,
          locale: Localizations.maybeLocaleOf(context),
        );

        return Scaffold(
          appBar: widget.showAppBar
              ? RoboRefAppBar(
                  title: Text(
                    context.l10n.workspaceTitleNotes,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    IconButton(
                      icon: settings.isSyncing
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Theme.of(context).appBarTheme.foregroundColor,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.refresh),
                      tooltip: context.l10n.workspaceSyncNotesTooltip,
                      onPressed: settings.isSyncing
                          ? null
                          : () {
                              ref.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(context.l10n.incidentsSyncingNetwork), duration: const Duration(seconds: 1)),
                              );
                            },
                    ),
                  ],
                )
              : null,
      body: Column(
        children: [
          // Search / Filter bar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: context.l10n.incidentsSearchHint,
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
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Builder(
                  builder: (context) {
                    final colorScheme = Theme.of(context).colorScheme;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: FilterChip(
                            key: const ValueKey('notes_filter_all'),
                            label: Text(context.l10n.commonAll),
                            selected: !_onlyForJudges,
                            onSelected: (_) => setState(() => _onlyForJudges = false),
                            showCheckmark: false,
                            backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                            selectedColor: colorScheme.primaryContainer,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: !_onlyForJudges
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface,
                              fontWeight: !_onlyForJudges ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: FilterChip(
                            key: const ValueKey('notes_filter_for_judges'),
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ExcludeSemantics(
                                  child: Icon(
                                    Icons.gavel,
                                    size: 14,
                                    color: _onlyForJudges
                                        ? colorScheme.onPrimaryContainer
                                        : colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(context.l10n.incidentsFilterForJudges),
                              ],
                            ),
                            selected: _onlyForJudges,
                            onSelected: (selected) => setState(() => _onlyForJudges = selected),
                            showCheckmark: false,
                            backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                            selectedColor: colorScheme.primaryContainer,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: _onlyForJudges
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface,
                              fontWeight: _onlyForJudges ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),

          // Incident Notes List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await ref.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);
              },
              child: notesAsync.when(
                skipLoadingOnReload: true,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) => LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Center(child: Text(context.l10n.incidentsErrorLoading('$err'))),
                    ),
                  ),
                ),
                data: (notes) {
                  final filtered = notes.where((note) {
                    if (_onlyForJudges && !note.forJudges) return false;
                    if (_searchQuery.isEmpty) return true;
                    final matchQuery = note.matchId?.toLowerCase().contains(_searchQuery) ?? false;
                    final teamQuery = note.teamNumber.toLowerCase().contains(_searchQuery);
                    final notesQuery = note.notes.toLowerCase().contains(_searchQuery);
                    final rulesQuery = note.ruleCodesJson.toLowerCase().contains(_searchQuery);
                    return teamQuery || matchQuery || notesQuery || rulesQuery;
                  }).toList();

                  if (filtered.isEmpty) {
                    final emptyMessage = _searchQuery.isNotEmpty
                        ? context.l10n.incidentsNoMatchingNotes
                        : (_onlyForJudges
                            ? context.l10n.incidentsNoJudgeNotes
                            : context.l10n.incidentsEmptyTournament);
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
                                  Symbols.note_stack,
                                  size: 64,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  emptyMessage,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    fontSize: 16,
                                  ),
                                ),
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
                    final note = filtered[index];
                    List<dynamic> ruleCodes = [];
                    try {
                      ruleCodes = jsonDecode(note.ruleCodesJson);
                    } catch (_) {}
                    final editHistory = parseNoteEditHistory(note.editHistoryJson);
                    final canReportNote =
                        isEventShared && note.deviceId.trim() != localDeviceId;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).colorScheme.primaryContainer,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          note.teamNumber,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context).colorScheme.onPrimaryContainer,
                                          ),
                                        ),
                                      ),
                                      if (note.matchId != null && note.matchId!.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Text(
                                          formatMatchShortName(note.matchId!),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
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
                            const SizedBox(height: 8),
                            if (ruleCodes.isNotEmpty) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: ruleCodes.map((rule) {
                                  final ruleStr = rule.toString();
                                  final matchedRule = ruleset.findRule(ruleStr);
                                  final summary = matchedRule?.summary;
                                  final displayText = summary != null ? '${matchedRule!.code} $summary' : ruleStr;
                                  return Tooltip(
                                    excludeFromSemantics: true,
                                    message: summary != null ? '${matchedRule!.code}: $summary' : ruleStr,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
                                        border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        displayText,
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.primary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 6),
                            ],
                            if (note.notes.isNotEmpty)
                              Text(
                                note.notes,
                                style: const TextStyle(fontSize: 14),
                              ),
                            NotePhotoStrip(note: note),
                            const SizedBox(height: 8),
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
                                        tooltip: context.l10n.incidentsEditHistoryTooltip,
                                        onPressed: () => NoteEditHistorySheet.show(context, note: note),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 18),
                                      tooltip: context.l10n.incidentsEditNoteTooltip,
                                      onPressed: () => _showEditIncidentDialog(context, note),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                                      tooltip: context.l10n.incidentsDeleteNoteTooltip,
                                      onPressed: () => _confirmDelete(context, ref, note.id),
                                    ),
                                    if (canReportNote)
                                      PopupMenuButton<String>(
                                        key: ValueKey('note_more_menu_${note.id}'),
                                        icon: const Icon(Icons.more_vert, size: 18),
                                        tooltip: context.l10n.incidentsMoreOptionsTooltip,
                                        onSelected: (value) {
                                          if (value == 'report') {
                                            _confirmReport(context, ref, note);
                                          }
                                        },
                                        itemBuilder: (menuContext) => [
                                          PopupMenuItem<String>(
                                            key: ValueKey('note_report_content_${note.id}'),
                                            value: 'report',
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const ExcludeSemantics(
                                                  child: Icon(Icons.flag_outlined, size: 18),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(menuContext.l10n.incidentsReportContentAction),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ],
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddIncidentDialog(context),
        icon: const Icon(Symbols.note_stack_add),
        label: Text(context.l10n.commonAddNote),
      ),
    );
      },
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.incidentsDeleteNoteTitle),
        content: Text(ctx.l10n.incidentsDeleteNoteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.commonCancel)),
          TextButton(
            onPressed: () {
              ref.read(incidentControllerProvider.notifier).deleteNote(id);
              Navigator.pop(ctx);
            },
            child: Text(ctx.l10n.commonDelete, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _confirmReport(BuildContext context, WidgetRef ref, IncidentNote note) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.incidentsReportContentTitle),
        content: Text(ctx.l10n.incidentsReportContentConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('report_content_confirm_button'),
            onPressed: () async {
              Navigator.pop(ctx);
              final added = await ref
                  .read(incidentControllerProvider.notifier)
                  .reportNote(note.id);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    added
                        ? context.l10n.incidentsReportContentSuccessSnackbar
                        : context.l10n.incidentsReportContentAlreadyReportedSnackbar,
                  ),
                  duration: const Duration(seconds: 3),
                ),
              );
            },
            child: Text(ctx.l10n.incidentsReportContentConfirmButton),
          ),
        ],
      ),
    );
  }

  void _showAddIncidentDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => const AddIncidentSheet(),
    );
  }

  void _showEditIncidentDialog(BuildContext context, IncidentNote note) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => AddIncidentSheet(existingNote: note),
    );
  }
}

class _EditablePhotoItem {
  final String id;
  final Uint8List? bytes;
  final String mimeType;
  final bool isExisting;
  final bool serverExpired;

  const _EditablePhotoItem({
    required this.id,
    this.bytes,
    this.mimeType = 'image/jpeg',
    this.isExisting = false,
    this.serverExpired = false,
  });
}

const int kMaxMostCommonRuleViolations = 6;
const int kMinMostCommonRuleViolations = 2;

/// Ranks candidate rules for the "Most Common Rule Violations" section:
/// 1. Rules already logged at the current event (highest frequency first).
/// 2. Default most-common rules configured for [ruleset]'s season and program.
/// 3. Remaining rules from [ruleset] in manual order.
@visibleForTesting
List<RuleModel> rankMostCommonRules({
  required GameRuleset ruleset,
  Map<String, int> eventRuleCounts = const {},
}) {
  final List<RuleModel> allRankedRules = [];
  if (eventRuleCounts.isNotEmpty) {
    final sortedCodes = eventRuleCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    for (final entry in sortedCodes) {
      final r = ruleset.findRule(entry.key);
      if (r != null && !allRankedRules.contains(r)) {
        allRankedRules.add(r);
      }
    }
  }

  final defaultCandidateCodes = ruleset.defaultCommonRuleCodes.isNotEmpty
      ? ruleset.defaultCommonRuleCodes
      : kFallbackDefaultCommonRuleCodes;
  for (final code in defaultCandidateCodes) {
    final r = ruleset.findRule(code);
    if (r != null && !allRankedRules.contains(r)) {
      allRankedRules.add(r);
    }
  }

  for (final r in ruleset.rules) {
    if (!allRankedRules.contains(r)) {
      allRankedRules.add(r);
    }
  }

  return allRankedRules;
}

/// Computes the rendered height of a [Wrap] containing the first [count]
/// rule chips given their laid-out [chipSizes] and available [maxWidth].
@visibleForTesting
double computeRuleChipsWrapHeight(
  List<Size> chipSizes,
  int count, {
  required double maxWidth,
  double spacing = 6.0,
  double runSpacing = 6.0,
}) {
  final limit = count.clamp(0, chipSizes.length);
  if (limit <= 0) return 0.0;

  double totalHeight = 0.0;
  double currentRunWidth = 0.0;
  double currentRunHeight = 0.0;
  int itemsInRun = 0;
  int runCount = 0;

  for (int i = 0; i < limit; i++) {
    final size = chipSizes[i];
    final nextWidth = itemsInRun == 0 ? size.width : currentRunWidth + spacing + size.width;
    if (itemsInRun > 0 && nextWidth > maxWidth) {
      if (runCount > 0) {
        totalHeight += runSpacing;
      }
      totalHeight += currentRunHeight;
      runCount++;
      currentRunWidth = size.width;
      currentRunHeight = size.height;
      itemsInRun = 1;
    } else {
      currentRunWidth = nextWidth;
      if (size.height > currentRunHeight) {
        currentRunHeight = size.height;
      }
      itemsInRun++;
    }
  }

  if (itemsInRun > 0) {
    if (runCount > 0) {
      totalHeight += runSpacing;
    }
    totalHeight += currentRunHeight;
  }

  return totalHeight;
}

/// Computes the maximum number of rule chips (between [minCount] and [maxCount])
/// that fit within [availableWrapHeight] without causing the sheet to scroll.
@visibleForTesting
int computeOptimalRuleChipCount({
  required List<Size> chipSizes,
  required double maxWidth,
  required double availableWrapHeight,
  required int minCount,
  required int maxCount,
  double spacing = 6.0,
  double runSpacing = 6.0,
}) {
  if (chipSizes.isEmpty) return 0;
  final effectiveMax = maxCount.clamp(0, chipSizes.length);
  final effectiveMin = minCount.clamp(0, effectiveMax);
  if (effectiveMax <= effectiveMin) return effectiveMin;

  for (int count = effectiveMax; count >= effectiveMin; count--) {
    final wrapHeight = computeRuleChipsWrapHeight(
      chipSizes,
      count,
      maxWidth: maxWidth,
      spacing: spacing,
      runSpacing: runSpacing,
    );
    if (wrapHeight <= availableWrapHeight) {
      return count;
    }
  }
  return effectiveMin;
}

/// Computes vertical spacing around and between rule [FilterChip] rows,
/// compensating for the transparent vertical tap-target padding added by
/// [MaterialTapTargetSize.padded] on mobile while preserving full spacing
/// on desktop (`shrinkWrap`) and at large text scales.
@visibleForTesting
({double runSpacing, double headerToChipsSpacing, double chipsToButtonSpacing})
computeRuleChipVerticalSpacing({
  required MaterialTapTargetSize materialTapTargetSize,
  required TextScaler textScaler,
  VisualDensity visualDensity = VisualDensity.standard,
}) {
  final isPaddedTapTarget =
      materialTapTargetSize == MaterialTapTargetSize.padded;
  final densityDy = visualDensity.baseSizeAdjustment.dy;
  final effectiveTapTargetHeight = kMinInteractiveDimension + densityDy;
  // Rule FilterChips use 12sp text (~17dp line height at 1x) with 16dp vertical
  // chip padding and Material's 32dp minimum chip height.
  final estimatedChipVisualHeight = math.max(
    32.0 + densityDy / 2.0,
    textScaler.scale(17.0) + 16.0 + densityDy / 2.0,
  );
  final tapTargetVerticalPadding = isPaddedTapTarget
      ? (effectiveTapTargetHeight - estimatedChipVisualHeight)
          .clamp(0.0, 16.0)
      : 0.0;
  return (
    runSpacing: (6.0 - tapTargetVerticalPadding).clamp(0.0, 6.0),
    headerToChipsSpacing:
        (8.0 - tapTargetVerticalPadding / 2.0).clamp(0.0, 8.0),
    chipsToButtonSpacing:
        (10.0 - tapTargetVerticalPadding).clamp(0.0, 10.0),
  );
}

class _RuleChipMeasurementRequest {
  final List<({RuleModel rule, bool isSelected})> allCandidateChips;
  final List<({RuleModel rule, bool isSelected})> displayedChips;
  final double availableContentWidth;
  final double availableContentHeight;
  final int minCount;
  final int maxCount;
  final double runSpacing;

  const _RuleChipMeasurementRequest({
    required this.allCandidateChips,
    required this.displayedChips,
    required this.availableContentWidth,
    required this.availableContentHeight,
    required this.minCount,
    required this.maxCount,
    required this.runSpacing,
  });
}

class AddIncidentSheet extends ConsumerStatefulWidget {
  final String? initialMatch;
  final String? initialTeam;
  final IncidentNote? existingNote;

  const AddIncidentSheet({
    super.key,
    this.initialMatch,
    this.initialTeam,
    this.existingNote,
  });

  @override
  ConsumerState<AddIncidentSheet> createState() => _AddIncidentSheetState();
}

class _AddIncidentSheetState extends ConsumerState<AddIncidentSheet> {
  late final TextEditingController _teamController;
  late final TextEditingController _matchController;
  late final TextEditingController _notesController;

  String _severity = 'general';
  bool _forJudges = false;
  final Set<String> _selectedRules = {};
  final List<_EditablePhotoItem> _photos = [];
  bool _photosDirty = false;
  bool _isProcessingPhoto = false;
  String? _photoError;
  String? _teamError;
  bool _isConfirmingSave = false;
  String? _ruleError;
  int _teamFieldVersion = 0;

  final GlobalKey _topSectionKey = GlobalKey();
  final GlobalKey _chipsWrapKey = GlobalKey();
  final GlobalKey _bottomSectionKey = GlobalKey();
  final Map<String, Size> _measuredChipSizes = {};
  double? _chipSizeCacheWidth;
  double? _chipSizeCacheTextScale;
  VisualDensity? _chipSizeCacheVisualDensity;
  MaterialTapTargetSize? _chipSizeCacheTapTargetSize;
  int? _resolvedChipCount;
  bool _measurementScheduled = false;
  _RuleChipMeasurementRequest? _pendingMeasurement;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingNote;
    _teamController = TextEditingController(
      text: existing?.teamNumber ?? widget.initialTeam ?? '',
    );
    _matchController = TextEditingController(
      text: existing?.matchId ?? widget.initialMatch ?? '',
    );
    _notesController = TextEditingController(
      text: existing?.notes ?? '',
    );

    if (existing != null) {
      const validSeverities = {'general', 'minor', 'major', 'inspection', 'disabled'};
      final sev = existing.severity.trim().toLowerCase();
      _severity = validSeverities.contains(sev) ? sev : 'general';
      _forJudges = existing.forJudges;

      try {
        final decoded = jsonDecode(existing.ruleCodesJson);
        if (decoded is List) {
          for (final item in decoded) {
            final code = item.toString().trim();
            if (code.isNotEmpty) {
              _selectedRules.add(code);
            }
          }
        }
      } catch (_) {}

      final existingPhotoIds = parsePhotoIdsList(existing.photoIdsJson);
      if (existingPhotoIds.isNotEmpty) {
        for (final pid in existingPhotoIds) {
          _photos.add(_EditablePhotoItem(id: pid, isExisting: true));
        }
        Future.microtask(() => _loadExistingPhotos(existing.id, existingPhotoIds));
      }
    }
  }

  Future<void> _loadExistingPhotos(String noteId, List<String> orderedIds) async {
    try {
      final db = ref.read(databaseProvider);
      final rows = await db.getPhotosForNote(noteId);
      if (!mounted) return;
      final byId = {for (final r in rows) r.id: r};
      setState(() {
        for (int i = 0; i < _photos.length; i++) {
          final current = _photos[i];
          if (!current.isExisting) continue;
          final row = byId[current.id];
          if (row != null) {
            _photos[i] = _EditablePhotoItem(
              id: current.id,
              bytes: row.bytes,
              mimeType: row.mimeType,
              isExisting: true,
              serverExpired: row.serverExpired,
            );
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _handleAddPhotoTap() async {
    final remaining = kMaxPhotosPerNote - _photos.length;
    if (remaining <= 0) {
      if (mounted) {
        setState(() => _photoError = context.l10n.incidentsPhotoLimitReached(kMaxPhotosPerNote));
      }
      return;
    }

    if (_photoError != null) {
      setState(() => _photoError = null);
    }

    if (kIsWeb) {
      await _pickFromGallery(remaining);
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(sheetCtx.l10n.incidentsTakePhotoOption),
                onTap: () => Navigator.pop(sheetCtx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(sheetCtx.l10n.incidentsChooseFromLibraryOption),
                onTap: () => Navigator.pop(sheetCtx, 'gallery'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || choice == null) return;
    if (choice == 'camera') {
      await _pickFromCamera();
    } else if (choice == 'gallery') {
      await _pickFromGallery(remaining);
    }
  }

  Future<void> _pickFromCamera() async {
    setState(() => _isProcessingPhoto = true);
    try {
      final picker = ref.read(photoPickerServiceProvider);
      final picked = await picker.pickFromCamera();
      if (!mounted) return;
      if (picked != null && _photos.length < kMaxPhotosPerNote) {
        setState(() {
          _photos.add(
            _EditablePhotoItem(
              id: const Uuid().v4(),
              bytes: picked.bytes,
              mimeType: picked.mimeType,
              isExisting: false,
            ),
          );
          _photosDirty = true;
          _photoError = null;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _photoError = isCameraPermissionDeniedCode(e.code)
              ? context.l10n.incidentsCameraPermissionDeniedError
              : context.l10n.incidentsPhotoProcessingError;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = context.l10n.incidentsPhotoProcessingError);
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessingPhoto = false);
      }
    }
  }

  Future<void> _pickFromGallery(int maxCount) async {
    setState(() => _isProcessingPhoto = true);
    try {
      final picker = ref.read(photoPickerServiceProvider);
      final pickedList = await picker.pickFromGallery(maxCount: maxCount);
      if (!mounted) return;
      if (pickedList.isNotEmpty) {
        final exceededLimit = pickedList.length > maxCount;
        setState(() {
          for (final picked in pickedList) {
            if (_photos.length >= kMaxPhotosPerNote) break;
            _photos.add(
              _EditablePhotoItem(
                id: const Uuid().v4(),
                bytes: picked.bytes,
                mimeType: picked.mimeType,
                isExisting: false,
              ),
            );
          }
          _photosDirty = true;
          _photoError = exceededLimit ? context.l10n.incidentsPhotoLimitReached(kMaxPhotosPerNote) : null;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _photoError = isPhotoLibraryPermissionDeniedCode(e.code)
              ? context.l10n.incidentsPhotoLibraryPermissionDeniedError
              : context.l10n.incidentsPhotoProcessingError;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = context.l10n.incidentsPhotoProcessingError);
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessingPhoto = false);
      }
    }
  }

  void _openPreviewForPhoto(String photoId) {
    final loadedBytes = <Uint8List>[];
    int targetIndex = 0;
    for (final item in _photos) {
      final bytes = item.bytes;
      if (bytes != null && bytes.isNotEmpty) {
        if (item.id == photoId) {
          targetIndex = loadedBytes.length;
        }
        loadedBytes.add(bytes);
      }
    }
    if (loadedBytes.isNotEmpty) {
      NotePhotoViewerDialog.show(context, photos: loadedBytes, initialIndex: targetIndex);
    }
  }

  Widget _buildInlineErrorBanner(
    BuildContext context, {
    required Key key,
    required String message,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: key,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.error_outline,
                size: 18,
                color: colorScheme.onErrorContainer,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatMultipleViolationWarningMessage(
    BuildContext context,
    SameMatchViolationConflict conflict,
  ) {
    if (!conflict.hasConflict) return '';
    final l10n = context.l10n;
    final ruleCodes = conflict.formattedRuleCodes;
    final pendingLabel = localizeSeverity(context, conflict.pendingSeverity);
    if (conflict.existingMinorCount > 0 && conflict.existingMajorCount > 0) {
      return l10n.incidentsMultipleViolationBothExistingBody(
        conflict.teamNumber,
        conflict.existingMinorCount,
        conflict.existingMajorCount,
        ruleCodes,
        conflict.matchDisplayName,
        pendingLabel,
      );
    }
    final hasExistingMinor = conflict.existingMinorCount > 0;
    final existingCount = hasExistingMinor
        ? conflict.existingMinorCount
        : conflict.existingMajorCount;
    final existingLabel =
        localizeSeverity(context, hasExistingMinor ? 'minor' : 'major');
    return l10n.incidentsMultipleViolationExistingBody(
      conflict.teamNumber,
      existingCount,
      existingLabel,
      ruleCodes,
      conflict.matchDisplayName,
      pendingLabel,
    );
  }

  Future<bool?> _confirmMultipleViolationWarning(
    SameMatchViolationConflict conflict,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final warningColor =
            isDark ? const Color(0xFFFFCC80) : const Color(0xFF9A3412);
        return AlertDialog(
          key: const ValueKey('multiple_violation_warning_dialog'),
          title: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: warningColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dialogContext.l10n.incidentsMultipleViolationWarningTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Text(
              _formatMultipleViolationWarningMessage(dialogContext, conflict),
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('multiple_violation_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.commonCancel),
            ),
            FilledButton(
              key: const ValueKey('multiple_violation_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                dialogContext.l10n.incidentsMultipleViolationSaveAnywayButton,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _teamController.dispose();
    _matchController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _chipCacheKey(RuleModel rule, bool isSelected) {
    final label = rule.title.isNotEmpty ? '${rule.code} ${rule.title}' : rule.code;
    return '${isSelected ? '1' : '0'}|$label';
  }

  void _scheduleChipCountMeasurement(_RuleChipMeasurementRequest request) {
    _pendingMeasurement = request;
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      final currentRequest = _pendingMeasurement;
      _pendingMeasurement = null;
      if (!mounted || currentRequest == null) return;
      if (!currentRequest.availableContentHeight.isFinite ||
          currentRequest.maxCount <= currentRequest.minCount) {
        return;
      }

      final topBox = _topSectionKey.currentContext?.findRenderObject() as RenderBox?;
      final bottomBox = _bottomSectionKey.currentContext?.findRenderObject() as RenderBox?;
      final wrapRender = _chipsWrapKey.currentContext?.findRenderObject();
      if (topBox == null || !topBox.hasSize || bottomBox == null || !bottomBox.hasSize) {
        return;
      }
      if (wrapRender is! RenderWrap || !wrapRender.hasSize) {
        return;
      }

      // Record exact rendered sizes of all currently displayed chips.
      RenderBox? child = wrapRender.firstChild;
      int idx = 0;
      while (child != null && idx < currentRequest.displayedChips.length) {
        if (child.hasSize) {
          final item = currentRequest.displayedChips[idx];
          _measuredChipSizes[_chipCacheKey(item.rule, item.isSelected)] = child.size;
        }
        child = wrapRender.childAfter(child);
        idx++;
      }

      // Compute exact Wrap height for each candidate count using measured chip sizes.
      final List<Size> candidateSizes = [];
      for (final item in currentRequest.allCandidateChips) {
        final size = _measuredChipSizes[_chipCacheKey(item.rule, item.isSelected)];
        if (size == null) return;
        candidateSizes.add(size);
      }

      final availableWrapHeight =
          currentRequest.availableContentHeight - topBox.size.height - bottomBox.size.height;

      final optimalCount = computeOptimalRuleChipCount(
        chipSizes: candidateSizes,
        maxWidth: currentRequest.availableContentWidth,
        availableWrapHeight: availableWrapHeight,
        minCount: currentRequest.minCount,
        maxCount: currentRequest.maxCount,
        spacing: 6.0,
        runSpacing: currentRequest.runSpacing,
      );

      if (optimalCount != currentRequest.displayedChips.length) {
        setState(() {
          _resolvedChipCount = optimalCount;
        });
      } else {
        _resolvedChipCount = optimalCount;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final registeredTeams = ref.watch(activeTournamentTeamsProvider).value ?? [];
    final tournamentMatches = ref.watch(activeTournamentMatchesProvider).value ?? [];
    final tournamentNotes = ref.watch(activeTournamentNotesProvider).value ?? [];
    final settings = ref.watch(syncSettingsProvider);
    final activeEventAsync = ref.watch(activeEventProvider);
    final escalateThreshold = ref.watch(activeEventEscalateToDqThresholdProvider);
    final currentTeam = _teamController.text.trim();
    final priorMinorCountsByRule = countTeamMinorViolationsByRule(
      tournamentNotes,
      teamNumber: currentTeam,
      excludeNoteId: widget.existingNote?.id,
    );
    final pendingEscalation = evaluatePendingNoteEscalationByRule(
      priorMinorCountsByRule: priorMinorCountsByRule,
      selectedRuleCodes: _selectedRules,
      selectedSeverity: _severity,
      threshold: escalateThreshold,
    );

        final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
        final season = activeEventAsync.value?.season ?? '2026-2027';
        final ruleset = getGameRuleset(
          program,
          season,
          locale: Localizations.maybeLocaleOf(context),
        );

        final teamNumbers = registeredTeams.map((t) => t.teamNumber).toList()..sort(compareTeamNumbers);
        final matchNames = tournamentMatches.map((m) => formatMatchShortName(m.name)).toList();

        // Calculate most commonly selected rules from the event so far
        final Map<String, int> ruleCounts = {};
        for (final note in tournamentNotes) {
          try {
            final codes = jsonDecode(note.ruleCodesJson);
            if (codes is List) {
              for (final c in codes) {
                final clean = c.toString().replaceAll(RegExp(r'[<>]'), '').trim().toUpperCase();
                if (clean.isNotEmpty) {
                  ruleCounts[clean] = (ruleCounts[clean] ?? 0) + 1;
                }
              }
            }
          } catch (_) {}
        }

        // Calculate all candidate rules ranked by event frequency first, then default candidate rules, then full ruleset
        final allRankedRules = rankMostCommonRules(
          ruleset: ruleset,
          eventRuleCounts: ruleCounts,
        );

        // Build list of all selected rule models (no limit)
        final List<RuleModel> selectedRuleModels = [];
        for (final code in _selectedRules) {
          final r = ruleset.findRule(code);
          if (r != null) {
            if (!selectedRuleModels.contains(r)) {
              selectedRuleModels.add(r);
            }
          } else {
            selectedRuleModels.add(RuleModel(
              code: code.startsWith('<') ? code : '<$code>',
              title: '',
              description: '',
              group: 'Custom',
            ));
          }
        }

        // Candidate unselected chips: up to (kMaxMostCommonRuleViolations - selected.length),
        // dynamically reduced to fit the screen without scrolling (minimum kMinMostCommonRuleViolations).
        final int maxUnselectedCount =
            (kMaxMostCommonRuleViolations - selectedRuleModels.length)
                .clamp(0, kMaxMostCommonRuleViolations);
        final List<RuleModel> unselectedRuleModels = allRankedRules
            .where((r) => !_selectedRules.contains(r.code) &&
                          !_selectedRules.contains(r.cleanCode) &&
                          !_selectedRules.contains(r.formattedCode))
            .take(maxUnselectedCount)
            .toList();

        // All candidate chips in priority order (all selected rules first, then most common unselected)
        final allCandidateChips = [
          ...selectedRuleModels.map((r) => (rule: r, isSelected: true)),
          ...unselectedRuleModels.map((r) => (rule: r, isSelected: false)),
        ];

        // Extract teams involved in the selected match if any
        final matchedMatches = findMatchingMatches(tournamentMatches, _matchController.text);
        final List<String> matchTeams = collectAssignedTeamsForMatches(matchedMatches);

        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final scaledChipFontSize = MediaQuery.textScalerOf(context).scale(12.0);
        final screenWidth = MediaQuery.sizeOf(context).width;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final visualDensity = theme.visualDensity;
        final tapTargetSize = theme.materialTapTargetSize;
        final ruleChipSpacing = computeRuleChipVerticalSpacing(
          materialTapTargetSize: tapTargetSize,
          textScaler: MediaQuery.textScalerOf(context),
          visualDensity: visualDensity,
        );
        final requiresRule = severityRequiresRuleViolation(_severity);

        return LayoutBuilder(
          builder: (context, outerConstraints) {
            final effectiveWidth = outerConstraints.maxWidth.isFinite
                ? math.min(screenWidth, outerConstraints.maxWidth)
                : screenWidth;
            final useWrappedNoteTypeSelector = textScale > 1.2 || effectiveWidth < 380;
            final availableContentWidth =
                (outerConstraints.maxWidth - 32.0).clamp(0.0, double.infinity);
            final availableContentHeight = outerConstraints.maxHeight.isFinite
                ? (outerConstraints.maxHeight - 32.0).clamp(0.0, double.infinity)
                : double.infinity;

            final cacheInvalid = _chipSizeCacheWidth == null ||
                (_chipSizeCacheWidth! - availableContentWidth).abs() > 0.1 ||
                _chipSizeCacheTextScale == null ||
                (_chipSizeCacheTextScale! - scaledChipFontSize).abs() > 0.01 ||
                _chipSizeCacheVisualDensity != visualDensity ||
                _chipSizeCacheTapTargetSize != tapTargetSize;
            if (cacheInvalid) {
              _measuredChipSizes.clear();
              _chipSizeCacheWidth = availableContentWidth;
              _chipSizeCacheTextScale = scaledChipFontSize;
              _chipSizeCacheVisualDensity = visualDensity;
              _chipSizeCacheTapTargetSize = tapTargetSize;
            }

            final int maxCount = allCandidateChips.length;
            final int minCount = math
                .max(kMinMostCommonRuleViolations, selectedRuleModels.length)
                .clamp(0, maxCount);

            final int displayCount;
            if (!availableContentHeight.isFinite || maxCount <= minCount) {
              displayCount = maxCount;
            } else {
              final currentCount = (_resolvedChipCount ?? maxCount).clamp(minCount, maxCount);
              final hasUncachedHiddenChip = allCandidateChips.skip(currentCount).any(
                    (item) => !_measuredChipSizes.containsKey(_chipCacheKey(item.rule, item.isSelected)),
                  );
              displayCount = hasUncachedHiddenChip ? maxCount : currentCount;
            }

            final visibleRuleChips = allCandidateChips.take(displayCount).toList();

            if (availableContentHeight.isFinite && maxCount > minCount) {
              _scheduleChipCountMeasurement(
                _RuleChipMeasurementRequest(
                  allCandidateChips: allCandidateChips,
                  displayedChips: visibleRuleChips,
                  availableContentWidth: availableContentWidth,
                  availableContentHeight: availableContentHeight,
                  minCount: minCount,
                  maxCount: maxCount,
                  runSpacing: ruleChipSpacing.runSpacing,
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      key: _topSectionKey,
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SheetDragHandle(color: Colors.grey.shade300),
                        const SizedBox(height: 12),
                        Text(
                          widget.existingNote != null
                              ? context.l10n.incidentsEditNoteTitle
                              : context.l10n.incidentsNewNoteTitle,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Team Autocomplete
                    Expanded(
                      child: Autocomplete<String>(
                        key: ValueKey('team_autocomplete_$_teamFieldVersion'),
                        initialValue: TextEditingValue(text: _teamController.text),
                        optionsBuilder: (TextEditingValue textEditingValue) {
                          if (textEditingValue.text.isEmpty) {
                            if (matchTeams.isNotEmpty) {
                              return matchTeams;
                            }
                            return teamNumbers.take(15);
                          }
                          final query = textEditingValue.text.toLowerCase();
                          final filtered = teamNumbers.where((String option) {
                            return option.toLowerCase().contains(query);
                          }).toList();
                          if (matchTeams.isNotEmpty) {
                            filtered.sort((a, b) {
                              final aInMatch = matchTeams.contains(a);
                              final bInMatch = matchTeams.contains(b);
                              if (aInMatch && !bInMatch) return -1;
                              if (!aInMatch && bInMatch) return 1;
                              return compareTeamNumbers(a, b);
                            });
                          } else {
                            filtered.sort(compareTeamNumbers);
                          }
                          return filtered;
                        },
                        onSelected: (String selection) {
                          _teamController.text = selection;
                          setState(() {
                            if (_teamError != null && selection.trim().isNotEmpty) {
                              _teamError = null;
                            }
                          });
                        },
                        fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                          final errorColor = Theme.of(context).colorScheme.error;
                          return TextField(
                            controller: controller,
                            focusNode: focusNode,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: context.l10n.incidentsTeamNumberLabel,
                              hintText: context.l10n.incidentsTeamNumberHint,
                              border: const OutlineInputBorder(),
                              enabledBorder: _teamError != null
                                  ? OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: errorColor,
                                        width: 1.5,
                                      ),
                                    )
                                  : null,
                              focusedBorder: _teamError != null
                                  ? OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                        color: errorColor,
                                        width: 2,
                                      ),
                                    )
                                  : null,
                              labelStyle: _teamError != null
                                  ? TextStyle(color: errorColor)
                                  : null,
                              isDense: true,
                            ),
                            onChanged: (v) {
                              _teamController.text = v;
                              setState(() {
                                if (_teamError != null && v.trim().isNotEmpty) {
                                  _teamError = null;
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Match Autocomplete
                    Expanded(
                      child: Autocomplete<String>(
                        key: const ValueKey('match_autocomplete'),
                        initialValue: TextEditingValue(text: _matchController.text),
                        optionsBuilder: (TextEditingValue textEditingValue) {
                          if (textEditingValue.text.isEmpty) {
                            return matchNames.take(15);
                          }
                          final query = textEditingValue.text.trim().toLowerCase();
                          final cleanQuery = query.replaceAll(' ', '');
                          return matchNames.where((String option) {
                            final optLower = option.toLowerCase();
                            final optShort = getMatchShortCode(option).toLowerCase();
                            return optLower.contains(query) ||
                                optShort.contains(query) ||
                                optLower.replaceAll(' ', '').contains(cleanQuery) ||
                                optShort.replaceAll(' ', '').contains(cleanQuery);
                          });
                        },
                        onSelected: (String selection) {
                          _matchController.text = selection;
                          setState(() {});
                        },
                        fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                          return TextField(
                            controller: controller,
                            focusNode: focusNode,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: context.l10n.incidentsMatchOptionalLabel,
                              hintText: context.l10n.incidentsMatchOptionalHint,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (v) {
                              _matchController.text = v;
                              setState(() {});
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
                if (matchTeams.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.l10n.incidentsTeamsInMatch,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      ...matchTeams.map((team) {
                        final isSelected = _teamController.text.trim().toUpperCase() == team.toUpperCase();
                        return ChoiceChip(
                          label: Text(team, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              _teamController.text = selected ? team : '';
                              _teamFieldVersion++;
                              if (_teamError != null && _teamController.text.trim().isNotEmpty) {
                                _teamError = null;
                              }
                            });
                          },
                        );
                      }),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text(context.l10n.incidentsNoteTypeLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (useWrappedNoteTypeSelector)
                  Wrap(
                    key: const ValueKey('note_type_choice_chips'),
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      (value: 'general', label: context.l10n.severityGeneral),
                      (value: 'minor', label: context.l10n.severityMinor),
                      (value: 'major', label: context.l10n.severityMajor),
                      (value: 'inspection', label: context.l10n.severityInspection),
                      (value: 'disabled', label: context.l10n.severityDisabled),
                    ].map((option) {
                      final isSelected = _severity == option.value;
                      return ChoiceChip(
                        label: Text(option.label),
                        selected: isSelected,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                        selectedColor: colorScheme.primaryContainer,
                        checkmarkColor: colorScheme.onPrimaryContainer,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurface,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setState(() {
                              _severity = option.value;
                              if (!severityRequiresRuleViolation(_severity) && _ruleError != null) {
                                _ruleError = null;
                              }
                            });
                          }
                        },
                      );
                    }).toList(),
                  )
                else
                  SegmentedButton<String>(
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 2)),
                    ),
                    segments: [
                      ButtonSegment(value: 'general', label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.l10n.severityGeneral))),
                      ButtonSegment(value: 'minor', label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.l10n.severityMinor))),
                      ButtonSegment(value: 'major', label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.l10n.severityMajor))),
                      ButtonSegment(value: 'inspection', label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.l10n.severityInspection))),
                      ButtonSegment(value: 'disabled', label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.l10n.severityDisabled))),
                    ],
                    selected: {_severity},
                    onSelectionChanged: (val) => setState(() {
                      _severity = val.first;
                      if (!severityRequiresRuleViolation(_severity) && _ruleError != null) {
                        _ruleError = null;
                      }
                    }),
                  ),
                if (currentTeam.isNotEmpty && pendingEscalation.isRecommended) ...[
                  const SizedBox(height: 12),
                  EscalationRecommendationBanner(
                    key: const ValueKey('add_incident_escalation_banner'),
                    status: pendingEscalation,
                    title: context.l10n.escalationBannerTitle,
                    message: widget.existingNote != null
                        ? context.l10n.escalationEditNoteRecommendation(
                            currentTeam.toUpperCase(),
                            pendingEscalation.minorCount,
                            pendingEscalation.formattedRuleCodes,
                            pendingEscalation.threshold,
                          )
                        : context.l10n.escalationAddNoteRecommendation(
                            currentTeam.toUpperCase(),
                            pendingEscalation.minorCount,
                            pendingEscalation.formattedRuleCodes,
                            pendingEscalation.threshold,
                          ),
                    liveRegion: true,
                    onSwitchToMajor: () => setState(() => _severity = 'major'),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      context.l10n.incidentsRuleViolationsLabel,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _ruleError != null ? colorScheme.error : null,
                      ),
                    ),
                    if (requiresRule)
                      Container(
                        key: const ValueKey('rule_violations_required_badge'),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _ruleError != null
                              ? colorScheme.errorContainer
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.l10n.incidentsRuleViolationsRequiredBadge,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _ruleError != null
                                ? colorScheme.onErrorContainer
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: ruleChipSpacing.headerToChipsSpacing),
                      ],
                    ),

                // Most Common Rule Violation Chips (all selected rules + up to max 6 total, reduced to fit without scrolling, min 2)
                if (visibleRuleChips.isNotEmpty)
                  Wrap(
                    key: _chipsWrapKey,
                    spacing: 6,
                    runSpacing: ruleChipSpacing.runSpacing,
                    children: visibleRuleChips.map((item) {
                      final rule = item.rule;
                      final isSelected = item.isSelected;
                      final label = rule.title.isNotEmpty ? '${rule.code} ${rule.title}' : rule.code;

                      return FilterChip(
                        label: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedRules.add(rule.code);
                            } else {
                              _selectedRules.remove(rule.code);
                              _selectedRules.remove(rule.cleanCode);
                              _selectedRules.remove(rule.formattedCode);
                            }
                            if (_ruleError != null && hasValidRuleViolation(_selectedRules)) {
                              _ruleError = null;
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),

                Column(
                  key: _bottomSectionKey,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (visibleRuleChips.isNotEmpty)
                      SizedBox(height: ruleChipSpacing.chipsToButtonSpacing),

                // "Show More Rules" button positioned below the most commonly selected rules
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(context.l10n.incidentsShowMoreRules),
                    onPressed: () async {
                      final updated = await RuleSelectionSheet.show(
                        context,
                        ruleset: ruleset,
                        initialSelectedRules: _selectedRules,
                      );
                      if (updated != null) {
                        setState(() {
                          _selectedRules
                            ..clear()
                            ..addAll(updated);
                          if (_ruleError != null && hasValidRuleViolation(_selectedRules)) {
                            _ruleError = null;
                          }
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: context.l10n.incidentsRefereeNotesLabel,
                    hintText: context.l10n.incidentsRefereeNotesHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final colorScheme = Theme.of(context).colorScheme;
                    return MergeSemantics(
                      child: Semantics(
                        toggled: _forJudges,
                        child: Material(
                          color: _forJudges
                              ? colorScheme.primaryContainer
                              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: _forJudges
                                  ? colorScheme.primary.withValues(alpha: 0.5)
                                  : colorScheme.outlineVariant.withValues(alpha: 0.5),
                            ),
                          ),
                          child: InkWell(
                            key: const ValueKey('for_judges_toggle'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _forJudges = !_forJudges),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.gavel,
                                        size: 20,
                                        color: _forJudges
                                            ? colorScheme.onPrimaryContainer
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context.l10n.incidentsForJudgesToggleTitle,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: _forJudges
                                                  ? colorScheme.onPrimaryContainer
                                                  : colorScheme.onSurface,
                                            ),
                                          ),
                                          Text(
                                            context.l10n.incidentsForJudgesToggleSubtitle,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _forJudges
                                                  ? colorScheme.onPrimaryContainer
                                                  : colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    ExcludeSemantics(
                                      child: ExcludeFocus(
                                        child: IgnorePointer(
                                          child: Switch(
                                            value: _forJudges,
                                            onChanged: (_) {},
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                // Photos Section (M3)
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.l10n.incidentsPhotosLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (_photos.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              key: const ValueKey('photos_count_badge'),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                context.l10n.incidentsPhotosCountBadge(_photos.length, kMaxPhotosPerNote),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('add_photo_button'),
                        icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                        label: Text(context.l10n.incidentsAddPhotoButton),
                        onPressed: _isProcessingPhoto ? null : _handleAddPhotoTap,
                      ),
                    ],
                  ),
                ),
                if (_photoError != null) ...[
                  const SizedBox(height: 8),
                  _buildInlineErrorBanner(
                    context,
                    key: const ValueKey('photo_limit_error'),
                    message: _photoError!,
                  ),
                ],
                if (_isProcessingPhoto) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          context.l10n.incidentsPhotoCompressing,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_photos.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 80,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _photos.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final item = _photos[idx];
                        final colorScheme = Theme.of(context).colorScheme;
                        final photoSemanticsLabel = item.bytes != null && item.bytes!.isNotEmpty
                            ? context.l10n.incidentsPhotoAttachmentSemantics(idx + 1, _photos.length)
                            : (item.serverExpired
                                ? context.l10n.incidentsPhotoExpiredSemantics(idx + 1, _photos.length)
                                : context.l10n.incidentsPhotoPendingSemantics(idx + 1, _photos.length));
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: item.bytes != null
                                  ? () => _openPreviewForPhoto(item.id)
                                  : null,
                              child: Semantics(
                                button: item.bytes != null && item.bytes!.isNotEmpty,
                                image: item.bytes != null && item.bytes!.isNotEmpty,
                                label: photoSemanticsLabel,
                                excludeSemantics: true,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 74,
                                    height: 74,
                                    decoration: BoxDecoration(
                                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                      border: Border.all(
                                        color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: item.bytes != null && item.bytes!.isNotEmpty
                                        ? Image.memory(
                                            item.bytes!,
                                            fit: BoxFit.cover,
                                            gaplessPlayback: true,
                                            excludeFromSemantics: true,
                                          )
                                        : Center(
                                            child: Icon(
                                              item.serverExpired
                                                  ? Icons.image_not_supported_outlined
                                                  : Icons.cloud_download_outlined,
                                              size: 20,
                                              color: colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.7),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  key: ValueKey('remove_photo_${item.id}'),
                                  customBorder: const CircleBorder(),
                                  onTap: () {
                                    setState(() {
                                      _photos.removeAt(idx);
                                      _photosDirty = true;
                                      _photoError = null;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Tooltip(
                                      message: context.l10n.incidentsPhotoRemoveTooltip,
                                      child: const Icon(
                                        Icons.close,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
                if (_teamError != null) ...[
                  const SizedBox(height: 12),
                  _buildInlineErrorBanner(
                    context,
                    key: const ValueKey('team_validation_error'),
                    message: _teamError!,
                  ),
                ],
                if (_ruleError != null) ...[
                  const SizedBox(height: 12),
                  _buildInlineErrorBanner(
                    context,
                    key: const ValueKey('rule_validation_error'),
                    message: _ruleError!,
                  ),
                ],
                SizedBox(height: (_teamError != null || _ruleError != null) ? 12 : 20),
                Row(
                  children: [
                    Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: OutlinedButton(
                            key: const ValueKey('cancel_note_button'),
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              context.l10n.commonCancel,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: ElevatedButton(
                    key: const ValueKey('save_note_button'),
                    onPressed: (_isProcessingPhoto || _isConfirmingSave) ? null : _handleSave,
                    child: Text(
                      widget.existingNote != null
                          ? context.l10n.commonSaveChanges
                          : context.l10n.commonSaveNote,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
                    ),
                      ],
                    ),
                  ],
                ),
                  ],
                ),
              ),
            );
          },
        );
  }

  Future<void> _handleSave() async {
    final team = _teamController.text.trim();
    final missingTeam = team.isEmpty;
    final missingRule = severityRequiresRuleViolation(_severity) &&
        !hasValidRuleViolation(_selectedRules);
    if (missingTeam || missingRule) {
      setState(() {
        _teamError = missingTeam ? context.l10n.incidentsEnterTeamValidation : null;
        _ruleError = missingRule ? context.l10n.incidentsSelectRuleValidation : null;
      });
      return;
    }

    final matchText = _matchController.text.trim();
    final matchId = matchText.isEmpty ? null : matchText;
    final matches = ref.read(activeTournamentMatchesProvider).value ?? const <Matche>[];
    final validation = validateTeamInMatch(
      matches: matches,
      teamNumber: team,
      matchId: matchId,
    );

    final tournamentNotes =
        ref.read(activeTournamentNotesProvider).value ?? const <IncidentNote>[];
    final conflict = evaluateSameMatchViolationConflict(
      existingNotes: tournamentNotes,
      teamNumber: team,
      matchId: matchId,
      pendingSeverity: _severity,
      pendingRuleCodes: _selectedRules,
      editingNote: widget.existingNote,
    );

    if (!validation.isMismatch && !conflict.hasConflict) {
      _persistNoteAndClose(team: team, matchId: matchId);
      return;
    }

    setState(() => _isConfirmingSave = true);
    try {
      if (validation.isMismatch) {
        final formatted = formatMatchShortName(matchId);
        final matchLabel = formatted.isNotEmpty ? formatted : matchId!;
        final proceed = await _confirmTeamNotInMatch(
          teamUpper: team.toUpperCase(),
          matchLabel: matchLabel,
          validation: validation,
        );
        if (!mounted || !proceed) return;
      }

      if (conflict.hasConflict) {
        final confirmed = await _confirmMultipleViolationWarning(conflict);
        if (!mounted || confirmed != true) return;
      }

      _persistNoteAndClose(team: team, matchId: matchId);
    } finally {
      if (mounted) {
        setState(() => _isConfirmingSave = false);
      }
    }
  }

  Future<bool> _confirmTeamNotInMatch({
    required String teamUpper,
    required String matchLabel,
    required TeamMatchValidationResult validation,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colorScheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        return AlertDialog(
          key: const ValueKey('team_match_mismatch_warning_dialog'),
          title: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: isDark ? const Color(0xFFFFCC80) : const Color(0xFFB45309),
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dialogContext.l10n.incidentsTeamNotInMatchTitle,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dialogContext.l10n.incidentsTeamNotInMatchMessage(teamUpper, matchLabel),
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
                if (validation.matchedMatches.length == 1 && validation.assignedTeams.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    dialogContext.l10n.incidentsTeamNotInMatchAssignedTeams(
                      matchLabel,
                      validation.assignedTeams.join(', '),
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  dialogContext.l10n.incidentsTeamNotInMatchConfirm,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('team_match_mismatch_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.incidentsTeamNotInMatchGoBack),
            ),
            FilledButton(
              key: const ValueKey('team_match_mismatch_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.l10n.incidentsTeamNotInMatchSaveAnyway),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  void _persistNoteAndClose({
    required String team,
    required String? matchId,
  }) {
    if (widget.existingNote != null) {
      final keepIds = _photosDirty
          ? _photos.where((p) => p.isExisting).map((p) => p.id).toList()
          : null;
      final addedPhotos = _photosDirty
          ? _photos
              .where((p) => !p.isExisting && p.bytes != null)
              .map(
                (p) => PendingPhotoAttachment(
                  id: p.id,
                  bytes: p.bytes!,
                  mimeType: p.mimeType,
                  isExisting: false,
                ),
              )
              .toList()
          : const <PendingPhotoAttachment>[];

      ref.read(incidentControllerProvider.notifier).updateNote(
        id: widget.existingNote!.id,
        teamNumber: team,
        matchId: matchId,
        ruleCodes: _selectedRules.toList(),
        severity: _severity,
        notes: _notesController.text.trim(),
        keepPhotoIds: keepIds,
        addedPhotos: addedPhotos,
        forJudges: _forJudges,
      );
    } else {
      final newPhotos = _photos
          .where((p) => p.bytes != null)
          .map(
            (p) => PendingPhotoAttachment(
              id: p.id,
              bytes: p.bytes!,
              mimeType: p.mimeType,
              isExisting: false,
            ),
          )
          .toList();

      ref.read(incidentControllerProvider.notifier).addNote(
        teamNumber: team,
        matchId: matchId,
        ruleCodes: _selectedRules.toList(),
        severity: _severity,
        notes: _notesController.text.trim(),
        photos: newPhotos,
        forJudges: _forJudges,
      );
    }

    Navigator.pop(context);
  }
}
