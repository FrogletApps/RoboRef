import 'dart:convert';

const int kMaxPhotosPerNote = 20;
const int kMaxPhotoDimension = 1024;
const int kMaxPhotoSizeBytes = 250 * 1024; // 250 KB hard cap
const int kInitialJpegQuality = 70;

List<String> parsePhotoIdsList(String? photoIdsJson) {
  if (photoIdsJson == null || photoIdsJson.trim().isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(photoIdsJson);
    return parsePhotoIdsDynamic(decoded);
  } catch (_) {
    return const [];
  }
}

List<String> parsePhotoIdsDynamic(dynamic raw) {
  if (raw == null) return const [];
  dynamic decoded = raw;
  if (raw is String) {
    if (raw.trim().isEmpty) return const [];
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const [];
    }
  }
  if (decoded is! List) return const [];

  final seen = <String>{};
  final result = <String>[];
  for (final item in decoded) {
    final clean = item?.toString().trim() ?? '';
    if (clean.isEmpty || clean.length > 64) continue;
    if (seen.add(clean)) {
      result.add(clean);
      if (result.length >= kMaxPhotosPerNote) break;
    }
  }
  return result;
}
