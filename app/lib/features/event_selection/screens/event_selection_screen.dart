import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/state/filter_visibility_controller.dart';
import '../../../core/utils/event_regions.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/collapsible_filter_controls.dart';
import '../../../core/widgets/responsive_content_container.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../models/event_model.dart';
import '../services/event_cache_service.dart';
import '../state/event_controller.dart';
import '../state/event_filter_controller.dart';
import '../widgets/event_filters_bar.dart';

class EventSelectionScreen extends ConsumerStatefulWidget {
  const EventSelectionScreen({super.key});

  @override
  ConsumerState<EventSelectionScreen> createState() => _EventSelectionScreenState();
}

class _EventSelectionScreenState extends ConsumerState<EventSelectionScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  Timer? _debounceTimer;

  static const int _perPage = 50;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isUpdating = false;
  String? _errorMessage;
  List<EventModel> _apiEvents = [];
  final Set<String> _sessionVisibleSkus = {};

  int _currentPage = 1;
  bool _hasMorePages = false;
  DateTime? _lastFetchedStartDate;
  DateTime? _lastFetchedEndDate;

  @override
  void initState() {
    super.initState();
    final filters = ref.read(eventFiltersProvider);
    _lastFetchedStartDate = filters.apiStartDate();
    _lastFetchedEndDate = filters.apiEndDate;
    _loadFromCache();
    _fetchEvents();
  }

  DateTime? _parseEventBoundaryUtc(String dateStr, {required bool isEnd}) {
    if (dateStr.isEmpty) return null;
    final dt = DateTime.tryParse(dateStr);
    if (dt == null) return null;
    if (dateStr.length == 10 && !dateStr.contains('T')) {
      return isEnd
          ? DateTime.utc(dt.year, dt.month, dt.day, 23, 59, 59)
          : DateTime.utc(dt.year, dt.month, dt.day);
    }
    return dt.toUtc();
  }

  List<EventModel> _filterEventsByDateWindow(
    List<EventModel> events,
    DateTime startUtc,
    DateTime? endUtc,
  ) {
    return events.where((e) {
      final eventStart = _parseEventBoundaryUtc(e.startDate, isEnd: false);
      final eventEnd = _parseEventBoundaryUtc(
            e.endDate.isNotEmpty ? e.endDate : e.startDate,
            isEnd: true,
          ) ??
          eventStart;
      if (eventStart == null || eventEnd == null) return true;
      if (eventEnd.isBefore(startUtc)) return false;
      if (endUtc != null && eventStart.isAfter(endUtc)) return false;
      return true;
    }).toList();
  }

  List<EventModel> _getFilteredCachedEvents(
    DateTime startUtc,
    DateTime? endUtc,
  ) {
    final cacheService = ref.read(eventCacheServiceProvider);
    return _filterEventsByDateWindow(
      cacheService.getCachedEvents(),
      startUtc,
      endUtc,
    );
  }

  void _loadFromCache() {
    try {
      final filters = ref.read(eventFiltersProvider);
      final cached = _getFilteredCachedEvents(
        filters.cacheWindowStart(),
        filters.apiEndDate,
      );
      if (cached.isNotEmpty) {
        _apiEvents = cached;
        for (final e in cached) {
          _sessionVisibleSkus.add(e.sku.toUpperCase());
        }
        _isLoading = false;
      } else {
        _isLoading = true;
      }
    } catch (_) {
      _isLoading = true;
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
    });

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      _fetchEvents();
    });
  }

  Future<void> _fetchEvents({
    bool isLoadMore = false,
    bool isExplicitReload = false,
    bool replaceExisting = false,
  }) async {
    if (!mounted) return;
    if (!isLoadMore) {
      _currentPage = 1;
    }
    setState(() {
      if (isLoadMore) {
        _isLoadingMore = true;
      } else if (_apiEvents.isEmpty) {
        _isLoading = true;
        _errorMessage = null;
      } else {
        _isUpdating = true;
        _errorMessage = null;
      }
    });

    final client = ref.read(vexEventsClientProvider);
    final filters = ref.read(eventFiltersProvider);
    final cleanQuery = _searchQuery.trim();
    final apiRegionTargets = _resolveApiRegionTargets(filters);
    final isDirectSku = isSkuQuery(cleanQuery);
    final apiStart = isDirectSku ? null : filters.apiStartDate();
    final apiEnd = isDirectSku ? null : filters.apiEndDate;

    try {
      final results = await client.searchEvents(
        query: cleanQuery.isNotEmpty ? cleanQuery : null,
        programs: filters.programs,
        regions: apiRegionTargets,
        start: apiStart,
        end: apiEnd,
        page: _currentPage,
        perPage: _perPage,
        forceRefresh: isExplicitReload,
      );

      if (!mounted) return;

      // 1. Update persistent cache:
      // Removed events (missing from results within the query scope) are pruned from cache
      // so they will NOT appear next time the list is viewed.
      try {
        final cacheService = ref.read(eventCacheServiceProvider);
        if (isLoadMore) {
          final currentCached = cacheService.getCachedEvents();
          final merged = [...currentCached, ...results];
          await cacheService.saveCachedEvents(merged);
        } else {
          DateTime? cacheWindowEnd = apiEnd;
          if (cacheWindowEnd == null && results.length >= _perPage) {
            for (final r in results) {
              final s = _parseEventBoundaryUtc(r.startDate, isEnd: false);
              if (s != null && (cacheWindowEnd == null || s.isAfter(cacheWindowEnd))) {
                cacheWindowEnd = s;
              }
            }
          }
          await cacheService.updateCacheWithRemoteEvents(
            remoteEvents: results,
            query: cleanQuery.isNotEmpty ? cleanQuery : null,
            programs: filters.programs,
            regions: filters.regions,
            divisions: filters.divisions,
            windowStart: isDirectSku ? null : filters.cacheWindowStart(),
            windowEnd: cacheWindowEnd,
          );
        }
      } catch (_) {}

      // 2. Update UI list (_apiEvents):
      // "If an event has been removed then don't visibly remove this from the UI
      // if it's visible to the user, just remove it before the next time the list is viewed."
      final updatedMap = <String, EventModel>{};
      var addedNewEvent = false;

      if (replaceExisting) {
        _sessionVisibleSkus.clear();
        for (final e in results) {
          updatedMap[e.sku.toUpperCase()] = e;
          _sessionVisibleSkus.add(e.sku.toUpperCase());
        }
      } else if (isLoadMore) {
        for (final e in _apiEvents) {
          updatedMap[e.sku.toUpperCase()] = e;
        }
        for (final e in results) {
          final sku = e.sku.toUpperCase();
          if (!updatedMap.containsKey(sku)) {
            addedNewEvent = true;
          }
          updatedMap[sku] = e;
          _sessionVisibleSkus.add(sku);
        }
      } else {
        // Upsert new results from remote
        for (final e in results) {
          updatedMap[e.sku.toUpperCase()] = e;
          _sessionVisibleSkus.add(e.sku.toUpperCase());
        }

        // For any event that was already visible to the user in this screen session,
        // retain it in UI so it does not visibly vanish while the user is viewing it!
        for (final existing in _apiEvents) {
          final sku = existing.sku.toUpperCase();
          if (_sessionVisibleSkus.contains(sku) && !updatedMap.containsKey(sku)) {
            updatedMap[sku] = existing;
          }
        }
      }

      final mergedList = updatedMap.values.toList();
      mergedList.sort((a, b) {
        final aDate = DateTime.tryParse(a.startDate) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = DateTime.tryParse(b.startDate) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aDate.compareTo(bDate);
      });

      final hasMorePages = !isDirectSku &&
          results.length >= _perPage &&
          (!isLoadMore || addedNewEvent);

      setState(() {
        _apiEvents = mergedList;
        _hasMorePages = hasMorePages;
        _isLoading = false;
        _isLoadingMore = false;
        _isUpdating = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
          _isUpdating = false;
          if (_apiEvents.isEmpty) {
            _errorMessage = e.toString();
          }
        });

        if (isExplicitReload && _apiEvents.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.l10n.eventSelectionShowingCachedEvents),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  List<String> _resolveApiRegionTargets(EventFiltersState filters) {
    if (filters.regions.isEmpty) return const [];
    final targets = <String>[];
    for (final region in filters.regions) {
      final config = getRegionDivisionConfig(region);
      if (config != null) {
        final selectedDivs =
            filters.divisions.where(config.divisions.contains).toList();
        if (selectedDivs.isNotEmpty) {
          targets.addAll(selectedDivs);
          continue;
        }
      }
      targets.add(region);
    }
    return targets;
  }

  void _handleFiltersChanged() {
    final filters = ref.read(eventFiltersProvider);
    final nextStart = filters.apiStartDate();
    final nextEnd = filters.apiEndDate;
    final dateChanged = nextStart != _lastFetchedStartDate ||
        nextEnd != _lastFetchedEndDate;
    _currentPage = 1;

    if (dateChanged) {
      _lastFetchedStartDate = nextStart;
      _lastFetchedEndDate = nextEnd;
      List<EventModel> cachedForWindow = const [];
      try {
        cachedForWindow = _getFilteredCachedEvents(
          filters.cacheWindowStart(),
          nextEnd,
        );
      } catch (_) {}
      setState(() {
        _sessionVisibleSkus.clear();
        _apiEvents = cachedForWindow;
        for (final e in cachedForWindow) {
          _sessionVisibleSkus.add(e.sku.toUpperCase());
        }
        _hasMorePages = false;
        if (cachedForWindow.isEmpty) {
          _errorMessage = null;
        }
      });
      _fetchEvents(replaceExisting: true);
    } else {
      _fetchEvents();
    }
  }

  void _loadMoreEvents() {
    _currentPage += 1;
    _fetchEvents(isLoadMore: true);
  }

  Future<void> _handleEventSelection(EventModel event) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final routerDelegate = AppRouter.maybeDelegateOf(context);
    final l10n = context.l10n;

    // 1. Instantly select event and store metadata in SQLite and Riverpod
    try {
      await ref.read(eventControllerProvider.notifier).selectEvent(
            sku: event.sku,
            name: event.name,
            program: event.program,
            season: event.season,
            startDate: event.startDate,
            endDate: event.endDate,
            venue: event.venue,
            city: event.city,
            region: event.region,
          );
    } catch (_) {}

    // 2. Navigate immediately to the Event Workspace screen
    final eventPath = AppRoutes.eventPath(event.sku);
    if (mounted) {
      AppRouter.pushReplacement(context, eventPath);
    } else if (routerDelegate != null) {
      routerDelegate.pushReplacement(eventPath);
    } else {
      navigator.pushReplacement(AppRouter.routeForPath(eventPath));
    }

    // 3. Show loading notification
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.eventSelectionLoadingTournamentData(event.sku),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 4),
      ),
    );

    // 4. Ingest tournament schedule & rosters asynchronously from VEX Events
    ref.read(eventControllerProvider.notifier).importAndSelectEvent(event: event).then((result) {
      if (result.success) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              l10n.eventSelectionLoadedTournamentSummary(
                result.eventName ?? event.sku,
                result.teamsCount,
                result.matchesCount,
              ),
            ),
            backgroundColor: Colors.green.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      } else if (result.errorMessage != null) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.eventSelectionLoadNotePrefix(result.errorMessage!)),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(eventFiltersProvider);
    final selectedPrograms = filters.programs;
    final selectedRegions = filters.regions;
    final selectedDivisions = filters.divisions;
    final headerVisibility = ref.watch(eventHeaderVisibilityProvider);
    final isSearchMinimized = headerVisibility.isSearchMinimized;
    final isFiltersMinimized = headerVisibility.isFiltersMinimized;
    final isEntireHeaderMinimized = isSearchMinimized && isFiltersMinimized;

    final cleanQuery = _searchQuery.trim().toUpperCase();
    final chipFilterCount = filters.activeFilterCount;
    final hasActiveSearch = cleanQuery.isNotEmpty;
    final isCustomSkuValid = isValidSku(cleanQuery);

    // Client-side text filter over API results if query is typed
    List<EventModel> filteredApiEvents = _apiEvents;

    final isDirectSkuQuery = isSkuQuery(cleanQuery);
    if (selectedPrograms.isNotEmpty && !isDirectSkuQuery) {
      filteredApiEvents = filteredApiEvents
          .where((e) => isEventMatchingPrograms(
                program: e.program,
                sku: e.sku,
                selectedPrograms: selectedPrograms,
              ))
          .toList();
    }

    if ((selectedRegions.isNotEmpty || selectedDivisions.isNotEmpty) &&
        !isDirectSkuQuery) {
      filteredApiEvents = filteredApiEvents
          .where((e) => isEventMatchingRegionAndDivisions(
                country: e.country,
                region: e.region,
                city: e.city,
                venue: e.venue,
                selectedRegions: selectedRegions,
                selectedDivisions: selectedDivisions,
              ))
          .toList();
    }

    if (cleanQuery.isNotEmpty && !isDirectSkuQuery) {
      filteredApiEvents = filteredApiEvents.where((e) {
        final nameMatch = e.name.toUpperCase().contains(cleanQuery);
        final skuMatch = e.sku.toUpperCase().contains(cleanQuery);
        final venueMatch = e.venue?.toUpperCase().contains(cleanQuery) ?? false;
        final cityMatch = e.city?.toUpperCase().contains(cleanQuery) ?? false;
        final regionMatch = e.region?.toUpperCase().contains(cleanQuery) ?? false;
        final countryMatch = e.country?.toUpperCase().contains(cleanQuery) ?? false;
        return nameMatch || skuMatch || venueMatch || cityMatch || regionMatch || countryMatch;
      }).toList();
    }

    final displayEvents = filteredApiEvents;
    final locale = getUserLocale(context);
    final hasMoreEvents = _hasMorePages && displayEvents.isNotEmpty;
    final searchSummary = hasMoreEvents
        ? context.l10n.eventSelectionFoundEventsCountPlus(displayEvents.length)
        : context.l10n.eventSelectionFoundEventsCount(displayEvents.length);
    final isPaddedTapTarget =
        Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded;
    final tapTargetHalfPadding = isPaddedTapTarget
        ? ((kMinInteractiveDimension -
                    (MediaQuery.textScalerOf(context).scale(20.0) + 16.0)) /
                2)
            .clamp(0.0, 8.0)
        : 0.0;

    return Scaffold(
      appBar: RoboRefAppBar(
        title: Text(
          context.l10n.eventSelectionTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          FilterVisibilityToggleButton(
            buttonKey: const ValueKey('toggle_search_event_selection'),
            isMinimized: isSearchMinimized,
            activeFilterCount: hasActiveSearch ? 1 : 0,
            showCountBadge: false,
            expandIcon: Icons.search,
            collapseIcon: Icons.search_off,
            showTooltip: context.l10n.searchShowTooltip,
            hideTooltip: context.l10n.searchMinimiseTooltip,
            onToggle: () {
              final wasMinimized =
                  ref.read(eventHeaderVisibilityProvider).isSearchMinimized;
              ref.read(eventHeaderVisibilityProvider.notifier).toggleSearch();
              if (wasMinimized) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _searchFocusNode.requestFocus();
                });
              }
            },
          ),
          FilterVisibilityToggleButton(
            buttonKey: const ValueKey('toggle_filters_event_selection'),
            isMinimized: isFiltersMinimized,
            activeFilterCount: chipFilterCount,
            showCountBadge: true,
            expandIcon: Icons.filter_list,
            collapseIcon: Icons.filter_list_off,
            showTooltip: context.l10n.filtersShowTooltip,
            hideTooltip: context.l10n.filtersMinimiseTooltip,
            onToggle: () =>
                ref.read(eventHeaderVisibilityProvider.notifier).toggleFilters(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: context.l10n.eventSelectionReloadTooltip,
            onPressed: () => _fetchEvents(isExplicitReload: true),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final useTwoColumns = maxWidth >= ResponsiveBreakpoints.expanded;
          final listMaxWidth = useTwoColumns
              ? ResponsiveMaxWidths.twoColumnGrid
              : ResponsiveMaxWidths.form;

          return Column(
        children: [
          // Search & Filters Header
          CollapsibleFilterContainer(
            isMinimized: isEntireHeaderMinimized,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                16,
                isSearchMinimized && !isFiltersMinimized
                    ? (12.0 - tapTargetHalfPadding).clamp(4.0, 12.0)
                    : 12.0,
                16,
                isFiltersMinimized
                    ? 12.0
                    : (8.0 - tapTargetHalfPadding).clamp(2.0, 8.0),
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Search Input Field
                  CollapsibleFilterContainer(
                    isMinimized: isSearchMinimized,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: isFiltersMinimized
                            ? 0.0
                            : (10.0 - tapTargetHalfPadding).clamp(2.0, 10.0),
                      ),
                      child: ResponsiveContentContainer(
                        maxWidth: ResponsiveMaxWidths.form,
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          autofocus: false,
                          decoration: InputDecoration(
                            hintText: context.l10n.eventSelectionSearchHint,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    tooltip: context.l10n.commonClearSearch,
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                  )
                                : null,
                            isDense: true,
                            filled: true,
                            fillColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.4),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: _onSearchChanged,
                        ),
                      ),
                    ),
                  ),
                  CollapsibleFilterContainer(
                    isMinimized: isFiltersMinimized,
                    child: EventFiltersBar(onFiltersChanged: _handleFiltersChanged),
                  ),
                ],
              ),
            ),
          ),

          // Search Results / Tournament List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _fetchEvents(isExplicitReload: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: ResponsiveContentContainer.listPadding(
                  maxWidth,
                  maxContentWidth: listMaxWidth,
                  basePadding: const EdgeInsets.all(16.0),
                ),
                children: [
                  // Direct SKU Entry Card (if user typed a valid custom SKU)
                  if (isCustomSkuValid && !displayEvents.any((e) => e.sku.toUpperCase() == cleanQuery)) ...[
                    ResponsiveContentContainer(
                      maxWidth: ResponsiveMaxWidths.form,
                      child: Card(
                        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          leading: CircleAvatar(
                            backgroundColor: getSkuColor(cleanQuery),
                            child: const Icon(Icons.add, color: Colors.white),
                          ),
                          title: Text(
                            cleanQuery,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace'),
                          ),
                          subtitle: Text(context.l10n.eventSelectionAddCustomSchedule(getSkuProgram(cleanQuery))),
                          trailing: ElevatedButton(
                            onPressed: () async {
                              final prog = getSkuProgram(cleanQuery);
                              await _handleEventSelection(
                                EventModel(
                                  sku: cleanQuery,
                                  name: context.l10n.eventSelectionCustomTournamentName(prog, cleanQuery),
                                  program: prog,
                                  season: '2026-2027',
                                  startDate: DateTime.now().toIso8601String(),
                                  endDate: DateTime.now().toIso8601String(),
                                ),
                              );
                            },
                            child: Text(context.l10n.eventSelectionAddAndSelect),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Section Header: Title & Search Summary
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        context.l10n.eventSelectionEventsHeader,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Semantics(
                          container: true,
                          liveRegion: true,
                          child: Text(
                            searchSummary,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      if (_isLoading || _isUpdating) ...[
                        const SizedBox(width: 8),
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Loading indicator or empty state
                  if (_isLoading && displayEvents.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40.0),
                      child: Center(
                        child: Column(
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(
                              context.l10n.eventSelectionLoadingEvents,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (displayEvents.isEmpty && !isCustomSkuValid)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32.0),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.event_busy, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage != null
                                  ? context.l10n.eventSelectionProxyError
                                  : context.l10n.eventSelectionNoEventsFound,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.l10n.eventSelectionNoEventsSubtitle,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                if (isSearchMinimized && hasActiveSearch)
                                  OutlinedButton.icon(
                                    onPressed: () => ref
                                        .read(eventHeaderVisibilityProvider.notifier)
                                        .setSearchMinimized(false),
                                    icon: const Icon(Icons.search, size: 16),
                                    label: Text(context.l10n.searchShowTooltip),
                                  ),
                                if (isFiltersMinimized && chipFilterCount > 0)
                                  OutlinedButton.icon(
                                    onPressed: () => ref
                                        .read(eventHeaderVisibilityProvider.notifier)
                                        .setFiltersMinimized(false),
                                    icon: const Icon(Icons.filter_list, size: 16),
                                    label: Text(context.l10n.filtersShowTooltip),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () => showEventDateRangePickerSheet(
                                    context,
                                    ref,
                                    onFiltersChanged: _handleFiltersChanged,
                                  ),
                                  icon: const Icon(Icons.date_range, size: 16),
                                  label: Text(context.l10n.eventSelectionChangeDateRange),
                                ),
                                if (_errorMessage != null)
                                  OutlinedButton.icon(
                                    onPressed: () => _fetchEvents(),
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: Text(context.l10n.commonRetry),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...buildResponsiveCardRows(
                      context: context,
                      itemCount: displayEvents.length,
                      crossAxisCount: useTwoColumns ? 2 : 1,
                      crossAxisSpacing: 12.0,
                      mainAxisSpacing: useTwoColumns ? 12.0 : 0.0,
                      equalizeRowHeights: true,
                      itemBuilder: (ctx, i) => _buildEventCard(
                        ctx,
                        displayEvents[i],
                        locale,
                        margin: useTwoColumns
                            ? EdgeInsets.zero
                            : const EdgeInsets.only(bottom: 12),
                      ),
                    ),

                  // Load More Button
                  if (!_isLoading && displayEvents.isNotEmpty && _hasMorePages) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: _isLoadingMore ? null : _loadMoreEvents,
                        icon: _isLoadingMore
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.expand_more, size: 18),
                        label: Text(
                          _isLoadingMore
                              ? context.l10n.eventSelectionLoadingMoreEvents
                              : context.l10n.eventSelectionLoadMoreEvents,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          ),
        ],
          );
        },
      ),
    );
  }

  Widget _buildEventCard(
    BuildContext context,
    EventModel event,
    String locale, {
    required EdgeInsetsGeometry margin,
  }) {
    final color = getSkuColor(event.sku);
    final colorScheme = Theme.of(context).colorScheme;
    final skuTextColor = getSkuForegroundColor(
      event.sku,
      Theme.of(context).brightness,
    );
    final dateRange = formatEventDateRange(event.startDate, event.endDate, locale);

    return Card(
      margin: margin,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _handleEventSelection(event),
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: SKU Badge + Dates
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: color.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        event.sku,
                        style: TextStyle(
                          color: skuTextColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    if (dateRange.isNotEmpty)
                      Text(
                        dateRange,
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Event Name
              Text(
                event.name,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),

              // Venue / City Location
              if (event.venue != null || event.city != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 14, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        [event.venue, event.city, event.region]
                            .where((s) => s != null && s.isNotEmpty)
                            .join(', '),
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
