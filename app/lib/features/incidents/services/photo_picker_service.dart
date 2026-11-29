import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'photo_compressor.dart';
import 'photo_constants.dart';

class PickedPhotoData {
  final Uint8List bytes;
  final String mimeType;

  const PickedPhotoData({
    required this.bytes,
    this.mimeType = 'image/jpeg',
  });
}

class PhotoPickerService {
  final ImagePicker _picker;

  PhotoPickerService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  Future<PickedPhotoData?> pickFromCamera() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: kMaxPhotoDimension.toDouble(),
      maxHeight: kMaxPhotoDimension.toDouble(),
      imageQuality: kInitialJpegQuality,
    );
    if (file == null) return null;
    final rawBytes = await file.readAsBytes();
    final compressed = await compressPhotoBytes(rawBytes);
    if (compressed == null) return null;
    return PickedPhotoData(bytes: compressed.bytes, mimeType: compressed.mimeType);
  }

  Future<List<PickedPhotoData>> pickFromGallery({int maxCount = kMaxPhotosPerNote}) async {
    if (maxCount <= 0) return const [];
    final List<XFile> files;
    if (maxCount == 1) {
      final single = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: kMaxPhotoDimension.toDouble(),
        maxHeight: kMaxPhotoDimension.toDouble(),
        imageQuality: kInitialJpegQuality,
      );
      files = single != null ? [single] : const [];
    } else {
      files = await _picker.pickMultiImage(
        maxWidth: kMaxPhotoDimension.toDouble(),
        maxHeight: kMaxPhotoDimension.toDouble(),
        imageQuality: kInitialJpegQuality,
        limit: kIsWeb ? null : maxCount,
      );
    }

    final results = <PickedPhotoData>[];
    for (final file in files.take(maxCount)) {
      final rawBytes = await file.readAsBytes();
      final compressed = await compressPhotoBytes(rawBytes);
      if (compressed != null) {
        results.add(PickedPhotoData(bytes: compressed.bytes, mimeType: compressed.mimeType));
      }
    }
    return results;
  }
}

final photoPickerServiceProvider = Provider<PhotoPickerService>((ref) {
  return PhotoPickerService();
});
