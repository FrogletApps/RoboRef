import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/sku_utils.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/state/incident_controller.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../sharing/state/share_controller.dart';
import '../../sharing/widgets/event_share_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onNavigateToIncidents;

  const HomeScreen({
    super.key,
    this.onNavigateToIncidents,
  });

  @visibleForTesting
  static void resetDeepLinkCheckForTesting() {
    _HomeScreenState._initialDeepLinkChecked = false;
  }

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static bool _initialDeepLinkChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkInitialDeepLink();
    });
  }

  Future<void> _checkInitialDeepLink() async {
    if (_initialDeepLinkChecked) return;
    _initialDeepLinkChecked = true;

    if (!kIsWeb) return;

    try {
      final params = Uri.base.queryParameters;
      final skuParam = params['sku'] ?? params['SKU'];
      final joinShareParam = params['joinShare'] ?? params['join'] ?? params['shareId'];

      if (skuParam != null && skuParam.trim().isNotEmpty) {
        final cleanSku = skuParam.trim().toUpperCase();
        final db = ref.read(databaseProvider);
        final existingEvent = await db.getEventBySku(cleanSku);

        if (existingEvent == null) {
          await ref.read(eventControllerProvider.notifier).addManualEvent(sku: cleanSku);
        } else {
          ref.read(syncSettingsProvider.notifier).setSku(cleanSku);
        }

        if (joinShareParam != null && joinShareParam.trim().isNotEmpty) {
          final cleanShareId = joinShareParam.trim().toUpperCase();
          await ref.read(shareControllerProvider.notifier).joinShare(
            shareId: cleanShareId,
            sku: cleanSku,
          );
        }

        if (mounted) {
          if (widget.onNavigateToIncidents != null) {
            widget.onNavigateToIncidents!();
          } else {
            AppRouter.push(context, AppRoutes.eventPath(cleanSku));
          }
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final recentEventsAsync = ref.watch(recentEventsStreamProvider);
    final settings = ref.watch(syncSettingsProvider);
    final env = getAppEnvironment();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(recentEventsStreamProvider);
          },
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            children: [
              // 1. RoboRef Title / Brand Bar
              _buildTitleBar(context, env),
              const SizedBox(height: 14),

              // 2. Quick Actions Grid (Share RoboRef | Settings)
              _buildQuickActionsGrid(context),
              const SizedBox(height: 16),

              // 3. Primary Action: Add a new event button
              _buildAddEventButton(context),
              const SizedBox(height: 20),

              // 4. Recent Events List / Welcome Section
              recentEventsAsync.when(
                loading: () => _buildWelcomeCard(context),
                error: (err, stack) => _buildWelcomeCard(context),
                data: (events) {
                  if (events.isEmpty) {
                    return _buildWelcomeCard(context);
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.homeRecentTournaments,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...events.map((event) {
                      final isShared = event.isShared;
                      final serverType = getLocalizedServerTypeDisplayName(context, settings.serverUrl);
                      final color = getSkuColor(event.sku);
                      final colorScheme = Theme.of(context).colorScheme;
                      final brightness = Theme.of(context).brightness;
                      final isDark = brightness == Brightness.dark;
                      final skuTextColor = getSkuForegroundColor(event.sku, brightness);
                      final shareBadgeFg = isDark ? Colors.green.shade300 : Colors.green.shade800;
                      final dateRange = formatEventDateRange(
                        event.startDate,
                        event.endDate,
                        Localizations.maybeLocaleOf(context)?.toString(),
                      );

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                            width: 1.0,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            ref.read(syncSettingsProvider.notifier).setSku(event.sku);
                            if (widget.onNavigateToIncidents != null) {
                              widget.onNavigateToIncidents!();
                            } else {
                              AppRouter.push(context, AppRoutes.eventPath(event.sku));
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14.0, 6.0, 4.0, 14.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Row: SKU Badge + Dates + Sharing indicator
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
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
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                ExcludeSemantics(
                                                  child: Text('•', style: TextStyle(color: colorScheme.onSurfaceVariant)),
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    dateRange,
                                                    style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          if (isShared)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.green.withValues(alpha: isDark ? 0.2 : 0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.share, size: 12, color: shareBadgeFg),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      context.l10n.homeSharingLabel(serverType),
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                        color: shareBadgeFg,
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      icon: Icon(Icons.more_vert, size: 18, color: colorScheme.onSurfaceVariant),
                                      tooltip: context.l10n.homeMoreOptionsForEventTooltip(event.name),
                                      onSelected: (action) {
                                        if (action == 'share') {
                                          showModalBottomSheet(
                                            context: context,
                                            isScrollControlled: true,
                                            shape: const RoundedRectangleBorder(
                                              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                                            ),
                                            builder: (ctx) => EventShareSheet(sku: event.sku),
                                          );
                                        } else if (action == 'hide') {
                                          ref.read(eventControllerProvider.notifier).hideEvent(event.sku);
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text(context.l10n.homeRemovedFromRecent(event.sku))),
                                          );
                                        }
                                      },
                                      itemBuilder: (context) => [
                                        PopupMenuItem(
                                          value: 'share',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.share_outlined, size: 16),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(context.l10n.commonShareEventOnline),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'hide',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.visibility_off, size: 16),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(context.l10n.homeRemoveFromRecent),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),

                                // Event Name
                                Padding(
                                  padding: const EdgeInsets.only(right: 10.0),
                                  child: Text(
                                    event.name,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                  ),
                                ),

                                // Venue / City Location
                                if (event.venue != null || event.city != null) ...[
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10.0),
                                    child: Row(
                                      children: [
                                        Icon(Icons.location_on_outlined, size: 13, color: colorScheme.onSurfaceVariant),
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
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// RoboRef Title Bar matching RoboRef-Deprecated styling
  Widget _buildTitleBar(BuildContext context, AppEnvironment env) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Logo box
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDark ? const Color(0xFF3F3F46) : const Color(0xFFD4D4D8),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'assets/icons/roboref-192x192.png',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(width: 10),

          // Title
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  letterSpacing: -0.5,
                  color: isDark ? const Color(0xFFF4F4F5) : const Color(0xFF18181B),
                ),
                children: [
                  const TextSpan(text: 'RoboRef'),
                  TextSpan(
                    text: '.app',
                    style: TextStyle(
                      color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A),
                    ),
                  ),
                ],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Environment Badge
          if (env == AppEnvironment.local)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626), // Red-600
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                context.l10n.envBadgeLocal,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            )
          else if (env == AppEnvironment.test)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFACC15), // Yellow-400
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                context.l10n.envBadgeTest,
                style: const TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 2-Column Quick Actions Grid: Share | Settings
  Widget _buildQuickActionsGrid(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        // Share RoboRef Button
        Expanded(
          child: _buildQuickActionButton(
            context,
            icon: Icons.qr_code_2_rounded,
            label: context.l10n.homeShareRoboRef,
            isDark: isDark,
            onTap: () {
              AppRouter.push(context, AppRoutes.share);
            },
          ),
        ),
        const SizedBox(width: 8),

        // Settings Button
        Expanded(
          child: _buildQuickActionButton(
            context,
            icon: Icons.settings_outlined,
            label: context.l10n.homeSettings,
            isDark: isDark,
            onTap: () {
              AppRouter.push(context, AppRoutes.settings);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isDark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF3F3F46) : const Color(0xFFE4E4E7),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Prominent "+ Add a new event" Primary Button
  Widget _buildAddEventButton(BuildContext context) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.vividGreen, // Vivid Green (#16A34A)
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 2,
      ),
      onPressed: () {
        AppRouter.push(context, AppRoutes.events);
      },
      icon: const Icon(Icons.add, size: 24),
      label: Text(
        context.l10n.homeAddNewEvent,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Welcome guidance card when no tournaments exist in database
  Widget _buildWelcomeCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.homeWelcomeTitle,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.homeWelcomeDescription,
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.homeWelcomeInstruction,
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B),
            ),
          ),
        ],
      ),
    );
  }
}
