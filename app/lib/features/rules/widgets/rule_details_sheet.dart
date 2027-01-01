import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../models/rule_model.dart';

/// Opens the modal bottom sheet displaying full rule details and manual / Q&A links.
Future<void> showRuleDetailsSheet(
  BuildContext context, {
  required RuleModel rule,
  required String qaUrl,
  required ValueChanged<String> onOpenUrl,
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
      return RuleDetailsSheet(
        rule: rule,
        qaUrl: qaUrl,
        onOpenUrl: onOpenUrl,
        isInlinePane: false,
      );
    },
  );
}

/// Reusable rule detail view rendered either inside a modal bottom sheet (`< 840dp`)
/// or inline in the trailing pane of a 2-pane layout (`>= 840dp`).
class RuleDetailsSheet extends StatelessWidget {
  final RuleModel rule;
  final String qaUrl;
  final ValueChanged<String> onOpenUrl;
  final bool isInlinePane;

  const RuleDetailsSheet({
    super.key,
    required this.rule,
    required this.qaUrl,
    required this.onOpenUrl,
    this.isInlinePane = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final specificQaUrl = '$qaUrl?query=${rule.cleanCode}';
    final isLargeText = MediaQuery.textScalerOf(context).scale(14.0) / 14.0 >= 1.5;

    final titleWidget = Text(
      rule.title,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    );

    final manualButton = rule.link != null
        ? ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            onPressed: () {
              if (!isInlinePane) {
                Navigator.pop(context);
              }
              onOpenUrl(rule.link!);
            },
            icon: const Icon(Icons.menu_book, size: 18),
            label: Text(context.l10n.rulesViewInManual),
          )
        : null;

    final qaButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
      ),
      onPressed: () {
        if (!isInlinePane) {
          Navigator.pop(context);
        }
        onOpenUrl(specificQaUrl);
      },
      icon: const Icon(Icons.search, size: 18),
      label: Text(context.l10n.rulesSearchQa),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isInlinePane) ...[
          SheetDragHandle(color: Colors.grey.shade300),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorScheme.primary.withValues(alpha: 0.5)),
              ),
              child: Text(
                rule.code,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                localizeRuleGroup(context, rule.group),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (isInlinePane)
          Semantics(
            header: true,
            child: titleWidget,
          )
        else
          titleWidget,
        if (rule.description.isNotEmpty && rule.description != rule.title) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            child: Text(
              rule.description,
              style: const TextStyle(fontSize: 14, height: 1.45),
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (isLargeText)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (manualButton != null) ...[
                manualButton,
                const SizedBox(height: 10),
              ],
              qaButton,
            ],
          )
        else
          Row(
            children: [
              if (manualButton != null) ...[
                Expanded(child: manualButton),
                const SizedBox(width: 10),
              ],
              Expanded(child: qaButton),
            ],
          ),
      ],
    );

    if (isInlinePane) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: content,
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        top: 20,
        left: 20,
        right: 20,
      ),
      child: content,
    );
  }
}
