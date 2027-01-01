import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../layout/window_size_class.dart';

/// Shared responsive viewport breakpoints aligned with Material 3 window size classes.
abstract final class ResponsiveBreakpoints {
  /// Compact viewport ceiling (`< 600dp` stays unchanged from mobile layout).
  static const double compact = WindowBreakpoints.medium;

  /// Expanded viewport threshold for 2-column grids on Home and Event Selection.
  static const double expanded = WindowBreakpoints.expanded;

  /// Threshold for 2-column note card grid on Notes (`IncidentLoggerScreen`).
  static const double notesGrid = 900.0;
}

/// Shared maximum content widths for readable line lengths, forms, and multi-column grids.
abstract final class ResponsiveMaxWidths {
  /// Readable prose line length (~45-75 chars/line) for Privacy Policy and Change Log.
  static const double prose = 680.0;

  /// Bounded single-column width for forms, settings, search headers, and reports.
  static const double form = 720.0;

  /// Bounded width for Home quick actions, primary CTA, and welcome card.
  static const double homeActions = 720.0;

  /// Bounded width for 2-column card grids on wide tablets, desktops, and ultrawides.
  static const double twoColumnGrid = 1120.0;
}

/// Constrains child content to [maxWidth] and centers it while letting parent
/// scrollables, scrollbars, and refresh indicators span the full viewport width.
class ResponsiveContentContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  const ResponsiveContentContainer({
    super.key,
    required this.child,
    this.maxWidth = ResponsiveMaxWidths.form,
    this.padding,
    this.alignment = Alignment.topCenter,
  });

  /// Computes symmetric horizontal padding for a full-bleed scrollable so that
  /// its children stay bounded to [maxContentWidth] on wide viewports while
  /// returning [basePadding] unchanged when narrower than [maxContentWidth].
  static EdgeInsets listPadding(
    double viewportWidth, {
    required double maxContentWidth,
    EdgeInsets basePadding = const EdgeInsets.all(16.0),
  }) {
    final horizontal = (viewportWidth - maxContentWidth) / 2.0;
    return EdgeInsets.fromLTRB(
      math.max(basePadding.left, horizontal),
      basePadding.top,
      math.max(basePadding.right, horizontal),
      basePadding.bottom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget constrained = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(
        width: double.infinity,
        child: child,
      ),
    );

    final Widget aligned = Align(
      alignment: alignment,
      heightFactor: 1.0,
      child: constrained,
    );

    if (padding != null) {
      return Padding(
        padding: padding!,
        child: aligned,
      );
    }
    return aligned;
  }
}

/// Builds a single row of up to [crossAxisCount] cards starting at [startIndex].
///
/// Avoids fixed `childAspectRatio` grids so cards grow naturally with content
/// and enlarged system text scaling. Keep [equalizeRowHeights] `false` when
/// cards contain widgets (such as horizontal `ListView`s) that cannot report
/// intrinsic dimensions.
Widget buildResponsiveCardRow({
  required BuildContext context,
  required int startIndex,
  required int itemCount,
  required int crossAxisCount,
  required IndexedWidgetBuilder itemBuilder,
  double crossAxisSpacing = 12.0,
  bool equalizeRowHeights = false,
}) {
  if (crossAxisCount <= 1) {
    return itemBuilder(context, startIndex);
  }

  final children = <Widget>[];
  for (var col = 0; col < crossAxisCount; col++) {
    if (col > 0) {
      children.add(SizedBox(width: crossAxisSpacing));
    }
    final itemIndex = startIndex + col;
    if (itemIndex < itemCount) {
      children.add(Expanded(child: itemBuilder(context, itemIndex)));
    } else {
      children.add(const Expanded(child: SizedBox.shrink()));
    }
  }

  final row = Row(
    crossAxisAlignment:
        equalizeRowHeights ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
    children: children,
  );

  if (equalizeRowHeights) {
    return IntrinsicHeight(child: row);
  }
  return row;
}

/// Builds a list of responsive card rows interleaved with [mainAxisSpacing].
List<Widget> buildResponsiveCardRows({
  required BuildContext context,
  required int itemCount,
  required int crossAxisCount,
  required IndexedWidgetBuilder itemBuilder,
  double crossAxisSpacing = 12.0,
  double mainAxisSpacing = 12.0,
  bool equalizeRowHeights = false,
}) {
  if (itemCount <= 0) return const [];
  final effectiveColumns = crossAxisCount <= 1 ? 1 : crossAxisCount;
  final rowCount = (itemCount + effectiveColumns - 1) ~/ effectiveColumns;
  final rows = <Widget>[];

  for (var rowIndex = 0; rowIndex < rowCount; rowIndex++) {
    if (rowIndex > 0 && mainAxisSpacing > 0) {
      rows.add(SizedBox(height: mainAxisSpacing));
    }
    rows.add(
      buildResponsiveCardRow(
        context: context,
        startIndex: rowIndex * effectiveColumns,
        itemCount: itemCount,
        crossAxisCount: effectiveColumns,
        itemBuilder: itemBuilder,
        crossAxisSpacing: crossAxisSpacing,
        equalizeRowHeights: equalizeRowHeights,
      ),
    );
  }

  return rows;
}

/// Non-scrollable multi-column card layout widget for embedding inside a `ListView`.
class ResponsiveCardGrid extends StatelessWidget {
  final int itemCount;
  final int crossAxisCount;
  final IndexedWidgetBuilder itemBuilder;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final bool equalizeRowHeights;

  const ResponsiveCardGrid({
    super.key,
    required this.itemCount,
    required this.crossAxisCount,
    required this.itemBuilder,
    this.crossAxisSpacing = 12.0,
    this.mainAxisSpacing = 12.0,
    this.equalizeRowHeights = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: buildResponsiveCardRows(
        context: context,
        itemCount: itemCount,
        crossAxisCount: crossAxisCount,
        itemBuilder: itemBuilder,
        crossAxisSpacing: crossAxisSpacing,
        mainAxisSpacing: mainAxisSpacing,
        equalizeRowHeights: equalizeRowHeights,
      ),
    );
  }
}
