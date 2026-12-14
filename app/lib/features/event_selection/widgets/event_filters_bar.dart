import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/event_regions.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../state/event_filter_controller.dart';

/// Opens the modal bottom sheet for filtering events by date range.
void showEventDateRangePickerSheet(
  BuildContext context,
  WidgetRef ref, {
  required VoidCallback onFiltersChanged,
}) {
  final filters = ref.read(eventFiltersProvider);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      return EventDateRangePickerSheet(
        initialStartDate: filters.effectiveStartDate(),
        initialEndDate: filters.endDate,
        onApplied: (startDate, endDate) {
          Navigator.of(ctx).pop();
          ref.read(eventFiltersProvider.notifier).setDateRange(
                startDate: startDate,
                endDate: endDate,
              );
          onFiltersChanged();
        },
      );
    },
  );
}

/// Multi-select program, region, and division filter bar for [EventSelectionScreen].
class EventFiltersBar extends ConsumerWidget {
  static const List<String> programs = [
    'All',
    'V5RC',
    'VIQRC',
    'VEX U',
    'VEX AI',
  ];

  final VoidCallback onFiltersChanged;

  const EventFiltersBar({
    super.key,
    required this.onFiltersChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(eventFiltersProvider);
    final selectedPrograms = filters.programs;
    final selectedRegions = filters.regions;
    final selectedDivisions = filters.divisions;

    final activeDivisionConfigs = vexRegions
        .where(selectedRegions.contains)
        .map(getRegionDivisionConfig)
        .whereType<RegionDivisionConfig>()
        .toList();
    final hasActiveFilters = filters.hasActiveFilters;
    final isPaddedTapTarget =
        Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded;
    final estimatedChipVisualHeight =
        MediaQuery.textScalerOf(context).scale(20.0) + 16.0;
    final tapTargetVerticalPadding = isPaddedTapTarget
        ? (kMinInteractiveDimension - estimatedChipVisualHeight)
            .clamp(0.0, 16.0)
        : 0.0;
    final chipRunSpacing = (6.0 - tapTargetVerticalPadding).clamp(0.0, 6.0);
    final groupVerticalSpacing =
        (8.0 - tapTargetVerticalPadding).clamp(0.0, 8.0);

    final programsGroup = Wrap(
      spacing: 8.0,
      runSpacing: chipRunSpacing,
      alignment: WrapAlignment.center,
      children: programs.map((program) {
        final isSelected = program == 'All'
            ? selectedPrograms.isEmpty
            : selectedPrograms.contains(program);
        final displayLabel =
            program == 'All' ? context.l10n.commonAll : program;
        final selectedForegroundColor = program == 'All'
            ? Theme.of(context).colorScheme.onPrimary
            : Colors.white;
        return FilterChip(
          label: Text(displayLabel),
          selected: isSelected,
          onSelected: (_) {
            final notifier = ref.read(eventFiltersProvider.notifier);
            if (program == 'All') {
              notifier.setPrograms(const {});
            } else {
              notifier.toggleProgram(program);
            }
            onFiltersChanged();
          },
          showCheckmark: program != 'All',
          checkmarkColor: selectedForegroundColor,
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.3),
          selectedColor: _programChipColor(context, program),
          labelStyle: TextStyle(
            color: isSelected ? selectedForegroundColor : null,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        );
      }).toList(),
    );

    final regionDivisionGroup = Wrap(
      spacing: 8.0,
      runSpacing: chipRunSpacing,
      alignment: WrapAlignment.center,
      children: [
        FilterChip(
          avatar: Icon(
            selectedRegions.isEmpty ? Icons.public_outlined : Icons.public,
            size: 16,
            color: selectedRegions.isNotEmpty
                ? Theme.of(context).colorScheme.onPrimary
                : Theme.of(context).colorScheme.primary,
          ),
          label: Text(
            selectedRegions.isEmpty
                ? context.l10n.eventSelectionAllRegions
                : selectedRegions.length == 1
                    ? context.l10n.eventSelectionRegionSelected(
                        selectedRegions.first,
                      )
                    : context.l10n.eventSelectionRegionsSelected(
                        selectedRegions.length,
                      ),
          ),
          selected: selectedRegions.isNotEmpty,
          showCheckmark: false,
          onSelected: (_) => _showRegionPickerModal(
            context,
            ref,
            selectedRegions,
          ),
          deleteIcon: selectedRegions.isNotEmpty
              ? Icon(
                  Icons.close,
                  size: 16,
                  color: Theme.of(context).colorScheme.onPrimary,
                )
              : const Icon(Icons.arrow_drop_down, size: 18),
          onDeleted: selectedRegions.isNotEmpty
              ? () {
                  ref.read(eventFiltersProvider.notifier).setRegions(const {});
                  onFiltersChanged();
                }
              : () => _showRegionPickerModal(
                    context,
                    ref,
                    selectedRegions,
                  ),
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.3),
          selectedColor: Theme.of(context).colorScheme.primary,
          labelStyle: TextStyle(
            color: selectedRegions.isNotEmpty
                ? Theme.of(context).colorScheme.onPrimary
                : null,
            fontWeight: selectedRegions.isNotEmpty
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        ),
        for (final divisionConfig in activeDivisionConfigs)
          _buildDivisionChip(
            context,
            ref,
            divisionConfig,
            selectedDivisions,
          ),
      ],
    );

    final dateGroup = _buildDateFilterChip(context, ref, filters);

    return ResponsiveFiltersLayout(
      key: const ValueKey('event_filters_responsive_layout'),
      separatorColor: Theme.of(context).colorScheme.outlineVariant,
      separatorGap: 17.0,
      separatorHeight: 22.0,
      verticalSpacing: groupVerticalSpacing,
      children: [
        programsGroup,
        regionDivisionGroup,
        dateGroup,
        if (hasActiveFilters)
          TextButton.icon(
            onPressed: () {
              ref.read(eventFiltersProvider.notifier).resetFilters();
              onFiltersChanged();
            },
            icon: const Icon(Icons.clear_all, size: 16),
            label: Text(
              context.l10n.eventSelectionResetFilters,
              style: const TextStyle(fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildDivisionChip(
    BuildContext context,
    WidgetRef ref,
    RegionDivisionConfig divisionConfig,
    Set<String> selectedDivisions,
  ) {
    final selectedForConfig = selectedDivisions
        .where(divisionConfig.divisions.contains)
        .toList()
      ..sort();
    final hasDivs = selectedForConfig.isNotEmpty;

    return FilterChip(
      avatar: Icon(
        hasDivs ? Icons.place : Icons.place_outlined,
        size: 16,
        color: hasDivs
            ? Theme.of(context).colorScheme.onPrimary
            : Theme.of(context).colorScheme.primary,
      ),
      label: Text(divisionConfig.selectedMultiLabel(context, selectedForConfig)),
      selected: hasDivs,
      showCheckmark: false,
      onSelected: (_) => _showDivisionPickerModal(
        context,
        ref,
        divisionConfig,
        selectedForConfig.toSet(),
      ),
      deleteIcon: hasDivs
          ? Icon(
              Icons.close,
              size: 16,
              color: Theme.of(context).colorScheme.onPrimary,
            )
          : const Icon(Icons.arrow_drop_down, size: 18),
      onDeleted: hasDivs
          ? () {
              ref
                  .read(eventFiltersProvider.notifier)
                  .clearDivisionsForRegion(divisionConfig);
              onFiltersChanged();
            }
          : () => _showDivisionPickerModal(
                context,
                ref,
                divisionConfig,
                selectedForConfig.toSet(),
              ),
      backgroundColor: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.3),
      selectedColor: Theme.of(context).colorScheme.primary,
      labelStyle: TextStyle(
        color: hasDivs ? Theme.of(context).colorScheme.onPrimary : null,
        fontWeight: hasDivs ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildDateFilterChip(
    BuildContext context,
    WidgetRef ref,
    EventFiltersState filters,
  ) {
    final hasCustomDate = filters.hasCustomDateRange;
    final locale = getUserLocale(context);
    final String labelText;
    if (!hasCustomDate) {
      labelText = context.l10n.eventSelectionDateFromToday;
    } else if (filters.endDate == null) {
      labelText = context.l10n.eventSelectionDateFrom(
        formatEventDate(filters.effectiveStartDate().toIso8601String(), locale),
      );
    } else {
      labelText = formatEventDateRange(
        filters.effectiveStartDate().toIso8601String(),
        filters.endDate!.toIso8601String(),
        locale,
      );
    }

    return FilterChip(
      key: const ValueKey('event_date_filter_chip'),
      avatar: Icon(
        hasCustomDate ? Icons.date_range : Icons.date_range_outlined,
        size: 16,
        color: hasCustomDate
            ? Theme.of(context).colorScheme.onPrimary
            : Theme.of(context).colorScheme.primary,
      ),
      label: Text(labelText),
      selected: hasCustomDate,
      showCheckmark: false,
      onSelected: (_) => showEventDateRangePickerSheet(
        context,
        ref,
        onFiltersChanged: onFiltersChanged,
      ),
      deleteIcon: hasCustomDate
          ? Icon(
              Icons.close,
              size: 16,
              color: Theme.of(context).colorScheme.onPrimary,
            )
          : const Icon(Icons.arrow_drop_down, size: 18),
      onDeleted: hasCustomDate
          ? () {
              ref.read(eventFiltersProvider.notifier).resetDateRange();
              onFiltersChanged();
            }
          : () => showEventDateRangePickerSheet(
                context,
                ref,
                onFiltersChanged: onFiltersChanged,
              ),
      backgroundColor: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.3),
      selectedColor: Theme.of(context).colorScheme.primary,
      labelStyle: TextStyle(
        color: hasCustomDate ? Theme.of(context).colorScheme.onPrimary : null,
        fontWeight: hasCustomDate ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Color _programChipColor(BuildContext context, String program) {
    switch (program) {
      case 'VIQRC':
        return const Color(0xFF1E88E5);
      case 'V5RC':
      case 'VEX U':
        return const Color(0xFFD32F2F);
      case 'VEX AI':
        return const Color(0xFF8E24AA);
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  void _showRegionPickerModal(
    BuildContext context,
    WidgetRef ref,
    Set<String> currentRegions,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return RegionPickerSheet(
          selectedRegions: currentRegions,
          onRegionsApplied: (regions) {
            Navigator.of(ctx).pop();
            ref.read(eventFiltersProvider.notifier).setRegions(regions);
            onFiltersChanged();
          },
        );
      },
    );
  }

  void _showDivisionPickerModal(
    BuildContext context,
    WidgetRef ref,
    RegionDivisionConfig config,
    Set<String> currentDivisions,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return DivisionPickerSheet(
          config: config,
          selectedDivisions: currentDivisions,
          onDivisionsApplied: (divisions) {
            Navigator.of(ctx).pop();
            ref
                .read(eventFiltersProvider.notifier)
                .setDivisionsForRegion(config, divisions);
            onFiltersChanged();
          },
        );
      },
    );
  }
}

class _MultiSelectPickerHeader extends StatelessWidget {
  final String title;
  final int selectedCount;
  final VoidCallback onClearAll;
  final VoidCallback onDone;
  final bool isMultiSelect;

  const _MultiSelectPickerHeader({
    required this.title,
    required this.selectedCount,
    required this.onClearAll,
    required this.onDone,
    this.isMultiSelect = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetDragHandle(
          width: 36,
          margin: const EdgeInsets.only(top: 8, bottom: 4),
          color: theme.dividerColor.withValues(alpha: 0.4),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isMultiSelect && selectedCount > 0)
                TextButton(
                  onPressed: onClearAll,
                  child: Text(context.l10n.commonClearAll),
                ),
              if (isMultiSelect) ...[
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: onDone,
                  child: Text(
                    selectedCount > 0
                        ? context.l10n.commonDoneCount(selectedCount)
                        : context.l10n.commonDone,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class RegionPickerSheet extends StatefulWidget {
  final Set<String> selectedRegions;
  final ValueChanged<Set<String>> onRegionsApplied;

  const RegionPickerSheet({
    super.key,
    required this.selectedRegions,
    required this.onRegionsApplied,
  });

  @override
  State<RegionPickerSheet> createState() => _RegionPickerSheetState();
}

class _RegionPickerSheetState extends State<RegionPickerSheet> {
  final TextEditingController _filterController = TextEditingController();
  final List<String> _allRegions = getSortedVexRegions();
  late final Set<String> _draftSelectedRegions;
  late bool _isMultiSelect;
  String _filterText = '';

  @override
  void initState() {
    super.initState();
    _draftSelectedRegions = Set<String>.from(widget.selectedRegions);
    _isMultiSelect = widget.selectedRegions.length > 1;
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _setMultiSelect(bool enabled) {
    setState(() {
      _isMultiSelect = enabled;
      if (!enabled && _draftSelectedRegions.length > 1) {
        final first = _draftSelectedRegions.first;
        _draftSelectedRegions
          ..clear()
          ..add(first);
      }
    });
  }

  void _toggleRegion(String region) {
    setState(() {
      if (!_draftSelectedRegions.add(region)) {
        _draftSelectedRegions.remove(region);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _filterText.trim().toUpperCase();

    final visibleRegions = _allRegions.where((region) {
      return isRegionMatchingQuery(region, _filterText);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        final theme = Theme.of(context);
        return Column(
          children: [
            _MultiSelectPickerHeader(
              title: context.l10n.eventSelectionFilterByRegion,
              selectedCount: _draftSelectedRegions.length,
              isMultiSelect: _isMultiSelect,
              onClearAll: () => setState(() => _draftSelectedRegions.clear()),
              onDone: () => widget.onRegionsApplied(_draftSelectedRegions),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: TextField(
                controller: _filterController,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: context.l10n.eventSelectionSearchRegionHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _filterText.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: context.l10n.commonClearSearch,
                          onPressed: () {
                            _filterController.clear();
                            setState(() {
                              _filterText = '';
                            });
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) {
                  setState(() {
                    _filterText = val;
                  });
                },
              ),
            ),
            CheckboxListTile(
              value: _isMultiSelect,
              onChanged: (value) => _setMultiSelect(value ?? false),
              title: Text(
                context.l10n.eventSelectionEnableMultiselect,
                style: theme.textTheme.bodyMedium,
              ),
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            const Divider(height: 1),
            Expanded(
              child: visibleRegions.isEmpty && query.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 40,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.l10n
                                  .eventSelectionNoRegionsMatching(_filterText),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount:
                          visibleRegions.length + (query.isEmpty ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (query.isEmpty && index == 0) {
                          final isSelected = _draftSelectedRegions.isEmpty;
                          return ListTile(
                            leading: Icon(
                              Icons.public,
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            title: Text(
                              context.l10n.eventSelectionAllRegions,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            trailing: isSelected
                                ? Icon(
                                    Icons.check,
                                    color: theme.colorScheme.primary,
                                  )
                                : null,
                            onTap: () {
                              if (_isMultiSelect) {
                                setState(() => _draftSelectedRegions.clear());
                              } else {
                                widget.onRegionsApplied(const {});
                              }
                            },
                          );
                        }

                        final regionIndex = query.isEmpty ? index - 1 : index;
                        final region = visibleRegions[regionIndex];
                        final isSelected =
                            _draftSelectedRegions.contains(region);
                        final matchingDivisions =
                            getMatchingDivisionsForRegion(region, _filterText);

                        final tile = ListTile(
                          leading: Icon(
                            Icons.public,
                            size: 20,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          title: Text(
                            region,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : null,
                            ),
                          ),
                          subtitle: (matchingDivisions.isNotEmpty &&
                                  !region.toUpperCase().contains(query))
                              ? Text(
                                  context.l10n.eventSelectionRegionIncludes(
                                    '${matchingDivisions.take(3).join(', ')}${matchingDivisions.length > 3 ? '...' : ''}',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              : null,
                          trailing: _isMultiSelect
                              ? ExcludeSemantics(
                                  child: ExcludeFocus(
                                    child: IgnorePointer(
                                      child: Checkbox(
                                        value: isSelected,
                                        onChanged: (_) {},
                                      ),
                                    ),
                                  ),
                                )
                              : (isSelected
                                  ? Icon(
                                      Icons.check,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null),
                          onTap: () {
                            if (_isMultiSelect) {
                              _toggleRegion(region);
                            } else {
                              widget.onRegionsApplied({region});
                            }
                          },
                        );

                        if (!_isMultiSelect) return tile;
                        return MergeSemantics(
                          child: Semantics(
                            checked: isSelected,
                            child: tile,
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class DivisionPickerSheet extends StatefulWidget {
  final RegionDivisionConfig config;
  final Set<String> selectedDivisions;
  final ValueChanged<Set<String>> onDivisionsApplied;

  const DivisionPickerSheet({
    super.key,
    required this.config,
    required this.selectedDivisions,
    required this.onDivisionsApplied,
  });

  @override
  State<DivisionPickerSheet> createState() => _DivisionPickerSheetState();
}

class _DivisionPickerSheetState extends State<DivisionPickerSheet> {
  final TextEditingController _filterController = TextEditingController();
  late final List<String> _allDivisions;
  late final Set<String> _draftSelectedDivisions;
  String _filterText = '';

  @override
  void initState() {
    super.initState();
    _allDivisions = List<String>.from(widget.config.divisions)
      ..sort((a, b) => a.compareTo(b));
    _draftSelectedDivisions = Set<String>.from(widget.selectedDivisions);
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _toggleDivision(String division) {
    setState(() {
      if (!_draftSelectedDivisions.add(division)) {
        _draftSelectedDivisions.remove(division);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _filterText.trim().toUpperCase();

    final visibleDivisions = _allDivisions.where((div) {
      if (query.isEmpty) return true;
      final upper = div.toUpperCase();
      if (upper.contains(query)) return true;

      final aliasTarget = divisionAliases[query]?.toUpperCase();
      if (aliasTarget != null &&
          (upper == aliasTarget || upper.contains(aliasTarget))) {
        return true;
      }
      return false;
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        final theme = Theme.of(context);
        return Column(
          children: [
            _MultiSelectPickerHeader(
              title: widget.config.filterByTitle(context),
              selectedCount: _draftSelectedDivisions.length,
              onClearAll: () => setState(() => _draftSelectedDivisions.clear()),
              onDone: () => widget.onDivisionsApplied(_draftSelectedDivisions),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _filterController,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: widget.config.searchHint(context),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _filterText.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: context.l10n.commonClearSearch,
                          onPressed: () {
                            _filterController.clear();
                            setState(() {
                              _filterText = '';
                            });
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) {
                  setState(() {
                    _filterText = val;
                  });
                },
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: visibleDivisions.isEmpty && query.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 40,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.config
                                  .noMatchingLabel(context, _filterText),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount:
                          visibleDivisions.length + (query.isEmpty ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (query.isEmpty && index == 0) {
                          final isSelected = _draftSelectedDivisions.isEmpty;
                          return ListTile(
                            leading: Icon(
                              Icons.place,
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            title: Text(
                              widget.config.allLabel(context),
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            trailing: isSelected
                                ? Icon(
                                    Icons.check,
                                    color: theme.colorScheme.primary,
                                  )
                                : null,
                            onTap: () => setState(
                              () => _draftSelectedDivisions.clear(),
                            ),
                          );
                        }

                        final divIndex = query.isEmpty ? index - 1 : index;
                        final divName = visibleDivisions[divIndex];
                        final isSelected =
                            _draftSelectedDivisions.contains(divName);

                        return MergeSemantics(
                          child: Semantics(
                            checked: isSelected,
                            child: ListTile(
                              leading: Icon(
                                Icons.location_on_outlined,
                                size: 20,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(
                                divName,
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                              trailing: ExcludeSemantics(
                                child: ExcludeFocus(
                                  child: IgnorePointer(
                                    child: Checkbox(
                                      value: isSelected,
                                      onChanged: (_) {},
                                    ),
                                  ),
                                ),
                              ),
                              onTap: () => _toggleDivision(divName),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Modal bottom sheet allowing referees to pick start/end dates or quick presets.
class EventDateRangePickerSheet extends StatefulWidget {
  final DateTime initialStartDate;
  final DateTime? initialEndDate;
  final void Function(DateTime startDate, DateTime? endDate) onApplied;
  final DateTime? now;

  const EventDateRangePickerSheet({
    super.key,
    required this.initialStartDate,
    this.initialEndDate,
    required this.onApplied,
    this.now,
  });

  @override
  State<EventDateRangePickerSheet> createState() =>
      _EventDateRangePickerSheetState();
}

class _EventDateRangePickerSheetState extends State<EventDateRangePickerSheet> {
  late DateTime _today;
  late DateTime _firstDate;
  late DateTime _lastDate;
  late DateTime _draftStartDate;
  DateTime? _draftEndDate;

  @override
  void initState() {
    super.initState();
    _today = dateOnly(widget.now ?? DateTime.now());
    _firstDate = DateTime(2015, 1, 1);
    _lastDate = DateTime(_today.year + 5, 12, 31);
    _draftStartDate = _clampDate(dateOnly(widget.initialStartDate));
    if (widget.initialEndDate != null) {
      final clampedEnd = _clampDate(dateOnly(widget.initialEndDate!));
      _draftEndDate =
          clampedEnd.isBefore(_draftStartDate) ? _draftStartDate : clampedEnd;
    } else {
      _draftEndDate = null;
    }
  }

  DateTime _clampDate(DateTime date) {
    if (date.isBefore(_firstDate)) return _firstDate;
    if (date.isAfter(_lastDate)) return _lastDate;
    return date;
  }

  bool get _hasDraftCustomDate =>
      _draftEndDate != null || !isSameCalendarDay(_draftStartDate, _today);

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draftStartDate,
      firstDate: _firstDate,
      lastDate: _lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draftStartDate = dateOnly(picked);
      if (_draftEndDate != null && _draftEndDate!.isBefore(_draftStartDate)) {
        _draftEndDate = null;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final initial = (_draftEndDate != null &&
            !_draftEndDate!.isBefore(_draftStartDate))
        ? _draftEndDate!
        : _draftStartDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _draftStartDate,
      lastDate: _lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draftEndDate = dateOnly(picked);
    });
  }

  Future<void> _pickCalendarRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: _firstDate,
      lastDate: _lastDate,
      initialDateRange: DateTimeRange(
        start: _draftStartDate,
        end: _draftEndDate ?? _draftStartDate,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draftStartDate = dateOnly(picked.start);
      _draftEndDate = dateOnly(picked.end);
    });
  }

  void _applyPreset(DateTime start, DateTime? end) {
    setState(() {
      _draftStartDate = _clampDate(dateOnly(start));
      if (end != null) {
        final clampedEnd = _clampDate(dateOnly(end));
        _draftEndDate =
            clampedEnd.isBefore(_draftStartDate) ? _draftStartDate : clampedEnd;
      } else {
        _draftEndDate = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final locale = getUserLocale(context);
    final startLabel = formatEventDate(_draftStartDate.toIso8601String(), locale);
    final endLabel = _draftEndDate != null
        ? formatEventDate(_draftEndDate!.toIso8601String(), locale)
        : l10n.eventSelectionNoEndDate;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetDragHandle(
              width: 36,
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              color: theme.dividerColor.withValues(alpha: 0.4),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.eventSelectionFilterByDate,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (_hasDraftCustomDate)
                    TextButton(
                      key: const ValueKey('date_filter_reset_button'),
                      onPressed: () => _applyPreset(_today, null),
                      child: Text(l10n.eventSelectionResetDateFilter),
                    ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: const ValueKey('date_filter_apply_button'),
                    onPressed: () =>
                        widget.onApplied(_draftStartDate, _draftEndDate),
                    child: Text(l10n.eventSelectionApplyDateFilter),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              key: const ValueKey('date_filter_start_tile'),
              leading: Icon(
                Icons.event,
                color: theme.colorScheme.primary,
              ),
              title: Text(l10n.eventSelectionStartDate),
              subtitle: Text(startLabel),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _pickStartDate,
            ),
            ListTile(
              key: const ValueKey('date_filter_end_tile'),
              leading: Icon(
                Icons.event_available,
                color: _draftEndDate != null
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(l10n.eventSelectionEndDate),
              subtitle: Text(endLabel),
              trailing: _draftEndDate != null
                  ? IconButton(
                      key: const ValueKey('date_filter_clear_end_button'),
                      icon: const Icon(Icons.close),
                      tooltip: l10n.eventSelectionClearEndDateTooltip,
                      onPressed: () => setState(() => _draftEndDate = null),
                    )
                  : const Icon(Icons.edit_calendar_outlined),
              onTap: _pickEndDate,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: OutlinedButton.icon(
                key: const ValueKey('date_filter_calendar_range_button'),
                onPressed: _pickCalendarRange,
                icon: const Icon(Icons.date_range),
                label: Text(l10n.eventSelectionPickRangeCalendar),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: Text(l10n.eventSelectionDatePresetFromToday),
                    onPressed: () => _applyPreset(_today, null),
                  ),
                  ActionChip(
                    label: Text(l10n.eventSelectionDatePresetPast7Days),
                    onPressed: () => _applyPreset(
                      _today.subtract(const Duration(days: 7)),
                      _today,
                    ),
                  ),
                  ActionChip(
                    label: Text(l10n.eventSelectionDatePresetPast30Days),
                    onPressed: () => _applyPreset(
                      _today.subtract(const Duration(days: 30)),
                      _today,
                    ),
                  ),
                  ActionChip(
                    label: Text(l10n.eventSelectionDatePresetNext7Days),
                    onPressed: () => _applyPreset(
                      _today,
                      _today.add(const Duration(days: 7)),
                    ),
                  ),
                  ActionChip(
                    label: Text(l10n.eventSelectionDatePresetNext30Days),
                    onPressed: () => _applyPreset(
                      _today,
                      _today.add(const Duration(days: 30)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays out filter groups onto centered horizontal lines with vertical
/// separators whenever they fit, wrapping to additional lines only when needed.
class ResponsiveFiltersLayout extends MultiChildRenderObjectWidget {
  final Color separatorColor;
  final double separatorGap;
  final double separatorHeight;
  final double verticalSpacing;

  const ResponsiveFiltersLayout({
    super.key,
    required this.separatorColor,
    this.separatorGap = 17.0,
    this.separatorHeight = 22.0,
    this.verticalSpacing = 8.0,
    required super.children,
  });

  @override
  RenderResponsiveFiltersLayout createRenderObject(BuildContext context) {
    return RenderResponsiveFiltersLayout(
      separatorColor: separatorColor,
      separatorGap: separatorGap,
      separatorHeight: separatorHeight,
      verticalSpacing: verticalSpacing,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderResponsiveFiltersLayout renderObject,
  ) {
    renderObject
      ..separatorColor = separatorColor
      ..separatorGap = separatorGap
      ..separatorHeight = separatorHeight
      ..verticalSpacing = verticalSpacing;
  }
}

class _ResponsiveFiltersParentData extends ContainerBoxParentData<RenderBox> {}

class _SeparatorLine {
  final double x;
  final double top;
  final double bottom;

  const _SeparatorLine({
    required this.x,
    required this.top,
    required this.bottom,
  });
}

/// RenderObject for [ResponsiveFiltersLayout].
class RenderResponsiveFiltersLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ResponsiveFiltersParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ResponsiveFiltersParentData> {
  Color _separatorColor;
  double _separatorGap;
  double _separatorHeight;
  double _verticalSpacing;

  int _rowCount = 0;
  bool _isSingleLine = false;
  final List<_SeparatorLine> _separators = [];

  RenderResponsiveFiltersLayout({
    required Color separatorColor,
    required double separatorGap,
    required double separatorHeight,
    required double verticalSpacing,
  })  : _separatorColor = separatorColor,
        _separatorGap = separatorGap,
        _separatorHeight = separatorHeight,
        _verticalSpacing = verticalSpacing;

  Color get separatorColor => _separatorColor;
  set separatorColor(Color value) {
    if (_separatorColor == value) return;
    _separatorColor = value;
    markNeedsPaint();
  }

  double get separatorGap => _separatorGap;
  set separatorGap(double value) {
    if (_separatorGap == value) return;
    _separatorGap = value;
    markNeedsLayout();
  }

  double get separatorHeight => _separatorHeight;
  set separatorHeight(double value) {
    if (_separatorHeight == value) return;
    _separatorHeight = value;
    markNeedsLayout();
  }

  double get verticalSpacing => _verticalSpacing;
  set verticalSpacing(double value) {
    if (_verticalSpacing == value) return;
    _verticalSpacing = value;
    markNeedsLayout();
  }

  int get rowCount => _rowCount;
  bool get isSingleLine => _isSingleLine;
  List<double> get separatorXPositions =>
      List.unmodifiable(_separators.map((s) => s.x));

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ResponsiveFiltersParentData) {
      child.parentData = _ResponsiveFiltersParentData();
    }
  }

  @override
  void performLayout() {
    _separators.clear();
    if (childCount == 0) {
      _rowCount = 0;
      _isSingleLine = false;
      size = constraints.constrain(Size.zero);
      return;
    }

    final maxWidth = constraints.maxWidth;
    final childConstraints = BoxConstraints(minWidth: 0, maxWidth: maxWidth);

    final children = <RenderBox>[];
    RenderBox? child = firstChild;
    while (child != null) {
      child.layout(childConstraints, parentUsesSize: true);
      children.add(child);
      child = childAfter(child);
    }

    final rows = <List<RenderBox>>[];
    var currentRow = <RenderBox>[];
    double currentRowWidth = 0.0;

    for (final childBox in children) {
      if (currentRow.isEmpty) {
        currentRow.add(childBox);
        currentRowWidth = childBox.size.width;
      } else if (!maxWidth.isFinite ||
          currentRowWidth + _separatorGap + childBox.size.width <= maxWidth) {
        currentRow.add(childBox);
        currentRowWidth += _separatorGap + childBox.size.width;
      } else {
        rows.add(currentRow);
        currentRow = [childBox];
        currentRowWidth = childBox.size.width;
      }
    }
    if (currentRow.isNotEmpty) {
      rows.add(currentRow);
    }

    _rowCount = rows.length;
    _isSingleLine = maxWidth.isFinite && _rowCount == 1;

    double y = 0.0;
    double maxRowWidth = 0.0;

    for (int rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      double rowWidth = 0.0;
      double rowHeight = 0.0;

      for (int i = 0; i < row.length; i++) {
        final item = row[i];
        rowWidth += item.size.width;
        if (i > 0) {
          rowWidth += _separatorGap;
        }
        if (item.size.height > rowHeight) {
          rowHeight = item.size.height;
        }
      }

      if (rowWidth > maxRowWidth) {
        maxRowWidth = rowWidth;
      }

      double x = maxWidth.isFinite
          ? ((maxWidth - rowWidth) / 2).clamp(0.0, double.infinity)
          : 0.0;
      final lineHeight = _separatorHeight.clamp(
        0.0,
        (rowHeight - 4.0).clamp(0.0, double.infinity),
      );
      final sepTop = y + (rowHeight - lineHeight) / 2;
      final sepBottom = sepTop + lineHeight;

      for (int i = 0; i < row.length; i++) {
        final item = row[i];
        final parentData = item.parentData! as _ResponsiveFiltersParentData;
        parentData.offset = Offset(x, y + (rowHeight - item.size.height) / 2);
        if (i < row.length - 1) {
          _separators.add(
            _SeparatorLine(
              x: x + item.size.width + _separatorGap / 2,
              top: sepTop,
              bottom: sepBottom,
            ),
          );
          x += item.size.width + _separatorGap;
        }
      }

      y += rowHeight;
      if (rowIndex < rows.length - 1) {
        y += _verticalSpacing;
      }
    }

    size = constraints.constrain(
      Size(maxWidth.isFinite ? maxWidth : maxRowWidth, y),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
    if (_separators.isNotEmpty) {
      final paint = Paint()
        ..color = _separatorColor
        ..strokeWidth = 1.0;

      for (final sep in _separators) {
        final x = offset.dx + sep.x;
        context.canvas.drawLine(
          Offset(x, offset.dy + sep.top),
          Offset(x, offset.dy + sep.bottom),
          paint,
        );
      }
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
