import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../database/app_database.dart';
import '../../incidents/models/note_report_entry.dart';
import '../../incidents/state/incident_controller.dart';
import '../../settings/state/sync_settings_controller.dart';

class ReportedNoteItem {
  final IncidentNote note;
  final List<NoteReportEntry> reports;

  const ReportedNoteItem({
    required this.note,
    required this.reports,
  });

  int get latestReportedAt =>
      reports.isEmpty ? 0 : reports.map((r) => r.reportedAt).reduce((a, b) => a > b ? a : b);
}

/// Manages locally hidden/muted participant `deviceId`s for the active event SKU.
class HiddenParticipantsNotifier extends Notifier<Set<String>> {
  static String prefKeyForSku(String sku) =>
      'hidden_participants_${sku.trim().toUpperCase()}';

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  String _activeSku = '';

  @override
  Set<String> build() {
    String sku = '';
    try {
      sku = ref.watch(syncSettingsProvider.select((s) => s.currentSku));
    } catch (_) {}
    _activeSku = sku.trim().toUpperCase();
    return _readForSku(_activeSku);
  }

  Set<String> _readForSku(String sku) {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return const {};
    final list = _prefs?.getStringList(prefKeyForSku(cleanSku));
    if (list == null || list.isEmpty) return const {};
    return list.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  Future<void> hideParticipant({
    required String sku,
    required String deviceId,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    final cleanDeviceId = deviceId.trim();
    if (cleanSku.isEmpty || cleanDeviceId.isEmpty) return;

    final updated = {..._readForSku(cleanSku), cleanDeviceId};
    await _prefs?.setStringList(prefKeyForSku(cleanSku), updated.toList()..sort());
    if (ref.mounted && cleanSku == _activeSku) {
      state = updated;
    }
  }

  Future<void> unhideParticipant({
    required String sku,
    required String deviceId,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    final cleanDeviceId = deviceId.trim();
    if (cleanSku.isEmpty || cleanDeviceId.isEmpty) return;

    final updated = Set<String>.from(_readForSku(cleanSku))..remove(cleanDeviceId);
    if (updated.isEmpty) {
      await _prefs?.remove(prefKeyForSku(cleanSku));
    } else {
      await _prefs?.setStringList(prefKeyForSku(cleanSku), updated.toList()..sort());
    }
    if (ref.mounted && cleanSku == _activeSku) {
      state = updated;
    }
  }

  bool isHidden(String deviceId) => state.contains(deviceId.trim());
}

final hiddenParticipantsProvider =
    NotifierProvider<HiddenParticipantsNotifier, Set<String>>(
  HiddenParticipantsNotifier.new,
);

/// Tracks which user reports the event admin has acknowledged/viewed for the active SKU.
class SeenReportsNotifier extends Notifier<Set<String>> {
  static String prefKeyForSku(String sku) =>
      'admin_seen_report_keys_${sku.trim().toUpperCase()}';

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  String _activeSku = '';

  @override
  Set<String> build() {
    String sku = '';
    try {
      sku = ref.watch(syncSettingsProvider.select((s) => s.currentSku));
    } catch (_) {}
    _activeSku = sku.trim().toUpperCase();
    return _readForSku(_activeSku);
  }

  Set<String> _readForSku(String sku) {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return const {};
    final list = _prefs?.getStringList(prefKeyForSku(cleanSku));
    if (list == null || list.isEmpty) return const {};
    return list.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  Future<void> markReportsSeen({
    required String sku,
    required Iterable<String> activeReportKeys,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return;
    final cleanKeys = activeReportKeys
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final updated = {..._readForSku(cleanSku), ...cleanKeys};
    if (updated.isEmpty) {
      await _prefs?.remove(prefKeyForSku(cleanSku));
    } else {
      await _prefs?.setStringList(prefKeyForSku(cleanSku), updated.toList()..sort());
    }
    if (ref.mounted && cleanSku == _activeSku) {
      state = updated;
    }
  }

  Future<void> clearSeenReports(String sku) async {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return;
    await _prefs?.remove(prefKeyForSku(cleanSku));
    if (ref.mounted && cleanSku == _activeSku) {
      state = const {};
    }
  }
}

final seenReportsProvider =
    NotifierProvider<SeenReportsNotifier, Set<String>>(
  SeenReportsNotifier.new,
);

/// All active (non-deleted) notes in the active event that have at least one user report,
/// ordered with the most recently reported note first.
final reportedNotesProvider = Provider.autoDispose<List<ReportedNoteItem>>((ref) {
  final notes = ref.watch(rawActiveTournamentNotesProvider).value ?? const <IncidentNote>[];
  final reported = <ReportedNoteItem>[];
  for (final note in notes) {
    final reports = parseNoteReports(note.reportsJson);
    if (reports.isNotEmpty) {
      reported.add(ReportedNoteItem(note: note, reports: reports));
    }
  }
  reported.sort((a, b) => b.latestReportedAt.compareTo(a.latestReportedAt));
  return reported;
});

/// All active report keys across all reported notes in the active event.
final activeReportKeysProvider = Provider.autoDispose<Set<String>>((ref) {
  final reportedNotes = ref.watch(reportedNotesProvider);
  final keys = <String>{};
  for (final item in reportedNotes) {
    for (final report in item.reports) {
      keys.add(report.keyForNote(item.note.id));
    }
  }
  return keys;
});

/// Total number of reports across active notes in the current event.
final totalReportCountProvider = Provider.autoDispose<int>((ref) {
  final reportedNotes = ref.watch(reportedNotesProvider);
  var total = 0;
  for (final item in reportedNotes) {
    total += item.reports.length;
  }
  return total;
});

/// Number of reports not yet acknowledged by tapping User Reports.
final unreadReportCountProvider = Provider.autoDispose<int>((ref) {
  final activeKeys = ref.watch(activeReportKeysProvider);
  if (activeKeys.isEmpty) return 0;
  final seenKeys = ref.watch(seenReportsProvider);
  var unread = 0;
  for (final key in activeKeys) {
    if (!seenKeys.contains(key)) {
      unread++;
    }
  }
  return unread;
});
