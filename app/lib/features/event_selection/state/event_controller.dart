import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import '../../../database/app_database.dart';
import '../../event_data/services/vex_events_client.dart';
import '../../incidents/state/incident_controller.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../sharing/state/share_controller.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/sku_utils.dart';
import '../models/event_model.dart';

/// Stream of recent events for the home screen
final recentEventsStreamProvider = StreamProvider.autoDispose<List<Event>>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      return db.watchRecentEvents(limit: 20);
    } catch (_) {
      return Stream.value(<Event>[]);
    }
  },
  retry: (_, __) => null,
);

/// Active event details provider - reactive stream for real-time UI updates
final activeEventProvider = StreamProvider.autoDispose<Event?>(
  (ref) {
    try {
      final db = ref.watch(databaseProvider);
      final currentSku = ref.watch(syncSettingsProvider.select((s) => s.currentSku));
      return db.watchEventBySku(currentSku);
    } catch (_) {
      return Stream.value(null);
    }
  },
  retry: (_, __) => null,
);

/// Resolves the active Escalate to DQ threshold for the current event.
///
/// Priority:
/// 1. Live shared session threshold (for shared events matching current SKU)
/// 2. Persisted per-event override in SQLite
/// 3. Global default from App Settings
final activeEventEscalateToDqThresholdProvider = Provider<int>((ref) {
  final currentSku =
      ref.watch(syncSettingsProvider.select((s) => s.currentSku)).trim().toUpperCase();
  final defaultThreshold =
      ref.watch(syncSettingsProvider.select((s) => s.defaultEscalateToDqThreshold));
  final event = ref.watch(activeEventProvider).value;
  final shareState = ref.watch(shareControllerProvider);

  if (shareState.isShared &&
      shareState.sku.trim().toUpperCase() == currentSku &&
      shareState.escalateToDqThreshold != null) {
    return normalizeEscalateToDqThreshold(
      shareState.escalateToDqThreshold,
      fallback: defaultThreshold,
    );
  }
  if (event != null &&
      event.sku.trim().toUpperCase() == currentSku &&
      event.escalateToDqThreshold != null) {
    return normalizeEscalateToDqThreshold(
      event.escalateToDqThreshold,
      fallback: defaultThreshold,
    );
  }
  return normalizeEscalateToDqThreshold(defaultThreshold);
});



final vexEventsClientProvider = Provider<VexEventsClient>((ref) {
  final serverUrl = ref.watch(syncSettingsProvider.select((s) => s.serverUrl));
  return VexEventsClient(
    serverUrl: serverUrl,
  );
});

class EventController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  AppDatabase get _db => ref.read(databaseProvider);
  VexEventsClient get _client => ref.read(vexEventsClientProvider);

  /// Select an event, saving it to database and updating active SKU
  Future<void> selectEvent({
    required String sku,
    required String name,
    required String program,
    required String season,
    required String startDate,
    required String endDate,
    String? venue,
    String? city,
    String? region,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. Immediately update active SKU in sync settings so state updates instantaneously
    ref.read(syncSettingsProvider.notifier).setSku(cleanSku);

    // 2. Persist into SQLite database
    try {
      await _db.upsertEvent(
        EventsCompanion(
          sku: Value(cleanSku),
          name: Value(name),
          program: Value(program),
          season: Value(season),
          startDate: Value(startDate),
          endDate: Value(endDate),
          venue: Value(venue),
          city: Value(city),
          region: Value(region),
          isHidden: const Value(false),
          updatedAt: Value(now),
        ),
      );
    } catch (_) {
      // Database write error should not prevent in-memory active tournament selection
    }
  }

  /// Ingests full tournament data (teams & match schedule) from VEX Events API and activates it
  Future<VexEventsFetchResult> importAndSelectEvent({
    required EventModel event,
  }) async {
    state = const AsyncValue.loading();
    try {
      final result = await _client.fetchTournamentData(
        sku: event.sku,
        db: _db,
        eventId: event.id,
        defaultEventName: event.name,
        defaultProgram: event.program,
        forceRefresh: true,
      );

      if (result.success) {
        ref.read(syncSettingsProvider.notifier).setSku(event.sku);
        state = const AsyncValue.data(null);
      } else {
        state = AsyncValue.error(
          result.errorMessage ?? lookupL10n().errorFailedToLoadTournamentData,
          StackTrace.current,
        );
      }
      return result;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return VexEventsFetchResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Add a custom or manual event
  Future<void> addManualEvent({
    required String sku,
    String? name,
    String? program,
    String? venue,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    final detectedProg = program ?? getSkuProgram(cleanSku);
    final eventName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : '$detectedProg Tournament ($cleanSku)';
    final now = DateTime.now().toIso8601String();

    await selectEvent(
      sku: cleanSku,
      name: eventName,
      program: detectedProg,
      season: '2026-2027',
      startDate: now,
      endDate: now,
      venue: venue,
    );
  }

  /// Hide an event from the recent list
  Future<void> hideEvent(String sku) async {
    await _db.hideEvent(sku);
  }

  /// Delete an event completely
  Future<void> deleteEvent(String sku) async {
    await _db.deleteEvent(sku);
  }
}

final eventControllerProvider =
    NotifierProvider<EventController, AsyncValue<void>>(EventController.new);
