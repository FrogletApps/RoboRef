import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

export 'package:qr/qr.dart' show QrErrorCorrectLevel;

/// Renders a crisp, gapless square-module QR code using `package:qr`.
///
/// Callers must wrap this widget in `Semantics(container: true, image: true,
/// label: ..., excludeSemantics: true)` per RoboRef accessibility guidelines.
class QrImageView extends StatefulWidget {
  final String data;
  final double? size;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color foregroundColor;
  final QrErrorCorrectLevel errorCorrectionLevel;

  const QrImageView({
    super.key,
    required this.data,
    this.size,
    this.padding = const EdgeInsets.all(10.0),
    this.backgroundColor = Colors.transparent,
    this.foregroundColor = Colors.black,
    this.errorCorrectionLevel = QrErrorCorrectLevel.medium,
  });

  @override
  State<QrImageView> createState() => _QrImageViewState();
}

class _QrImageViewState extends State<QrImageView> {
  QrImage? _qrImage;

  @override
  void initState() {
    super.initState();
    _rebuildQrImage();
  }

  @override
  void didUpdateWidget(covariant QrImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data ||
        oldWidget.errorCorrectionLevel != widget.errorCorrectionLevel) {
      _rebuildQrImage();
    }
  }

  void _rebuildQrImage() {
    try {
      final qrCode = QrCode(
        payload: QrPayload.fromString(widget.data),
        errorCorrectLevel: widget.errorCorrectionLevel,
      );
      _qrImage = QrImage(qrCode);
    } on InputTooLongException {
      _qrImage = null;
    }
  }

  Widget _buildSquare(double edgeLength) {
    return Container(
      width: edgeLength,
      height: edgeLength,
      color: widget.backgroundColor,
      padding: widget.padding,
      child: CustomPaint(
        size: Size.infinite,
        painter: _QrCodePainter(
          qrImage: _qrImage,
          foregroundColor: widget.foregroundColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final explicitSize = widget.size;
    if (explicitSize != null) {
      return _buildSquare(explicitSize);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final shortest = constraints.biggest.shortestSide;
        return _buildSquare(shortest.isFinite ? shortest : 0.0);
      },
    );
  }
}

class _QrCodePainter extends CustomPainter {
  final QrImage? qrImage;
  final Color foregroundColor;

  const _QrCodePainter({
    required this.qrImage,
    required this.foregroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final image = qrImage;
    final side = size.shortestSide;
    if (image == null || side <= 0) return;

    final moduleCount = image.moduleCount;
    if (moduleCount <= 0) return;

    final offsetX = (size.width - side) / 2.0;
    final offsetY = (size.height - side) / 2.0;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    for (var row = 0; row < moduleCount; row++) {
      final top = offsetY + (row * side) / moduleCount;
      final bottom = offsetY + ((row + 1) * side) / moduleCount;
      var col = 0;
      while (col < moduleCount) {
        if (!image.isDark(row, col)) {
          col++;
          continue;
        }
        var endCol = col + 1;
        while (endCol < moduleCount && image.isDark(row, endCol)) {
          endCol++;
        }
        final left = offsetX + (col * side) / moduleCount;
        final right = offsetX + (endCol * side) / moduleCount;
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), paint);
        col = endCol;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) {
    return oldDelegate.qrImage != qrImage ||
        oldDelegate.foregroundColor != foregroundColor;
  }
}
