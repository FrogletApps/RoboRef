import 'package:flutter/widgets.dart';

/// Material 3 window width breakpoints in logical pixels (dp).
abstract final class WindowBreakpoints {
  /// Compact -> Medium boundary (tablets portrait, unfolded foldables, landscape phones).
  static const double medium = 600.0;

  /// Medium -> Expanded boundary (tablets landscape, small laptops).
  static const double expanded = 840.0;

  /// Expanded -> Large boundary (desktop, Chromebook, wide windows).
  static const double large = 1200.0;
}

/// Material 3 window size classification based on available logical width.
enum WindowSizeClass {
  compact,
  medium,
  expanded,
  large;

  static WindowSizeClass fromWidth(double width) {
    if (width >= WindowBreakpoints.large) return WindowSizeClass.large;
    if (width >= WindowBreakpoints.expanded) return WindowSizeClass.expanded;
    if (width >= WindowBreakpoints.medium) return WindowSizeClass.medium;
    return WindowSizeClass.compact;
  }

  static WindowSizeClass of(BuildContext context) {
    return fromWidth(MediaQuery.sizeOf(context).width);
  }

  bool get isCompact => this == WindowSizeClass.compact;
  bool get isMedium => this == WindowSizeClass.medium;
  bool get isExpanded => this == WindowSizeClass.expanded;
  bool get isLarge => this == WindowSizeClass.large;

  /// Whether top-level workspace navigation uses a leading `NavigationRail`.
  bool get usesNavigationRail => !isCompact;

  /// Whether the leading `NavigationRail` supports the extended (inline label) state.
  bool get supportsExtendedNavigationRail => isLarge;

  /// Whether list-detail screens (Matches, Teams, Rules) display a 2-pane layout (`>= 840dp`).
  bool get usesTwoPaneLayout => isExpanded || isLarge;
}
