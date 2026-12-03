import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/settings/state/sync_settings_controller.dart';

/// Tracks independent minimised state for the Pick An Event search bar and filter bar.
class EventHeaderVisibilityState {
  final bool isSearchMinimized;
  final bool isFiltersMinimized;

  const EventHeaderVisibilityState({
    this.isSearchMinimized = true,
    this.isFiltersMinimized = false,
  });

  EventHeaderVisibilityState copyWith({
    bool? isSearchMinimized,
    bool? isFiltersMinimized,
  }) {
    return EventHeaderVisibilityState(
      isSearchMinimized: isSearchMinimized ?? this.isSearchMinimized,
      isFiltersMinimized: isFiltersMinimized ?? this.isFiltersMinimized,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EventHeaderVisibilityState &&
          other.isSearchMinimized == isSearchMinimized &&
          other.isFiltersMinimized == isFiltersMinimized;

  @override
  int get hashCode => Object.hash(isSearchMinimized, isFiltersMinimized);
}

/// Manages and persists whether the Pick An Event search bar and filter bar are minimised.
class EventFiltersVisibilityNotifier
    extends Notifier<EventHeaderVisibilityState> {
  static const String keySearchMinimized = 'event_selection_search_minimized';
  static const String keyFiltersMinimized = 'event_selection_filters_minimized';

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  @override
  EventHeaderVisibilityState build() {
    try {
      final prefs = ref.watch(sharedPreferencesProvider);
      return EventHeaderVisibilityState(
        isSearchMinimized: prefs.getBool(keySearchMinimized) ?? true,
        isFiltersMinimized: prefs.getBool(keyFiltersMinimized) ?? false,
      );
    } catch (_) {
      return const EventHeaderVisibilityState();
    }
  }

  void toggleSearch() => setSearchMinimized(!state.isSearchMinimized);

  void setSearchMinimized(bool minimized) {
    if (state.isSearchMinimized == minimized) return;
    state = state.copyWith(isSearchMinimized: minimized);
    _prefs?.setBool(keySearchMinimized, minimized);
  }

  void toggleFilters() => setFiltersMinimized(!state.isFiltersMinimized);

  void setFiltersMinimized(bool minimized) {
    if (state.isFiltersMinimized == minimized) return;
    state = state.copyWith(isFiltersMinimized: minimized);
    _prefs?.setBool(keyFiltersMinimized, minimized);
  }
}

final eventHeaderVisibilityProvider = NotifierProvider<
    EventFiltersVisibilityNotifier, EventHeaderVisibilityState>(
  EventFiltersVisibilityNotifier.new,
);
