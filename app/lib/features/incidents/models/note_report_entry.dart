import 'dart:convert';

class NoteReportEntry {
  final String reportedBy;
  final String reportedByDeviceId;
  final int reportedAt;

  const NoteReportEntry({
    required this.reportedBy,
    required this.reportedByDeviceId,
    required this.reportedAt,
  });

  String keyForNote(String noteId) =>
      '${noteId.trim()}|${reportedByDeviceId.trim()}|$reportedAt';

  Map<String, dynamic> toJson() {
    return {
      'reportedBy': reportedBy,
      'reportedByDeviceId': reportedByDeviceId,
      'reportedAt': reportedAt,
    };
  }

  factory NoteReportEntry.fromJson(Map<String, dynamic> json) {
    final reportedAtRaw = json['reportedAt'];
    final reportedAt = reportedAtRaw is num
        ? reportedAtRaw.toInt()
        : int.tryParse(reportedAtRaw?.toString() ?? '') ?? 0;

    return NoteReportEntry(
      reportedBy: json['reportedBy']?.toString() ?? '',
      reportedByDeviceId: json['reportedByDeviceId']?.toString() ?? '',
      reportedAt: reportedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NoteReportEntry &&
        other.reportedBy == reportedBy &&
        other.reportedByDeviceId == reportedByDeviceId &&
        other.reportedAt == reportedAt;
  }

  @override
  int get hashCode => Object.hash(reportedBy, reportedByDeviceId, reportedAt);
}

List<NoteReportEntry> parseNoteReports(String? reportsJson) {
  if (reportsJson == null || reportsJson.trim().isEmpty) {
    return const [];
  }
  try {
    final decoded = jsonDecode(reportsJson);
    return parseNoteReportsDynamic(decoded);
  } catch (_) {
    return const [];
  }
}

List<NoteReportEntry> parseNoteReportsDynamic(dynamic raw) {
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

  final entries = <NoteReportEntry>[];
  for (final item in decoded) {
    if (item is Map) {
      final entry = NoteReportEntry.fromJson(Map<String, dynamic>.from(item));
      if (entry.reportedByDeviceId.trim().isNotEmpty ||
          entry.reportedBy.trim().isNotEmpty) {
        entries.add(entry);
      }
    }
  }
  entries.sort((a, b) => a.reportedAt.compareTo(b.reportedAt));
  return entries;
}

String encodeNoteReports(List<NoteReportEntry> entries) {
  final sorted = List<NoteReportEntry>.from(entries)
    ..sort((a, b) => a.reportedAt.compareTo(b.reportedAt));
  return jsonEncode(sorted.map((e) => e.toJson()).toList());
}

List<NoteReportEntry> mergeNoteReports(
  List<NoteReportEntry> local,
  List<NoteReportEntry> remote,
) {
  if (local.isEmpty && remote.isEmpty) return const [];
  if (local.isEmpty) {
    return List<NoteReportEntry>.from(remote)
      ..sort((a, b) => a.reportedAt.compareTo(b.reportedAt));
  }
  if (remote.isEmpty) {
    return List<NoteReportEntry>.from(local)
      ..sort((a, b) => a.reportedAt.compareTo(b.reportedAt));
  }

  final mergedByKey = <String, NoteReportEntry>{};
  String keyFor(NoteReportEntry e) {
    final deviceId = e.reportedByDeviceId.trim();
    if (deviceId.isNotEmpty) {
      return '$deviceId|${e.reportedAt}';
    }
    return '${e.reportedBy.trim()}|${e.reportedAt}';
  }

  for (final entry in local) {
    mergedByKey[keyFor(entry)] = entry;
  }
  for (final entry in remote) {
    mergedByKey[keyFor(entry)] = entry;
  }

  final merged = mergedByKey.values.toList()
    ..sort((a, b) => a.reportedAt.compareTo(b.reportedAt));
  return merged;
}
