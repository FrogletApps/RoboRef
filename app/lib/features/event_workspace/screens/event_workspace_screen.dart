import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/screens/incident_logger_screen.dart';
import '../../incidents/state/incident_controller.dart';
import '../../matches/screens/match_schedule_screen.dart';
import '../../matches/state/match_controller.dart';
import '../../rules/data/default_rules.dart';
import '../../rules/screens/rules_screen.dart';
import '../../teams/screens/team_list_screen.dart';
import '../../teams/state/team_controller.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../../core/utils/sku_utils.dart';

import '../../sharing/widgets/acceptable_use_dialog.dart';
import '../../sharing/widgets/event_share_sheet.dart';
import '../../sharing/state/moderation_controller.dart';
import '../../sharing/state/share_controller.dart';
import '../../sharing/models/share_models.dart';
import '../../sharing/services/share_realtime_service.dart';
import '../../sharing/services/share_realtime_transport.dart';

class EventWorkspaceScreen extends ConsumerStatefulWidget {
  final int initialTabIndex;
  final String? initialSku;
  final String? initialJoinShare;

  const EventWorkspaceScreen({
    super.key,
    this.initialTabIndex = 0,
    this.initialSku,
    this.initialJoinShare,
  });

  @override
  ConsumerState<EventWorkspaceScreen> createState() => _EventWorkspaceScreenState();
}

class _WorkspaceDestination {
  final Widget icon;
  final Widget selectedIcon;
  final String label;

  const _WorkspaceDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

class _EventWorkspaceScreenState extends ConsumerState<EventWorkspaceScreen> {
  final GlobalKey _workspaceBodyKey = GlobalKey();
  late int _currentIndex;
  bool _isRailExtended = true;
  Timer? _pollingTimer;
  AppLifecycleListener? _lifecycleListener;
  late final ShareRealtimeService _realtimeService;
  ShareRealtimeStatus _realtimeStatus = ShareRealtimeStatus.disconnected;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTabIndex;

    final initialLifecycleState = WidgetsBinding.instance.lifecycleState;
    _isForeground = initialLifecycleState != AppLifecycleState.hidden &&
        initialLifecycleState != AppLifecycleState.paused &&
        initialLifecycleState != AppLifecycleState.detached;

    final transport = ref.read(shareRealtimeTransportProvider) ??
        DefaultShareRealtimeTransport(
          httpClient: ref.read(syncSettingsHttpClientProvider),
        );
    _realtimeService = ShareRealtimeService(
      transport: transport,
      onStatusChanged: (status) {
        _realtimeStatus = status;
      },
      onNotesOrPhotosChanged: () {
        if (!mounted) return;
        final shareState = ref.read(shareControllerProvider);
        if (shareState.isShared) {
          ref.read(incidentControllerProvider.notifier).triggerSync(quiet: true);
        }
      },
      onSessionUpdated: () {
        if (!mounted) return;
        final shareState = ref.read(shareControllerProvider);
        if (shareState.isShared) {
          ref.read(shareControllerProvider.notifier).refreshShareStatus(shareState.sku);
        }
      },
      onSessionInvalidated: () {
        if (!mounted) return;
        final shareState = ref.read(shareControllerProvider);
        if (shareState.isShared) {
          ref.read(shareControllerProvider.notifier).refreshShareStatus(shareState.sku);
        }
      },
      onReconnectedSync: () {
        _checkSyncIfShared(quiet: true);
      },
    );
    _realtimeService.setForeground(_isForeground);

    Future.microtask(() async {
      await _activateSku(
        widget.initialSku,
        joinShare: widget.initialJoinShare,
      );
    });

    if (_isForeground) {
      _startPollingTimer();
    }

    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleAppLifecycleStateChange,
    );
  }

  @override
  void didUpdateWidget(covariant EventWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTabIndex != oldWidget.initialTabIndex &&
        widget.initialTabIndex != _currentIndex) {
      setState(() => _currentIndex = widget.initialTabIndex);
      if (_currentIndex == 1 || _currentIndex == 2 || _currentIndex == 4) {
        _checkSyncIfShared(quiet: true);
      }
    }
    final newSku = widget.initialSku?.trim().toUpperCase();
    final oldSku = oldWidget.initialSku?.trim().toUpperCase();
    final newJoinShare = widget.initialJoinShare?.trim().toUpperCase();
    final oldJoinShare = oldWidget.initialJoinShare?.trim().toUpperCase();
    final skuChanged = newSku != null && newSku.isNotEmpty && newSku != oldSku;
    final joinShareChanged = newSku != null &&
        newSku.isNotEmpty &&
        newJoinShare != null &&
        newJoinShare.isNotEmpty &&
        newJoinShare != oldJoinShare;
    if (skuChanged || joinShareChanged) {
      Future.microtask(() async {
        await _activateSku(newSku, joinShare: newJoinShare);
      });
    }
  }

  Future<void> _activateSku(String? rawRequestedSku, {String? joinShare}) async {
    if (!mounted) return;
    final requestedSku = rawRequestedSku?.trim().toUpperCase();
    String activeSku = ref.read(syncSettingsProvider).currentSku;

    if (requestedSku != null && requestedSku.isNotEmpty) {
      activeSku = requestedSku;
      try {
        final db = ref.read(databaseProvider);
        final existingEvent = await db.getEventBySku(requestedSku);
        if (existingEvent == null) {
          await ref.read(eventControllerProvider.notifier).addManualEvent(sku: requestedSku);
        } else if (ref.read(syncSettingsProvider).currentSku.trim().toUpperCase() != requestedSku) {
          ref.read(syncSettingsProvider.notifier).setSku(requestedSku);
        }

        final cleanJoinShare = joinShare?.trim().toUpperCase();
        if (cleanJoinShare != null && cleanJoinShare.isNotEmpty && mounted) {
          final agreed = await ensureAcceptableUseAgreed(context, ref);
          if (agreed && mounted) {
            final joined = await ref.read(shareControllerProvider.notifier).joinShare(
                  shareId: cleanJoinShare,
                  sku: requestedSku,
                );
            if (!joined && mounted) {
              final errorMessage = ref.read(shareControllerProvider).errorMessage ??
                  context.l10n.errorCouldNotJoinShareSession;
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  content: Text(
                    errorMessage,
                    style: TextStyle(color: Theme.of(context).colorScheme.onError),
                  ),
                  backgroundColor: Theme.of(context).colorScheme.error,
                  duration: const Duration(seconds: 6),
                ),
              );
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    ref.read(shareControllerProvider.notifier).loadEventShareState(activeSku);
    _syncRealtimeSubscription();
    _autoFetchMissingTournamentData(activeSku);
  }

  Future<void> _autoFetchMissingTournamentData(String rawSku) async {
    final sku = rawSku.trim().toUpperCase();
    if (sku.isEmpty || !mounted) return;

    // Skip if EventSelectionScreen already initiated a full tournament import
    if (ref.read(eventControllerProvider).isLoading) return;

    try {
      final db = ref.read(databaseProvider);
      final eventRecord = await db.getEventBySku(sku);
      if (eventRecord == null || !mounted) return;

      if (ref.read(eventControllerProvider).isLoading) return;
      if (ref.read(syncSettingsProvider).currentSku.trim().toUpperCase() != sku) return;

      final existingMatches = await db.getMatchesForSku(sku);
      final existingTeams = await db.getTeamsForSku(sku);
      if (!mounted) return;

      if (existingMatches.isEmpty) {
        final result = await ref.read(matchScheduleControllerProvider.notifier).refreshMatches(
              sku: sku,
              fetchTeams: existingTeams.isEmpty,
              forceRefresh: true,
            );
        if (mounted && result.success && result.matchesCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.l10n.workspaceLoadedMatchesForSku(result.matchesCount, sku)),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else if (existingTeams.isEmpty) {
        await ref.read(teamListControllerProvider.notifier).refreshTeams(
              sku: sku,
              forceRefresh: true,
            );
      }
    } catch (_) {
      // Fail silently when offline so local workflow is uninterrupted
    }
  }

  void _startPollingTimer() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) {
        _handlePollingTick();
      }
    });
  }

  void _handlePollingTick() {
    if (!mounted) return;
    if (_realtimeStatus == ShareRealtimeStatus.connected) {
      unawaited(_retryLocalUnsyncedIfNeeded());
    } else {
      _checkSyncIfShared(quiet: true);
    }
  }

  Future<void> _retryLocalUnsyncedIfNeeded() async {
    if (!mounted) return;
    final shareState = ref.read(shareControllerProvider);
    final settings = ref.read(syncSettingsProvider);
    final currentSku = settings.currentSku.trim().toUpperCase();
    if (!shareState.isShared ||
        shareState.sku.trim().toUpperCase() != currentSku ||
        currentSku.isEmpty) {
      return;
    }

    try {
      final db = ref.read(databaseProvider);
      final unsyncedNotes = (await db.getUnsyncedNotes())
          .where((n) => n.sku.trim().toUpperCase() == currentSku)
          .toList();
      if (!mounted) return;
      final hasUnsyncedPhotos = unsyncedNotes.isEmpty
          ? (await db.getUnsyncedPhotosForSku(currentSku)).isNotEmpty
          : false;
      if (!mounted) return;
      if (unsyncedNotes.isNotEmpty || hasUnsyncedPhotos) {
        ref.read(incidentControllerProvider.notifier).triggerSync(quiet: true);
      }
    } catch (_) {}
  }

  void _syncRealtimeSubscription() {
    if (!mounted) return;
    final shareState = ref.read(shareControllerProvider);
    final settings = ref.read(syncSettingsProvider);
    final currentSku = settings.currentSku.trim().toUpperCase();
    final shareSku = shareState.sku.trim().toUpperCase();
    final shareId = shareState.shareId?.trim().toUpperCase() ?? '';
    final serverUrl = settings.serverUrl.trim();
    final deviceId = settings.deviceId.trim();

    if (shareState.isShared &&
        shareId.isNotEmpty &&
        shareSku == currentSku &&
        serverUrl.isNotEmpty &&
        deviceId.isNotEmpty) {
      _realtimeService.updateTarget(
        ShareRealtimeTarget(
          serverUrl: serverUrl,
          shareId: shareId,
          sku: currentSku,
          deviceId: deviceId,
          sessionToken: shareState.effectiveSessionToken,
        ),
      );
    } else {
      _realtimeService.updateTarget(null);
    }
  }

  void _stopPollingTimer() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  void _handleAppLifecycleStateChange(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _isForeground = false;
        _stopPollingTimer();
        _realtimeService.setForeground(false);
        break;
      case AppLifecycleState.resumed:
        _isForeground = true;
        if (mounted) {
          _startPollingTimer();
          _checkSyncIfShared(quiet: true);
          _syncRealtimeSubscription();
          _realtimeService.setForeground(true);
        }
        break;
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _checkSyncIfShared({bool quiet = true}) {
    if (!mounted) return;
    final shareState = ref.read(shareControllerProvider);
    if (shareState.isShared) {
      ref.read(incidentControllerProvider.notifier).triggerSync(quiet: quiet);
      ref.read(shareControllerProvider.notifier).refreshShareStatus(shareState.sku);
    }
  }

  @override
  void dispose() {
    _stopPollingTimer();
    _realtimeService.dispose();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _showImportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => const EventImportSheet(),
    );
  }

  void _showShareSheet(BuildContext context, String sku) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => EventShareSheet(sku: sku),
    );
  }

  void _onDestinationSelected(int idx, SyncSettingsState settings) {
    if (idx == _currentIndex) return;
    final activeSku = settings.currentSku.trim().isNotEmpty
        ? settings.currentSku
        : (widget.initialSku ?? '');
    setState(() => _currentIndex = idx);
    final delegate = AppRouter.maybeDelegateOf(context);
    if (delegate != null && activeSku.isNotEmpty) {
      delegate.push(AppRoutes.eventPath(activeSku, tabIndex: idx));
    }
    if (idx == 1 || idx == 2 || idx == 4) {
      _checkSyncIfShared(quiet: true);
    }
  }

  Widget _buildNavigationRail({
    required BuildContext context,
    required List<_WorkspaceDestination> destinations,
    required bool canExtend,
    required bool isExtended,
    required ValueChanged<int> onSelected,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget? leading;
    if (canExtend) {
      if (isExtended) {
        final railWidth = Theme.of(context).navigationRailTheme.minExtendedWidth ?? 196;
        leading = SizedBox(
          width: railWidth,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      context.l10n.workspaceNavSectionLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: isDark
                            ? const Color(0xFFA1A1AA)
                            : const Color(0xFF52525B),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('workspace_rail_toggle_button'),
                  icon: const Icon(Symbols.left_panel_close),
                  tooltip: context.l10n.workspaceCollapseNavigationTooltip,
                  onPressed: () => setState(() => _isRailExtended = false),
                ),
              ],
            ),
          ),
        );
      } else {
        leading = IconButton(
          key: const ValueKey('workspace_rail_toggle_button'),
          icon: const Icon(Symbols.left_panel_open),
          tooltip: context.l10n.workspaceExpandNavigationTooltip,
          onPressed: () => setState(() => _isRailExtended = true),
        );
      }
    }

    return NavigationRail(
      key: const ValueKey('workspace_navigation_rail'),
      selectedIndex: _currentIndex,
      onDestinationSelected: onSelected,
      extended: isExtended,
      labelType: isExtended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      scrollable: true,
      leading: leading,
      destinations: [
        for (final destination in destinations)
          NavigationRailDestination(
            icon: destination.icon,
            selectedIcon: destination.selectedIcon,
            label: Text(destination.label),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<EventShareState>(shareControllerProvider, (previous, next) {
      if (!mounted) return;
      _syncRealtimeSubscription();
      final sameSku = previous != null &&
          previous.sku.trim().toUpperCase() == next.sku.trim().toUpperCase();
      final justDisconnected = sameSku && previous.isShared && !next.isShared;
      if (!justDisconnected) return;
      final message = next.isSessionTimedOut
          ? context.l10n.eventShareSessionTimedOutMessage
          : next.errorMessage;
      if (message != null && message.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    });
    ref.listen<SyncSettingsState>(syncSettingsProvider, (previous, next) {
      if (!mounted) return;
      if (previous?.currentSku != next.currentSku ||
          previous?.serverUrl != next.serverUrl ||
          previous?.deviceId != next.deviceId) {
        _syncRealtimeSubscription();
      }
    });

    final settings = ref.watch(syncSettingsProvider);
    final experimentalFeaturesEnabled =
        ref.watch(effectiveExperimentalFeaturesEnabledProvider);
    final shareState = ref.watch(shareControllerProvider);
    final activeEventAsync = ref.watch(activeEventProvider);
    final event = activeEventAsync.value;

    final screens = const [
      MatchScheduleScreen(showAppBar: false),
      TeamListScreen(showAppBar: false),
      IncidentLoggerScreen(showAppBar: false),
      RulesScreen(showAppBar: false),
      SettingsScreen(showAppBar: false, isEventManagePage: true),
    ];

    final titles = [
      context.l10n.workspaceTitleMatchSchedule,
      context.l10n.workspaceTitleTeamHistories,
      context.l10n.workspaceTitleNotes,
      context.l10n.workspaceTitleRules,
      context.l10n.workspaceTitleSettings,
    ];

    final isReloadingMatches = ref.watch(matchScheduleControllerProvider);
    final isReloadingTeams = ref.watch(teamListControllerProvider);
    final unreadReportCount = ref.watch(unreadReportCountProvider);

    List<Widget> buildActions() {
      final List<Widget> list = [];

      switch (_currentIndex) {
        case 0: // Matches
          list.add(
            IconButton(
              icon: isReloadingMatches
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Theme.of(context).appBarTheme.foregroundColor,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.refresh),
              tooltip: context.l10n.workspaceRefreshMatchesTooltip,
              onPressed: isReloadingMatches
                  ? null
                  : () async {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.l10n.workspaceCheckingMatchUpdates),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                      final result = await ref.read(matchScheduleControllerProvider.notifier).refreshMatches();
                      if (context.mounted) {
                        if (result.success) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                result.matchesCount > 0
                                    ? context.l10n.workspaceUpdatedMatches(result.matchesCount)
                                    : context.l10n.workspaceMatchScheduleUpToDate,
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(result.errorMessage ?? context.l10n.workspaceFailedToUpdateMatches),
                              backgroundColor: Theme.of(context).colorScheme.error,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    },
            ),
          );
          if (experimentalFeaturesEnabled) {
            list.add(
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: context.l10n.workspaceImportScheduleTooltip,
                onPressed: () => _showImportSheet(context),
              ),
            );
          }
          break;
        case 1: // Teams
          list.add(
            IconButton(
              icon: isReloadingTeams
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Theme.of(context).appBarTheme.foregroundColor,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.refresh),
              tooltip: context.l10n.workspaceRefreshTeamsTooltip,
              onPressed: isReloadingTeams
                  ? null
                  : () async {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.l10n.workspaceCheckingTeamUpdates),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                      final result = await ref.read(teamListControllerProvider.notifier).refreshTeams();
                      if (context.mounted) {
                        if (result.success) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                result.teamsCount > 0
                                    ? context.l10n.workspaceUpdatedTeams(result.teamsCount)
                                    : context.l10n.workspaceTeamListUpToDate,
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(result.errorMessage ?? context.l10n.workspaceFailedToUpdateTeams),
                              backgroundColor: Theme.of(context).colorScheme.error,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    },
            ),
          );
          if (experimentalFeaturesEnabled) {
            list.add(
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: context.l10n.workspaceImportTeamsTooltip,
                onPressed: () => _showImportSheet(context),
              ),
            );
          }
          break;
        case 2: // Incidents
          list.add(
            IconButton(
              icon: settings.isSyncing
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Theme.of(context).appBarTheme.foregroundColor,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.refresh),
              tooltip: context.l10n.workspaceSyncNotesTooltip,
              onPressed: settings.isSyncing
                  ? null
                  : () {
                      ref.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);
                      if (shareState.isShared) {
                        ref.read(shareControllerProvider.notifier).refreshShareStatus(shareState.sku);
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.l10n.workspaceSyncingNotes),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
            ),
          );
          break;
        default:
          break;
      }

      // Share Event button available in header
      // Check both reactive event record and shareState
      final isEventShared = event?.isShared ?? shareState.isShared;
      final isShareForCurrentSku =
          shareState.sku.trim().toUpperCase() == settings.currentSku.trim().toUpperCase();
      final isSessionTimedOut =
          !isEventShared && isShareForCurrentSku && shareState.isSessionTimedOut;
      final role = (event?.shareRole != null ? ShareRole.fromString(event!.shareRole) : null) ?? shareState.role;
      final activeShareParticipants = isShareForCurrentSku && shareState.isShared
          ? shareState.effectiveParticipants(
              localDeviceId: settings.deviceId,
              localRefereeName: settings.refereeName,
              fallbackHostName: context.l10n.commonHeadReferee,
            )
          : const <ShareParticipantModel>[];
      final connectedCount = activeShareParticipants.isNotEmpty
          ? activeShareParticipants.length
          : 1;

      final isDark = Theme.of(context).brightness == Brightness.dark;
      final shareBadgeColor = isDark ? AppTheme.vividGreen : AppTheme.brandGreen;
      Widget shareIcon = Icon(
        isEventShared ? Icons.share : Icons.share_outlined,
        color: isEventShared
            ? (isDark ? Colors.lightGreenAccent : AppTheme.brandGreen)
            : null,
      );

      if (isEventShared) {
        shareIcon = Badge.count(
          count: connectedCount,
          backgroundColor: shareBadgeColor,
          textColor: Colors.white,
          child: shareIcon,
        );
      } else if (isSessionTimedOut) {
        shareIcon = Badge(
          key: const ValueKey('workspace_share_expired_badge'),
          backgroundColor: Colors.red.shade700,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          label: const ExcludeSemantics(
            child: Icon(
              Icons.priority_high,
              size: 12,
              color: Colors.white,
            ),
          ),
          child: shareIcon,
        );
      }

      if (isEventShared && role == ShareRole.admin && unreadReportCount > 0) {
        list.add(
          IconButton(
            key: const ValueKey('workspace_share_reports_warning_button'),
            icon: Icon(
              Icons.warning_amber_rounded,
              color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
            ),
            tooltip: context.l10n.workspaceUserReportsWarningTooltip(unreadReportCount),
            onPressed: () => _showShareSheet(context, settings.currentSku),
          ),
        );
      }

      list.add(
        IconButton(
          icon: shareIcon,
          tooltip: isEventShared
              ? (role == ShareRole.admin
                  ? context.l10n.workspaceHostingOnlineTooltip(connectedCount)
                  : context.l10n.workspaceConnectedOnlineTooltip(connectedCount))
              : (isSessionTimedOut
                  ? context.l10n.workspaceShareSessionTimedOutTooltip
                  : context.l10n.commonShareEventOnline),
          onPressed: () => _showShareSheet(context, settings.currentSku),
        ),
      );

      return list;
    }


    final program = event?.program ?? getSkuProgram(settings.currentSku);
    final season = event?.season ?? '2026-2027';
    final ruleset = getGameRuleset(
      program,
      season,
      locale: Localizations.maybeLocaleOf(context),
    );

    final destinations = [
      _WorkspaceDestination(
        icon: const Icon(Symbols.format_list_numbered),
        selectedIcon: const Icon(Symbols.format_list_numbered, fill: 1),
        label: context.l10n.workspaceNavMatches,
      ),
      _WorkspaceDestination(
        icon: const Icon(Symbols.groups),
        selectedIcon: const Icon(Symbols.groups, fill: 1),
        label: context.l10n.workspaceNavTeams,
      ),
      _WorkspaceDestination(
        icon: const Icon(Symbols.note_stack),
        selectedIcon: const Icon(Symbols.note_stack, fill: 1),
        label: context.l10n.workspaceNavNotes,
      ),
      _WorkspaceDestination(
        icon: const Icon(Icons.menu_book_outlined),
        selectedIcon: const Icon(Icons.menu_book),
        label: context.l10n.workspaceNavRules,
      ),
      _WorkspaceDestination(
        icon: const Icon(Icons.settings_outlined),
        selectedIcon: const Icon(Icons.settings),
        label: context.l10n.workspaceNavSettings,
      ),
    ];

    final windowSize = WindowSizeClass.of(context);
    final useRail = windowSize.usesNavigationRail;
    final canExtendRail = windowSize.supportsExtendedNavigationRail;
    final isRailExtended = canExtendRail && _isRailExtended;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final workspaceBody = IndexedStack(
      key: _workspaceBodyKey,
      index: _currentIndex,
      children: screens,
    );

    return Scaffold(
      appBar: RoboRefAppBar(
        title: _currentIndex == 3
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    titles[_currentIndex],
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    ruleset.version,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      color: isDark
                          ? Colors.white70
                          : const Color(0xFF52525B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              )
            : Text(
                titles[_currentIndex],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
        actions: buildActions(),
      ),
      body: useRail
          ? FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FocusTraversalOrder(
                    order: const NumericFocusOrder(1),
                    child: FocusTraversalGroup(
                      child: _buildNavigationRail(
                        context: context,
                        destinations: destinations,
                        canExtend: canExtendRail,
                        isExtended: isRailExtended,
                        onSelected: (idx) => _onDestinationSelected(idx, settings),
                      ),
                    ),
                  ),
                  VerticalDivider(
                    key: const ValueKey('workspace_rail_divider'),
                    thickness: 1,
                    width: 1,
                    color: isDark
                        ? const Color(0xFF2E332F)
                        : const Color(0xFFE2E8F0),
                  ),
                  Expanded(
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(2),
                      child: FocusTraversalGroup(
                        child: workspaceBody,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : workspaceBody,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (idx) => _onDestinationSelected(idx, settings),
              destinations: [
                for (final destination in destinations)
                  NavigationDestination(
                    icon: destination.icon,
                    selectedIcon: destination.selectedIcon,
                    label: destination.label,
                  ),
              ],
            ),
    );
  }
}
