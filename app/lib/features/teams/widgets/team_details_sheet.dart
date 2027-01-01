import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/team_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../../../database/app_database.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/models/note_edit_entry.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/state/incident_controller.dart';
import '../../incidents/widgets/escalation_recommendation_banner.dart';
import '../../incidents/widgets/for_judges_badge.dart';
import '../../incidents/widgets/note_edit_history_sheet.dart';
import '../../incidents/widgets/note_photo_strip.dart';
import '../../incidents/widgets/severity_badge.dart';
import '../../matches/state/match_controller.dart';
import '../../matches/widgets/match_card.dart';
import '../../matches/widgets/match_details_sheet.dart';
import '../state/team_controller.dart';

enum TeamDetailsTab {
  notes,
  schedule,
}

/// Opens the modal bottom sheet displaying a team's incident notes and match schedule.
Future<void> showTeamDetailsSheet(
  BuildContext context, {
  required String teamNumber,
  List<IncidentNote> initialNotes = const [],
  String? teamName,
  String? school,
  TeamDetailsTab initialTab = TeamDetailsTab.notes,
  ValueChanged<Route<dynamic>?>? onRouteCreated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      onRouteCreated?.call(ModalRoute.of(ctx));
      return TeamDetailsSheet(
        teamNumber: teamNumber,
        initialNotes: initialNotes,
        teamName: teamName,
        school: school,
        initialTab: initialTab,
      );
    },
  );
}

class TeamDetailsSheet extends ConsumerStatefulWidget {
  final String teamNumber;
  final List<IncidentNote> initialNotes;
  final String? teamName;
  final String? school;
  final TeamDetailsTab initialTab;
  final bool isInlinePane;
  final VoidCallback? onBack;
  final String? backLabel;
  final void Function(Matche match)? onMatchSelected;

  const TeamDetailsSheet({
    super.key,
    required this.teamNumber,
    this.initialNotes = const [],
    this.teamName,
    this.school,
    this.initialTab = TeamDetailsTab.notes,
    this.isInlinePane = false,
    this.onBack,
    this.backLabel,
    this.onMatchSelected,
  });

  @override
  ConsumerState<TeamDetailsSheet> createState() => _TeamDetailsSheetState();
}

class _TeamDetailsSheetState extends ConsumerState<TeamDetailsSheet> {
  late TeamDetailsTab _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
  }

  Future<void> _handleRefreshMatches() async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.workspaceCheckingMatchUpdates),
        duration: const Duration(seconds: 1),
      ),
    );
    final result = await ref.read(matchScheduleControllerProvider.notifier).refreshMatches();
    if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final registeredTeams = ref.watch(activeTournamentTeamsProvider).value;
    Team? registeredTeam;
    if (registeredTeams != null && (widget.teamName == null || widget.school == null)) {
      final teamUpper = widget.teamNumber.trim().toUpperCase();
      for (final t in registeredTeams) {
        if (t.teamNumber.trim().toUpperCase() == teamUpper) {
          registeredTeam = t;
          break;
        }
      }
    }
    final effectiveTeamName = widget.teamName ??
        normalizeTeamDisplayName(registeredTeam?.teamName, widget.teamNumber);
    final effectiveSchool = widget.school ??
        normalizeTeamSchool(registeredTeam?.organization);
    final subtitleParts = <String>[
      if (effectiveTeamName != null && effectiveTeamName.isNotEmpty) effectiveTeamName,
      if (effectiveSchool != null && effectiveSchool.isNotEmpty) effectiveSchool,
    ];
    final isLargeText = MediaQuery.textScalerOf(context).scale(14.0) / 14.0 >= 1.5;
    final titleText = Text(
      context.l10n.teamListTeamDetailsTitle(widget.teamNumber),
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
    );
    final headerText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isInlinePane)
          Semantics(
            header: true,
            child: titleText,
          )
        else
          titleText,
        if (subtitleParts.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitleParts.join(' • '),
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    final addNoteButton = TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
      ),
      onPressed: () {
        BuildContext targetContext = context;
        if (!widget.isInlinePane) {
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
          builder: (c) => AddIncidentSheet(initialTeam: widget.teamNumber),
        );
      },
      icon: const Icon(Symbols.note_stack_add, size: 18),
      label: Text(context.l10n.commonAddNote),
    );

    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.isInlinePane) ...[
            SheetDragHandle(color: Colors.grey.shade300),
            const SizedBox(height: 12),
          ] else if (widget.onBack != null) ...[
            MasterDetailBackHeader(
              label: widget.backLabel ?? context.l10n.commonClose,
              onBack: widget.onBack!,
            ),
            const SizedBox(height: 4),
          ],
            if (isLargeText) ...[
              headerText,
              const SizedBox(height: 4),
              addNoteButton,
            ] else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerText),
                  addNoteButton,
                ],
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TeamDetailsTab>(
                key: const ValueKey('team_details_tab_selector'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment<TeamDetailsTab>(
                    value: TeamDetailsTab.notes,
                    label: Text(
                      context.l10n.teamListDetailsTabNotes,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: isLargeText ? null : const Icon(Symbols.note_stack, size: 18),
                  ),
                  ButtonSegment<TeamDetailsTab>(
                    value: TeamDetailsTab.schedule,
                    label: Text(
                      context.l10n.teamListDetailsTabSchedule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: isLargeText
                        ? null
                        : const Icon(Symbols.format_list_numbered, size: 18),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (selection) {
                  setState(() => _selectedTab = selection.first);
                },
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _selectedTab == TeamDetailsTab.notes
                  ? _buildNotesTab(context)
                  : _buildScheduleTab(context),
            ),
          ],
        ),
      );

    if (widget.isInlinePane) {
      return content;
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: content,
    );
  }

  Widget _buildNotesTab(BuildContext context) {
    final teamUpper = widget.teamNumber.trim().toUpperCase();
    final notesAsync = ref.watch(activeTournamentNotesProvider);
    final escalateThreshold = ref.watch(activeEventEscalateToDqThresholdProvider);
    final notes = notesAsync.hasValue
        ? notesAsync.value!
            .where((n) => n.teamNumber.trim().toUpperCase() == teamUpper)
            .toList()
        : widget.initialNotes;

    if (notes.isEmpty) {
      return Center(
        child: Text(context.l10n.teamListNoNotesForTeam),
      );
    }

    final minorCountsByRule = countTeamMinorViolationsByRule(notes, teamNumber: widget.teamNumber);
    final escalationStatus = evaluateTeamEscalationByRule(
      minorCountsByRule: minorCountsByRule,
      threshold: escalateThreshold,
    );

    final notesList = ListView.separated(
      key: ValueKey('team_notes_list_${widget.teamNumber}'),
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
                  style: TextStyle(
                    color: Theme.of(c).colorScheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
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
                          BuildContext targetContext = context;
                          if (!widget.isInlinePane) {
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
    );

    if (!escalationStatus.hasWarning) {
      return notesList;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EscalationRecommendationBanner(
          key: const ValueKey('team_details_escalation_banner'),
          status: escalationStatus,
          title: escalationStatus.isRecommended
              ? context.l10n.escalationBannerTitle
              : context.l10n.escalationApproachingBannerTitle,
          message: escalationStatus.isRecommended
              ? context.l10n.escalationTeamDetailsRecommendedMessage(
                  widget.teamNumber,
                  escalationStatus.minorCount,
                  escalationStatus.formattedRuleCodes,
                  escalationStatus.threshold,
                )
              : context.l10n.escalationTeamDetailsApproachingMessage(
                  widget.teamNumber,
                  escalationStatus.minorCount,
                  escalationStatus.formattedRuleCodes,
                  escalationStatus.threshold,
                ),
        ),
        const SizedBox(height: 12),
        Expanded(child: notesList),
      ],
    );
  }

  Widget _buildScheduleTab(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final matchesAsync = ref.watch(activeTournamentMatchesProvider);
        final isReloading = ref.watch(matchScheduleControllerProvider);
        final colorScheme = Theme.of(context).colorScheme;

        if (matchesAsync.isLoading && !matchesAsync.hasValue) {
          return const Center(child: CircularProgressIndicator());
        }

        if (matchesAsync.hasError && !matchesAsync.hasValue) {
          return Center(
            child: Text(
              context.l10n.matchScheduleErrorLoading('${matchesAsync.error}'),
              textAlign: TextAlign.center,
            ),
          );
        }

        final allMatches = matchesAsync.value ?? const <Matche>[];
        if (allMatches.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Symbols.format_list_numbered,
                        size: 48,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.matchScheduleEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.tonalIcon(
                      key: const ValueKey('team_schedule_check_button'),
                      onPressed: isReloading ? null : _handleRefreshMatches,
                      style: FilledButton.styleFrom(
                        backgroundColor: colorScheme.secondaryContainer,
                        foregroundColor: colorScheme.onSecondaryContainer,
                        minimumSize: const Size(48, 48),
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
                ),
              ),
            ),
          );
        }

        final teamMatches = filterMatchesForTeam(allMatches, widget.teamNumber);
        if (teamMatches.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Symbols.format_list_numbered,
                        size: 48,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.teamListNoMatchesForTeam,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return ListView.separated(
          key: ValueKey('team_schedule_list_${widget.teamNumber}'),
          padding: const EdgeInsets.only(bottom: 8),
          itemCount: teamMatches.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final match = teamMatches[index];
            final redTeams = parseMatchTeams(match.redTeamsJson);
            final blueTeams = parseMatchTeams(match.blueTeamsJson);

            return MatchCard(
              match: match,
              highlightedTeamNumber: widget.teamNumber,
              onTap: () {
                if (widget.onMatchSelected != null) {
                  widget.onMatchSelected!(match);
                } else {
                  showMatchDetailsSheet(
                    context,
                    matchName: match.name,
                    redTeams: redTeams,
                    blueTeams: blueTeams,
                  );
                }
              },
            );
          },
        );
      },
    );
  }
}
