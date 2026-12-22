import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/match_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../../../database/app_database.dart';
import '../../sharing/state/moderation_controller.dart';
import '../models/note_edit_entry.dart';
import '../state/referee_name_provider.dart';

class NoteAttributionColumn extends ConsumerWidget {
  final IncidentNote note;
  final List<NoteEditEntry> editHistory;

  const NoteAttributionColumn({
    super.key,
    required this.note,
    required this.editHistory,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final hiddenDeviceIds = ref.watch(hiddenParticipantsProvider);
    final refereeNames = ref.watch(refereeNameResolutionProvider).displayNamesForNote(
          note: note,
          editHistory: editHistory,
        );
    final createdTime = DateFormat('HH:mm:ss').format(
      DateTime.fromMillisecondsSinceEpoch(note.createdAt),
    );
    final creatorName = hiddenDeviceIds.contains(note.deviceId.trim())
        ? context.l10n.eventShareHiddenParticipantLabel
        : resolveRefereeName(
            deviceId: note.deviceId,
            fallbackName: note.refereeName,
            refereeNames: refereeNames,
          );
    final lastEdit = editHistory.isNotEmpty ? editHistory.last : null;
    final lastEditedTime = lastEdit != null
        ? DateFormat('HH:mm:ss').format(
            DateTime.fromMillisecondsSinceEpoch(lastEdit.editedAt),
          )
        : null;
    final lastEditorName = lastEdit != null
        ? (hiddenDeviceIds.contains(lastEdit.editedByDeviceId.trim())
            ? context.l10n.eventShareHiddenParticipantLabel
            : resolveRefereeName(
                deviceId: lastEdit.editedByDeviceId,
                fallbackName: lastEdit.editedBy,
                refereeNames: refereeNames,
              ))
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.incidentsCreatedByAt(creatorName, createdTime),
          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
        ),
        if (lastEdit != null && lastEditedTime != null && lastEditorName != null) ...[
          const SizedBox(height: 2),
          Text(
            context.l10n.incidentsLastEditedByAt(lastEditorName, lastEditedTime),
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );
  }
}

class NoteEditHistorySheet extends ConsumerWidget {
  final IncidentNote note;

  const NoteEditHistorySheet({
    super.key,
    required this.note,
  });

  static Future<void> show(
    BuildContext context, {
    required IncidentNote note,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => NoteEditHistorySheet(note: note),
    );
  }

  String _formatTimestamp(BuildContext context, int millis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    final locale = getUserLocale(context);
    try {
      return DateFormat.MMMd(locale).add_Hms().format(dt);
    } catch (_) {
      return DateFormat.MMMd('en_US').add_Hms().format(dt);
    }
  }

  String _formatMatchValue(BuildContext context, String? rawMatch) {
    if (rawMatch == null || rawMatch.trim().isEmpty) {
      return context.l10n.incidentsEditHistoryValueNone;
    }
    return formatMatchShortName(rawMatch);
  }

  String _formatRulesValue(BuildContext context, List<String> codes) {
    if (codes.isEmpty) {
      return context.l10n.incidentsEditHistoryValueNone;
    }
    return codes.join(', ');
  }

  String _formatNotesValue(BuildContext context, String text) {
    if (text.trim().isEmpty) {
      return context.l10n.incidentsEditHistoryValueEmpty;
    }
    return text;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final editHistory = parseNoteEditHistory(note.editHistoryJson);
    final refereeNames = ref.watch(refereeNameResolutionProvider).displayNamesForNote(
          note: note,
          editHistory: editHistory,
        );
    final reversedEdits = editHistory.reversed.toList();

    final subtitleParts = <String>[
      note.teamNumber,
      if (note.matchId != null && note.matchId!.trim().isNotEmpty)
        formatMatchShortName(note.matchId!),
      if (editHistory.isNotEmpty)
        context.l10n.incidentsEditHistoryCount(editHistory.length),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetDragHandle(
            margin: EdgeInsets.only(top: 12, bottom: 8),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.history,
                    size: 22,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.incidentsEditHistoryTitle,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        subtitleParts.join(' • '),
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: context.l10n.commonClose,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                if (reversedEdits.isEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      context.l10n.incidentsEditHistoryEmpty,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (int i = 0; i < reversedEdits.length; i++)
                    _buildEditCard(
                      context,
                      entry: reversedEdits[i],
                      editNumber: reversedEdits.length - i,
                      refereeNames: refereeNames,
                    ),
                _buildCreatedCard(context, refereeNames: refereeNames),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditCard(
    BuildContext context, {
    required NoteEditEntry entry,
    required int editNumber,
    required Map<String, String> refereeNames,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final changes = entry.changes;
    final editorName = resolveRefereeName(
      deviceId: entry.editedByDeviceId,
      fallbackName: entry.editedBy,
      refereeNames: refereeNames,
    );

    return Container(
      key: ValueKey('note_edit_entry_$editNumber'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  context.l10n.incidentsEditHistoryEditNumber(editNumber),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              Text(
                context.l10n.incidentsEditHistoryEditedByAt(
                  editorName,
                  _formatTimestamp(context, entry.editedAt),
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (changes.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (changes.teamNumber != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldTeam,
                fromValue: changes.teamNumber!.from,
                toValue: changes.teamNumber!.to,
              ),
            if (changes.matchId != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldMatch,
                fromValue: _formatMatchValue(context, changes.matchId!.from),
                toValue: _formatMatchValue(context, changes.matchId!.to),
              ),
            if (changes.severity != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldNoteType,
                fromValue: localizeSeverity(context, changes.severity!.from),
                toValue: localizeSeverity(context, changes.severity!.to),
              ),
            if (changes.ruleCodes != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldRules,
                fromValue: _formatRulesValue(context, changes.ruleCodes!.from),
                toValue: _formatRulesValue(context, changes.ruleCodes!.to),
              ),
            if (changes.notes != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldNotes,
                fromValue: _formatNotesValue(context, changes.notes!.from),
                toValue: _formatNotesValue(context, changes.notes!.to),
                isMultiline: true,
              ),
            if (changes.photoCount != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldPhotos,
                fromValue: context.l10n.incidentsEditHistoryPhotosCount(changes.photoCount!.from),
                toValue: context.l10n.incidentsEditHistoryPhotosCount(changes.photoCount!.to),
              ),
            if (changes.forJudges != null)
              _buildFieldChangeRow(
                context,
                label: context.l10n.incidentsEditHistoryFieldForJudges,
                fromValue: changes.forJudges!.from ? context.l10n.commonYes : context.l10n.commonNo,
                toValue: changes.forJudges!.to ? context.l10n.commonYes : context.l10n.commonNo,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildFieldChangeRow(
    BuildContext context, {
    required String label,
    required String fromValue,
    required String toValue,
    bool isMultiline = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        container: true,
        label: context.l10n.incidentsEditHistoryFieldChangeSemantics(
          label,
          fromValue,
          toValue,
        ),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            if (isMultiline) ...[
              Text(
                fromValue,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                toValue,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ] else
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    fromValue,
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  Text(
                    '→',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    toValue,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreatedCard(
    BuildContext context, {
    required Map<String, String> refereeNames,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final creatorName = resolveRefereeName(
      deviceId: note.deviceId,
      fallbackName: note.refereeName,
      refereeNames: refereeNames,
    );

    return Container(
      key: const ValueKey('note_edit_created_entry'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              context.l10n.incidentsEditHistoryCreatedBadge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          Text(
            context.l10n.incidentsEditHistoryCreatedByAt(
              creatorName,
              _formatTimestamp(context, note.createdAt),
            ),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
