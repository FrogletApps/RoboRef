import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'photo_compressor.dart';

class _CompressRequest {
  final Uint8List rawBytes;
  final int maxDimension;
  final int maxSizeBytes;
  final int initialQuality;

  const _CompressRequest({
    required this.rawBytes,
    required this.maxDimension,
    required this.maxSizeBytes,
    required this.initialQuality,
  });
}

Uint8List? _compressOnIsolate(_CompressRequest req) {
  final decoded = img.decodeImage(req.rawBytes);
  if (decoded == null) return null;

  // Apply EXIF orientation to pixels before stripping EXIF metadata on re-encode
  var working = img.bakeOrientation(decoded);

  img.Image resizeIfNeeded(img.Image source, int maxDim) {
    if (source.width <= maxDim && source.height <= maxDim) {
      return source;
    }
    if (source.width >= source.height) {
      return img.copyResize(
        source,
        width: maxDim,
        interpolation: img.Interpolation.linear,
      );
    } else {
      return img.copyResize(
        source,
        height: maxDim,
        interpolation: img.Interpolation.linear,
      );
    }
  }

  working = resizeIfNeeded(working, req.maxDimension);

  final qualities = <int>[
    req.initialQuality,
    55,
    42,
    30,
  ].where((q) => q <= req.initialQuality).toSet().toList()
    ..sort((a, b) => b.compareTo(a));

  Uint8List? best;
  for (final q in qualities) {
    final encoded = Uint8List.fromList(img.encodeJpg(working, quality: q));
    best = encoded;
    if (encoded.lengthInBytes <= req.maxSizeBytes) {
      return encoded;
    }
  }

  // Fallback: downscale further if a very high-entropy image still exceeds maxSizeBytes
  for (final fallbackDim in [800, 640, 480]) {
    if (fallbackDim >= req.maxDimension) continue;
    final smaller = resizeIfNeeded(working, fallbackDim);
    for (final q in [55, 40, 28]) {
      final encoded = Uint8List.fromList(img.encodeJpg(smaller, quality: q));
      best = encoded;
      if (encoded.lengthInBytes <= req.maxSizeBytes) {
        return encoded;
      }
    }
  }

  if (best != null && best.lengthInBytes <= req.maxSizeBytes) {
    return best;
  }
  return null;
}

Future<CompressedPhotoResult?> compressPhotoBytesImpl(
  Uint8List rawBytes, {
  required int maxDimension,
  required int maxSizeBytes,
  required int initialQuality,
}) async {
  if (rawBytes.isEmpty) return null;
  final compressed = await compute(
    _compressOnIsolate,
    _CompressRequest(
      rawBytes: rawBytes,
      maxDimension: maxDimension,
      maxSizeBytes: maxSizeBytes,
      initialQuality: initialQuality,
    ),
  );
  if (compressed == null) return null;
  return CompressedPhotoResult(bytes: compressed, mimeType: 'image/jpeg');
}
