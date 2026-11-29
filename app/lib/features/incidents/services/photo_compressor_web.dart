import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'photo_compressor.dart';

Future<Uint8List?> _canvasToJpegBytes(
  web.HTMLCanvasElement canvas,
  double quality,
) {
  final completer = Completer<Uint8List?>();
  canvas.toBlob(
    ((web.Blob? blob) {
      if (blob == null) {
        completer.complete(null);
        return;
      }
      blob.arrayBuffer().toDart.then((jsBuf) {
        completer.complete(jsBuf.toDart.asUint8List());
      }).catchError((_) {
        completer.complete(null);
      });
    }).toJS,
    'image/jpeg',
    quality.toJS,
  );
  return completer.future;
}

Future<CompressedPhotoResult?> compressPhotoBytesImpl(
  Uint8List rawBytes, {
  required int maxDimension,
  required int maxSizeBytes,
  required int initialQuality,
}) async {
  if (rawBytes.isEmpty) return null;

  final blob = web.Blob(<JSAny>[rawBytes.toJS].toJS);
  final objectUrl = web.URL.createObjectURL(blob);

  try {
    final image = web.HTMLImageElement();
    final loadCompleter = Completer<bool>();
    image.onLoad.first.then((_) {
      if (!loadCompleter.isCompleted) loadCompleter.complete(true);
    });
    image.onError.first.then((_) {
      if (!loadCompleter.isCompleted) loadCompleter.complete(false);
    });
    image.src = objectUrl;

    final loaded = await loadCompleter.future;
    if (!loaded || image.naturalWidth <= 0 || image.naturalHeight <= 0) {
      return null;
    }

    Future<Uint8List?> renderAt(int maxDim, int qualityPercent) async {
      final srcW = image.naturalWidth;
      final srcH = image.naturalHeight;
      double scale = 1.0;
      if (srcW > maxDim || srcH > maxDim) {
        scale = srcW >= srcH ? maxDim / srcW : maxDim / srcH;
      }
      final targetW = (srcW * scale).round().clamp(1, maxDim);
      final targetH = (srcH * scale).round().clamp(1, maxDim);

      final canvas = web.HTMLCanvasElement()
        ..width = targetW
        ..height = targetH;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (ctx == null) return null;
      ctx.drawImage(image, 0, 0, targetW.toDouble(), targetH.toDouble());
      return _canvasToJpegBytes(canvas, qualityPercent / 100.0);
    }

    final qualities = <int>[
      initialQuality,
      55,
      42,
      30,
    ].where((q) => q <= initialQuality).toSet().toList()
      ..sort((a, b) => b.compareTo(a));

    for (final q in qualities) {
      final encoded = await renderAt(maxDimension, q);
      if (encoded != null && encoded.lengthInBytes <= maxSizeBytes) {
        return CompressedPhotoResult(bytes: encoded, mimeType: 'image/jpeg');
      }
    }

    for (final fallbackDim in [800, 640, 480]) {
      if (fallbackDim >= maxDimension) continue;
      for (final q in [55, 40, 28]) {
        final encoded = await renderAt(fallbackDim, q);
        if (encoded != null && encoded.lengthInBytes <= maxSizeBytes) {
          return CompressedPhotoResult(bytes: encoded, mimeType: 'image/jpeg');
        }
      }
    }

    return null;
  } finally {
    web.URL.revokeObjectURL(objectUrl);
  }
}
