import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/master_detail_layout.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../event_selection/state/event_controller.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../data/default_rules.dart';
import '../models/rule_model.dart';
import '../state/rules_disclaimer_controller.dart';
import '../widgets/rule_details_sheet.dart';

class RulesScreen extends ConsumerStatefulWidget {
  final bool showAppBar;

  const RulesScreen({
    super.key,
    this.showAppBar = true,
  });

  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey _listPaneKey = GlobalKey();
  final ScrollController _listScrollController = ScrollController();
  String _searchQuery = '';
  String _selectedGroup = 'All';
  String? _selectedRuleCode;
  Route<dynamic>? _activeModalSheetRoute;
  bool _wasTwoPane = false;

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  Future<void> _launchExternalUrl(BuildContext context, String urlString) async {
    final uri = Uri.parse(urlString);
    try {
      final success = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.commonCouldNotOpenLink(urlString))),
        );
      }
    } catch (_) {
      if (context.mounted) {
        Clipboard.setData(ClipboardData(text: urlString));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.commonLinkCopiedToClipboard(urlString))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(syncSettingsProvider);
    final activeEventAsync = ref.watch(activeEventProvider);

    final activeSku = (activeEventAsync.value?.sku.trim().isNotEmpty == true
            ? activeEventAsync.value!.sku
            : settings.currentSku)
        .trim()
        .toUpperCase();
    final isDisclaimerDismissed = activeSku.isNotEmpty &&
        ref.watch(rulesDisclaimerProvider).contains(activeSku);

    final program = activeEventAsync.value?.program ?? getSkuProgram(settings.currentSku);
    final season = activeEventAsync.value?.season ?? '2026-2027';
    final ruleset = getGameRuleset(
      program,
      season,
      locale: Localizations.maybeLocaleOf(context),
    );

    final groups = ['All', ...ruleset.rules.map((r) => r.group).toSet()];

    final cleanQuery = _searchQuery.trim().toUpperCase();
    final filteredRules = ruleset.rules.where((r) {
      if (_selectedGroup != 'All' && r.group != _selectedGroup) {
        return false;
      }
      if (cleanQuery.isEmpty) return true;
      final codeMatch = r.code.toUpperCase().contains(cleanQuery) || r.cleanCode.toUpperCase().contains(cleanQuery);
      final titleMatch = r.title.toUpperCase().contains(cleanQuery);
      final descMatch = r.description.toUpperCase().contains(cleanQuery);
      final groupMatch = r.group.toUpperCase().contains(cleanQuery);
      return codeMatch || titleMatch || descMatch || groupMatch;
    }).toList();

    final isTwoPane = WindowSizeClass.of(context).usesTwoPaneLayout;
    if (!_wasTwoPane && isTwoPane && _activeModalSheetRoute?.isActive == true) {
      final route = _activeModalSheetRoute!;
      _activeModalSheetRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
      });
    }
    _wasTwoPane = isTwoPane;

    RuleModel? effectiveSelectedRule;
    if (filteredRules.isNotEmpty) {
      if (_selectedRuleCode != null) {
        final selectedClean = _selectedRuleCode!.toUpperCase();
        for (final r in filteredRules) {
          if (r.cleanCode.toUpperCase() == selectedClean) {
            effectiveSelectedRule = r;
            break;
          }
        }
      }
      effectiveSelectedRule ??= filteredRules.first;
    }

    final listPane = Column(
      children: [
        // Header External Links Bar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _launchExternalUrl(context, ruleset.manualUrl),
                      icon: const Icon(Icons.menu_book, size: 16),
                      label: Text(
                        context.l10n.rulesProgramManual(ruleset.program),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _launchExternalUrl(context, ruleset.qaUrl),
                      icon: const Icon(Icons.help_outline, size: 16),
                      label: Text(context.l10n.rulesOfficialQa, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Search Field
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: context.l10n.rulesSearchHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: context.l10n.commonClearSearch,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
              const SizedBox(height: 10),
              // Category Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: groups.map((g) {
                    final isSelected = _selectedGroup == g;
                    final colorScheme = Theme.of(context).colorScheme;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6.0),
                      child: FilterChip(
                        label: Text(localizeRuleGroup(context, g)),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            _selectedGroup = selected ? g : 'All';
                          });
                        },
                        showCheckmark: false,
                        backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                        selectedColor: colorScheme.primaryContainer,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: isSelected
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurface,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

        // Rule Cards List
        Expanded(
          child: filteredRules.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          context.l10n.rulesNoMatchingRules,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.l10n.rulesNoMatchingRulesSubtitle,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  key: const PageStorageKey<String>('rules_list_view'),
                  controller: _listScrollController,
                  padding: const EdgeInsets.all(16.0),
                  itemCount: filteredRules.length,
                  itemBuilder: (context, idx) {
                    final rule = filteredRules[idx];
                    final isGeneral = rule.group.contains('General');
                    final isSpecific = rule.group.contains('Specific');
                    final isSafety = rule.group.contains('Safety');
                    final colorScheme = Theme.of(context).colorScheme;
                    final isCardSelected = isTwoPane &&
                        effectiveSelectedRule != null &&
                        effectiveSelectedRule.cleanCode.toUpperCase() ==
                            rule.cleanCode.toUpperCase();

                    final Color badgeColor = isSpecific
                        ? const Color(0xFF2563EB) // Blue
                        : isGeneral
                            ? const Color(0xFF059669) // Emerald
                            : isSafety
                                ? const Color(0xFFDC2626) // Red
                                : colorScheme.primary;

                    final cardPadding = Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
                                      ),
                                      child: Text(
                                        rule.code,
                                        style: TextStyle(
                                          color: badgeColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        localizeRuleGroup(context, rule.group),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  rule.title,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ExcludeSemantics(
                            child: Icon(
                              Icons.chevron_right,
                              color: isCardSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );

                    final inkWell = InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() => _selectedRuleCode = rule.cleanCode);
                        if (!isTwoPane) {
                          Route<dynamic>? createdRoute;
                          showRuleDetailsSheet(
                            context,
                            rule: rule,
                            qaUrl: ruleset.qaUrl,
                            onOpenUrl: (url) => _launchExternalUrl(context, url),
                            onRouteCreated: (route) {
                              createdRoute = route;
                              _activeModalSheetRoute = route;
                            },
                          ).whenComplete(() {
                            if (_activeModalSheetRoute == createdRoute) {
                              _activeModalSheetRoute = null;
                            }
                          });
                        }
                      },
                      child: cardPadding,
                    );

                    return Card(
                      key: ValueKey('rule_card_${rule.cleanCode}'),
                      margin: const EdgeInsets.only(bottom: 10),
                      color: isCardSelected
                          ? masterDetailSelectedCardColor(context)
                          : null,
                      shape: isCardSelected
                          ? masterDetailSelectedCardShape(context)
                          : null,
                      child: isCardSelected
                          ? Semantics(
                              selected: true,
                              child: inkWell,
                            )
                          : inkWell,
                    );
                  },
                ),
        ),
      ],
    );

    final Widget detailPane;
    if (effectiveSelectedRule == null) {
      detailPane = MasterDetailEmptyPane(
        icon: Icons.menu_book_outlined,
        title: context.l10n.rulesSelectRulePrompt,
        subtitle: context.l10n.rulesSelectRuleSubtitle,
      );
    } else {
      detailPane = RuleDetailsSheet(
        key: ValueKey('rule_detail_pane_${effectiveSelectedRule.cleanCode}'),
        rule: effectiveSelectedRule,
        qaUrl: ruleset.qaUrl,
        onOpenUrl: (url) => _launchExternalUrl(context, url),
        isInlinePane: true,
      );
    }

    return Scaffold(
      appBar: widget.showAppBar
          ? RoboRefAppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.workspaceTitleRules,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    ruleset.version,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white70
                          : const Color(0xFF52525B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            )
          : null,
      body: Column(
        children: [
          Expanded(
            child: MasterDetailLayout(
              isTwoPane: isTwoPane,
              listPaneKey: _listPaneKey,
              listPane: listPane,
              detailPane: detailPane,
            ),
          ),

          // Bottom Disclaimer Banner
          if (!isDisclaimerDismissed)
            Container(
              width: double.infinity,
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF991B1B)
                  : const Color(0xFFDC2626),
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.rulesDisclaimerBanner,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                      tooltip: context.l10n.rulesDismissDisclaimerTooltip,
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () {
                        ref.read(rulesDisclaimerProvider.notifier).dismiss(activeSku);
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
