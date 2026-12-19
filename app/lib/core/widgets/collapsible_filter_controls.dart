import 'package:material_ui/material_ui.dart';

/// AppBar action button that toggles visibility of a screen's search/filter header
/// and displays a high-contrast badge when minimised with active filters or search.
class FilterVisibilityToggleButton extends StatelessWidget {
  final bool isMinimized;
  final VoidCallback onToggle;
  final int activeFilterCount;
  final bool showCountBadge;
  final IconData expandIcon;
  final IconData collapseIcon;
  final String showTooltip;
  final String hideTooltip;
  final Key? buttonKey;

  const FilterVisibilityToggleButton({
    super.key,
    required this.isMinimized,
    required this.onToggle,
    this.activeFilterCount = 0,
    this.showCountBadge = false,
    this.expandIcon = Icons.filter_list,
    this.collapseIcon = Icons.filter_list_off,
    required this.showTooltip,
    required this.hideTooltip,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    final Widget baseIcon = Icon(isMinimized ? expandIcon : collapseIcon);
    final Widget iconWidget;
    if (isMinimized && activeFilterCount > 0) {
      if (showCountBadge) {
        iconWidget = Badge.count(
          count: activeFilterCount,
          backgroundColor: const Color(0xFFB91C1C),
          textColor: Colors.white,
          child: baseIcon,
        );
      } else {
        iconWidget = Badge(
          smallSize: 8,
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFFFACC15)
              : const Color(0xFFB91C1C),
          child: baseIcon,
        );
      }
    } else {
      iconWidget = baseIcon;
    }

    return IconButton(
      key: buttonKey,
      icon: iconWidget,
      tooltip: isMinimized ? showTooltip : hideTooltip,
      onPressed: () {
        if (!isMinimized) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
        onToggle();
      },
    );
  }
}

/// Smoothly collapses or expands a search/filter header while removing hidden
/// interactive widgets from the tree when minimised.
class CollapsibleFilterContainer extends StatelessWidget {
  final bool isMinimized;
  final Widget child;
  final Duration duration;

  const CollapsibleFilterContainer({
    super.key,
    required this.isMinimized,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSize(
        duration: duration,
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        child: isMinimized
            ? const SizedBox(width: double.infinity)
            : child,
      ),
    );
  }
}
