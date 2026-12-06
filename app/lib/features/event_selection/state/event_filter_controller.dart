import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/utils/event_regions.dart';
import '../../settings/state/sync_settings_controller.dart';

/// Strips time-of-day from a [DateTime], returning local midnight for that calendar day.
DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Checks whether two [DateTime] values fall on the same local calendar day.
bool isSameCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class EventFiltersState {
  final Set<String> programs;
  final Set<String> regions;
  final Set<String> divisions;

  /// Custom start date (`null` represents default: today's date).
  final DateTime? startDate;

  /// Custom end date (`null` represents default: no end date).
  final DateTime? endDate;

  const EventFiltersState({
    this.programs = const {},
    this.regions = const {},
    this.divisions = const {},
    this.startDate,
    this.endDate,
  });

  /// Single-value summary getters (returns 'All' when empty)
  String get program => programs.isEmpty
      ? 'All'
      : (programs.length == 1 ? programs.first : programs.join(','));

  String get region => regions.isEmpty
      ? 'All'
      : (regions.length == 1 ? regions.first : regions.join(','));

  String get division => divisions.isEmpty
      ? 'All'
      : (divisions.length == 1 ? divisions.first : divisions.join(','));

  /// Effective start date (defaults to today's local calendar date).
  DateTime effectiveStartDate([DateTime? now]) =>
      startDate ?? dateOnly(now ?? DateTime.now());

  /// Start timestamp for the VEX Events API.
  /// VEX Events treats `start` as a strict `>` boundary on event dates, so
  /// sending 23:59:59Z of the previous calendar day makes the chosen start date inclusive.
  DateTime apiStartDate([DateTime? now]) {
    final d = effectiveStartDate(now);
    return DateTime.utc(d.year, d.month, d.day)
        .subtract(const Duration(seconds: 1));
  }

  /// Inclusive start boundary at 00:00:00Z for local cache filtering and pruning.
  DateTime cacheWindowStart([DateTime? now]) {
    final d = effectiveStartDate(now);
    return DateTime.utc(d.year, d.month, d.day);
  }

  /// End timestamp in UTC at 23:59:59Z when an end date is set, or `null` when open-ended.
  DateTime? get apiEndDate => endDate == null
      ? null
      : DateTime.utc(endDate!.year, endDate!.month, endDate!.day, 23, 59, 59);

  /// Whether a non-default date range is active relative to [now] (today + no end date).
  bool hasCustomDateRangeAt([DateTime? now]) {
    if (endDate != null) return true;
    if (startDate == null) return false;
    return !isSameCalendarDay(startDate!, dateOnly(now ?? DateTime.now()));
  }

  bool get hasCustomDateRange => hasCustomDateRangeAt();

  bool get hasActiveFilters =>
      programs.isNotEmpty ||
      regions.isNotEmpty ||
      divisions.isNotEmpty ||
      hasCustomDateRange;

  int get activeFilterCount =>
      programs.length +
      regions.length +
      divisions.length +
      (hasCustomDateRange ? 1 : 0);

  EventFiltersState copyWith({
    Set<String>? programs,
    Set<String>? regions,
    Set<String>? divisions,
    DateTime? startDate,
    DateTime? endDate,
    bool clearStartDate = false,
    bool clearEndDate = false,
  }) {
    return EventFiltersState(
      programs: programs ?? this.programs,
      regions: regions ?? this.regions,
      divisions: divisions ?? this.divisions,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EventFiltersState &&
        setEquals(other.programs, programs) &&
        setEquals(other.regions, regions) &&
        setEquals(other.divisions, divisions) &&
        other.startDate == startDate &&
        other.endDate == endDate;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAllUnordered(programs),
        Object.hashAllUnordered(regions),
        Object.hashAllUnordered(divisions),
        startDate,
        endDate,
      );
}

class EventFiltersNotifier extends Notifier<EventFiltersState> {
  static const String keyProgram = 'event_filter_program';
  static const String keyRegion = 'event_filter_region';
  static const String keyDivision = 'event_filter_division';

  static const String keyPrograms = 'event_filter_programs';
  static const String keyRegions = 'event_filter_regions';
  static const String keyDivisions = 'event_filter_divisions';

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  static Set<String> _normalizeSet(Iterable<String> values) {
    return Set<String>.unmodifiable(
      values.map((v) => v.trim()).where((v) => v.isNotEmpty && v != 'All'),
    );
  }

  static Set<String> _readPersistedSet(
    SharedPreferences? prefs,
    String listKey,
    String legacyKey,
  ) {
    if (prefs == null) return const {};
    final list = prefs.getStringList(listKey);
    if (list != null) {
      return _normalizeSet(list);
    }
    final legacy = prefs.getString(legacyKey);
    if (legacy != null && legacy.trim().isNotEmpty && legacy.trim() != 'All') {
      return _normalizeSet([legacy]);
    }
    return const {};
  }

  static Set<String> _pruneDivisionsForRegions(
    Set<String> divisions,
    Set<String> regions,
  ) {
    if (divisions.isEmpty || regions.isEmpty) return const {};
    final allowedDivisions = <String>{};
    for (final region in regions) {
      final config = getRegionDivisionConfig(region);
      if (config != null) {
        allowedDivisions.addAll(config.divisions);
      }
    }
    return Set<String>.unmodifiable(
      divisions.where(allowedDivisions.contains),
    );
  }

  void _persistState(EventFiltersState next) {
    final prefs = _prefs;
    if (prefs == null) return;
    prefs.setStringList(keyPrograms, next.programs.toList());
    prefs.setStringList(keyRegions, next.regions.toList());
    prefs.setStringList(keyDivisions, next.divisions.toList());
    prefs.setString(keyProgram, next.program);
    prefs.setString(keyRegion, next.region);
    prefs.setString(keyDivision, next.division);
  }

  @override
  EventFiltersState build() {
    SharedPreferences? prefs;
    try {
      prefs = ref.watch(sharedPreferencesProvider);
    } catch (_) {
      prefs = null;
    }
    final regions = _readPersistedSet(prefs, keyRegions, keyRegion);
    final rawDivisions = _readPersistedSet(prefs, keyDivisions, keyDivision);
    return EventFiltersState(
      programs: _readPersistedSet(prefs, keyPrograms, keyProgram),
      regions: regions,
      divisions: _pruneDivisionsForRegions(rawDivisions, regions),
    );
  }

  void toggleProgram(String program) {
    final clean = program.trim();
    if (clean.isEmpty || clean == 'All') {
      setPrograms(const {});
      return;
    }
    final next = Set<String>.from(state.programs);
    if (!next.add(clean)) {
      next.remove(clean);
    }
    setPrograms(next);
  }

  void setPrograms(Iterable<String> programs) {
    final next = state.copyWith(programs: _normalizeSet(programs));
    state = next;
    _persistState(next);
  }

  void setProgram(String program) {
    final clean = program.trim();
    setPrograms(clean.isEmpty || clean == 'All' ? const {} : {clean});
  }

  void toggleRegion(String region) {
    final clean = region.trim();
    if (clean.isEmpty || clean == 'All') {
      setRegions(const {});
      return;
    }
    final next = Set<String>.from(state.regions);
    if (!next.add(clean)) {
      next.remove(clean);
    }
    setRegions(next);
  }

  void setRegions(Iterable<String> regions) {
    final normalizedRegions = _normalizeSet(regions);
    final prunedDivisions = _pruneDivisionsForRegions(
      state.divisions,
      normalizedRegions,
    );
    final next = state.copyWith(
      regions: normalizedRegions,
      divisions: prunedDivisions,
    );
    state = next;
    _persistState(next);
  }

  void setRegion(String region) {
    final clean = region.trim();
    final nextRegions = _normalizeSet(
      clean.isEmpty || clean == 'All' ? const [] : [clean],
    );
    final next = state.copyWith(
      regions: nextRegions,
      divisions: const {},
    );
    state = next;
    _persistState(next);
  }

  void toggleDivision(String division) {
    final clean = division.trim();
    if (clean.isEmpty || clean == 'All') {
      setDivisions(const {});
      return;
    }
    final next = Set<String>.from(state.divisions);
    if (!next.add(clean)) {
      next.remove(clean);
    }
    setDivisions(next);
  }

  void setDivisions(Iterable<String> divisions) {
    final normalized = _normalizeSet(divisions);
    final next = state.copyWith(
      divisions: state.regions.isEmpty
          ? normalized
          : _pruneDivisionsForRegions(normalized, state.regions),
    );
    state = next;
    _persistState(next);
  }

  void setDivisionsForRegion(
    RegionDivisionConfig config,
    Iterable<String> selectedForConfig,
  ) {
    final configSet = config.divisions.toSet();
    final updated = state.divisions.where((d) => !configSet.contains(d)).toSet();
    for (final div in _normalizeSet(selectedForConfig)) {
      if (configSet.contains(div)) {
        updated.add(div);
      }
    }
    final next = state.copyWith(divisions: Set<String>.unmodifiable(updated));
    state = next;
    _persistState(next);
  }

  void clearDivisionsForRegion(RegionDivisionConfig config) {
    setDivisionsForRegion(config, const {});
  }

  void setDivision(String division) {
    final clean = division.trim();
    setDivisions(clean.isEmpty || clean == 'All' ? const {} : {clean});
  }

  /// Updates the active date range without persisting it to SharedPreferences,
  /// so fresh launches always default to today's date with no end date.
  void setDateRange({
    DateTime? startDate,
    DateTime? endDate,
    DateTime? now,
  }) {
    final today = dateOnly(now ?? DateTime.now());
    final normalizedStart = startDate != null ? dateOnly(startDate) : null;
    var normalizedEnd = endDate != null ? dateOnly(endDate) : null;

    if (normalizedEnd != null) {
      final effectiveStart = normalizedStart ?? today;
      if (normalizedEnd.isBefore(effectiveStart)) {
        normalizedEnd = effectiveStart;
      }
      state = state.copyWith(
        startDate: effectiveStart,
        endDate: normalizedEnd,
      );
    } else {
      if (normalizedStart == null || isSameCalendarDay(normalizedStart, today)) {
        state = state.copyWith(
          clearStartDate: true,
          clearEndDate: true,
        );
      } else {
        state = state.copyWith(
          startDate: normalizedStart,
          clearEndDate: true,
        );
      }
    }
  }

  /// Resets only the date range filter back to default (today, no end date).
  void resetDateRange() {
    state = state.copyWith(
      clearStartDate: true,
      clearEndDate: true,
    );
  }

  void resetFilters() {
    const next = EventFiltersState();
    state = next;
    _persistState(next);
  }
}

final eventFiltersProvider =
    NotifierProvider<EventFiltersNotifier, EventFiltersState>(
  EventFiltersNotifier.new,
);
