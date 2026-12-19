import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../routing/app_router.dart';

/// Clickable RoboRef logo button displayed on the left of every page header.
///
/// Tapping returns to the RoboRef home page (`/`).
class RoboRefAppBarLogo extends StatelessWidget {
  final VoidCallback? onPressed;

  const RoboRefAppBarLogo({
    super.key,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8.0),
      child: IconButton(
        key: const ValueKey('roboref_header_logo_button'),
        padding: const EdgeInsets.all(6.0),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        tooltip: context.l10n.headerRoboRefHomeTooltip,
        onPressed: onPressed ?? () => AppRouter.goHome(context),
        icon: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF3F3F46)
                  : Colors.white.withValues(alpha: 0.35),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/icons/roboref-192x192.png',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

/// Shared application header bar used across all top-level and workspace screens.
///
/// Displays the clickable RoboRef logo on the left to return home, while
/// inheriting colors and typography from the active `AppBarTheme`.
class RoboRefAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onLogoPressed;

  const RoboRefAppBar({
    super.key,
    required this.title,
    this.actions,
    this.bottom,
    this.onLogoPressed,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0.0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: 56,
      titleSpacing: 6,
      leading: RoboRefAppBarLogo(onPressed: onLogoPressed),
      title: title,
      actions: actions,
      bottom: bottom,
    );
  }
}
