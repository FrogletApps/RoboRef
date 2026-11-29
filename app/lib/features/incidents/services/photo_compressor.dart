import 'dart:typed_data';
import 'photo_constants.dart';
import 'photo_compressor_io.dart'
    if (dart.library.js_interop) 'photo_compressor_web.dart' as impl;

class CompressedPhotoResult {
  final Uint8List bytes;
  final String mimeType;

  const CompressedPhotoResult({
    required this.bytes,
    this.mimeType = 'image/jpeg',
  });
}

/// Resizes an image to at most [maxDimension] px on its longest edge,
/// strips EXIF/GPS metadata by re-encoding to clean JPEG, and steps down
/// quality/dimensions if needed so the output is <= [maxSizeBytes].
Future<CompressedPhotoResult?> compressPhotoBytes(
  Uint8List rawBytes, {
  int maxDimension = kMaxPhotoDimension,
  int maxSizeBytes = kMaxPhotoSizeBytes,
  int initialQuality = kInitialJpegQuality,
}) {
  return impl.compressPhotoBytesImpl(
    rawBytes,
    maxDimension: maxDimension,
    maxSizeBytes: maxSizeBytes,
    initialQuality: initialQuality,
  );
}
