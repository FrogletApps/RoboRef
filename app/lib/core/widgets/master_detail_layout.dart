import 'package:material_ui/material_ui.dart';

/// Tinted background color for the currently selected card in a 2-pane list-detail view.
///
/// Alpha-blends [ColorScheme.primary] over [ColorScheme.surface] to preserve
/// WCAG text contrast across both light and dark themes.
Color masterDetailSelectedCardColor(BuildContext context) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;
  final alpha = theme.brightness == Brightness.dark ? 0.10 : 0.08;
  return Color.alphaBlend(
    colorScheme.primary.withValues(alpha: alpha),
    colorScheme.surface,
  );
}

/// Border shape for the currently selected card in a 2-pane list-detail view.
ShapeBorder masterDetailSelectedCardShape(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: BorderSide(
      color: colorScheme.primary,
      width: 2,
    ),
  );
}

/// Canonical Material 3 List-Detail layout wrapper.
///
/// Always wraps [listPane] in a [KeyedSubtree] using [listPaneKey] so that
/// resizing across the 840dp breakpoint reparents the exact list widget subtree,
/// preserving scroll offset, search query, and local controller state.
class MasterDetailLayout extends StatelessWidget {
  final bool isTwoPane;
  final GlobalKey listPaneKey;
  final Widget listPane;
  final Widget detailPane;

  const MasterDetailLayout({
    super.key,
    required this.isTwoPane,
    required this.listPaneKey,
    required this.listPane,
    required this.detailPane,
  });

  @override
  Widget build(BuildContext context) {
    final keyedListPane = KeyedSubtree(
      key: listPaneKey,
      child: listPane,
    );

    if (!isTwoPane) {
      return keyedListPane;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final listWidth = (constraints.maxWidth * 0.42)
            .clamp(320.0, 440.0)
            .clamp(0.0, constraints.maxWidth * 0.5);

        return FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Row(
            key: const ValueKey('master_detail_row'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FocusTraversalOrder(
                order: const NumericFocusOrder(1),
                child: FocusTraversalGroup(
                  child: SizedBox(
                    key: const ValueKey('master_detail_list_pane'),
                    width: listWidth,
                    child: keyedListPane,
                  ),
                ),
              ),
              VerticalDivider(
                key: const ValueKey('master_detail_divider'),
                width: 1,
                thickness: 1,
                color: isDark
                    ? const Color(0xFF2E332F)
                    : const Color(0xFFE2E8F0),
              ),
              Expanded(
                key: const ValueKey('master_detail_detail_pane'),
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(2),
                  child: FocusTraversalGroup(
                    child: Material(
                      color: theme.colorScheme.surface,
                      child: detailPane,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Centered placeholder shown in the trailing detail pane when no item is selected.
class MasterDetailEmptyPane extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const MasterDetailEmptyPane({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                icon,
                size: 56,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline back header shown when drilling into a secondary view within a detail pane.
class MasterDetailBackHeader extends StatelessWidget {
  final String label;
  final VoidCallback onBack;

  const MasterDetailBackHeader({
    super.key,
    required this.label,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('detail_pane_back_button'),
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back, size: 18),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
        ),
      ),
    );
  }
}
