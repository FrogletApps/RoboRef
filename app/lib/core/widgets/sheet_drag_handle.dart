import 'package:material_ui/material_ui.dart';

/// Decorative modal bottom sheet drag handle excluded from screen reader semantics.
class SheetDragHandle extends StatelessWidget {
  final double width;
  final double height;
  final EdgeInsetsGeometry margin;
  final Color? color;

  const SheetDragHandle({
    super.key,
    this.width = 40,
    this.height = 4,
    this.margin = EdgeInsets.zero,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.outlineVariant;

    return ExcludeSemantics(
      child: Center(
        child: Container(
          margin: margin,
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: effectiveColor,
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
      ),
    );
  }
}
