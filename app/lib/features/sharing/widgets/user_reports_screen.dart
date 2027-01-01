import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/responsive_content_container.dart';
import '../../../database/app_database.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/models/note_edit_entry.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/state/incident_controller.dart';
import '../../incidents/state/referee_name_provider.dart';
import '../../incidents/widgets/for_judges_badge.dart';
import '../../incidents/widgets/note_edit_history_sheet.dart';
import '../../incidents/widgets/note_photo_strip.dart';
import '../../incidents/widgets/severity_badge.dart';
import '../../rules/data/default_rules.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../state/moderation_controller.dart';

class UserReportsScreen extends ConsumerWidget {
  const UserReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportedNotes = ref.watch(reportedNotesProvider);
    final settings = ref.watch(syncSettingsProvider);
    final activeEventAsync = ref.watch(activeEventProvider);
    final resolution = ref.watch(refereeNameResolutionProvider);
    final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
    final season = activeEventAsync.value?.season ?? '2026-2027';
    final ruleset = getGameRuleset(
      program,
      season,
      locale: Localizations.maybeLocaleOf(context),
    );
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reportAccentColor = isDark ? Colors.amber.shade300 : const Color(0xFFB45309);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.userReportsTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: reportedNotes.isEmpty
          ? Center(
              child: ResponsiveContentContainer(
                maxWidth: ResponsiveMaxWidths.form,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.flag_outlined,
                        size: 56,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.userReportsEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) => ListView.separated(
                padding: ResponsiveContentContainer.listPadding(
                  constraints.maxWidth,
                  maxContentWidth: ResponsiveMaxWidths.form,
                  basePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
                itemCount: reportedNotes.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = reportedNotes[index];
                final note = item.note;
                final reports = item.reports;
                List<dynamic> ruleCodes = [];
                try {
                  ruleCodes = jsonDecode(note.ruleCodesJson);
                } catch (_) {}
                final editHistory = parseNoteEditHistory(note.editHistoryJson);
                final refereeNames = resolution.displayNamesForNote(
                  note: note,
                  editHistory: editHistory,
                  reports: reports,
                );

                return Card(
                  key: ValueKey('user_report_card_${note.id}'),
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
                                      color: colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      note.teamNumber,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                  if (note.matchId != null && note.matchId!.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      formatMatchShortName(note.matchId!),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.onSurfaceVariant,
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
                              final displayText = summary != null
                                  ? '${matchedRule!.code} $summary'
                                  : ruleStr;
                              return Tooltip(
                                excludeFromSemantics: true,
                                message: summary != null
                                    ? '${matchedRule!.code}: $summary'
                                    : ruleStr,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(alpha: 0.4),
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    displayText,
                                    style: TextStyle(
                                      color: colorScheme.primary,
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
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  NoteAttributionColumn(
                                    note: note,
                                    editHistory: editHistory,
                                  ),
                                  const SizedBox(height: 4),
                                  for (final report in reports) ...[
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        ExcludeSemantics(
                                          child: Icon(
                                            Icons.flag_outlined,
                                            size: 13,
                                            color: reportAccentColor,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            context.l10n.incidentsReportedByAt(
                                              resolveRefereeName(
                                                deviceId: report.reportedByDeviceId,
                                                fallbackName: report.reportedBy,
                                                refereeNames: refereeNames,
                                              ),
                                              DateFormat('HH:mm:ss').format(
                                                DateTime.fromMillisecondsSinceEpoch(
                                                  report.reportedAt,
                                                ),
                                              ),
                                            ),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: reportAccentColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                  ],
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (editHistory.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.history, size: 18),
                                    tooltip: context.l10n.incidentsEditHistoryTooltip,
                                    onPressed: () =>
                                        NoteEditHistorySheet.show(context, note: note),
                                  ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  tooltip: context.l10n.incidentsEditNoteTooltip,
                                  onPressed: () => _showEditIncidentDialog(context, note),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Colors.redAccent,
                                  ),
                                  tooltip: context.l10n.incidentsDeleteNoteTooltip,
                                  onPressed: () => _confirmDelete(context, ref, note.id),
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
            ),
            ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, String id) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.incidentsDeleteNoteTitle),
        content: Text(ctx.l10n.incidentsDeleteNoteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.l10n.commonCancel),
          ),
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

  void _showEditIncidentDialog(BuildContext context, IncidentNote note) {
    showModalBottomSheet<void>(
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
