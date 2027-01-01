import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/debug_info_formatter.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../core/utils/external_url_launcher.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../state/sync_settings_controller.dart';
import '../../incidents/state/incident_controller.dart';
import '../../incidents/state/referee_name_provider.dart';
import '../../event_data/screens/event_import_sheet.dart';
import '../../event_selection/state/event_controller.dart';
import '../../sharing/models/share_models.dart';
import '../../sharing/state/share_controller.dart';
import '../../sharing/widgets/acceptable_use_dialog.dart';
import '../../sharing/widgets/event_share_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  final bool? isEventManagePage;
  final String? eventSku;
  final String? overrideVersion;
  final bool? overrideIsWeb;

  const SettingsScreen({
    super.key,
    this.showAppBar = true,
    this.isEventManagePage,
    this.eventSku,
    this.overrideVersion,
    this.overrideIsWeb,
  });

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _nameController;
  late TextEditingController _serverController;
  final FocusNode _nameFocusNode = FocusNode();
  final FocusNode _serverFocusNode = FocusNode();
  bool _initialized = false;
  SyncServerPreset _selectedServerPreset = SyncServerPreset.local;
  String _lastSyncedServerUrl = '';
  bool _isTestingConnection = false;
  String _version = '2026.10.16+167';

  @override
  void initState() {
    super.initState();
    if (widget.overrideVersion != null) {
      _version = widget.overrideVersion!;
    } else {
      _loadAppVersion();
    }
    Future.microtask(() {
      if (mounted) {
        final settings = ref.read(syncSettingsProvider);
        final currentSku = (widget.eventSku ?? settings.currentSku).trim().toUpperCase();
        if (currentSku.isNotEmpty) {
          ref.read(shareControllerProvider.notifier).loadEventShareState(currentSku);
        }
        if (settings.connectionStatus != ServerConnectionStatus.unknown &&
            settings.serverVersion == null) {
          ref.read(syncSettingsProvider.notifier).fetchServerInfo();
        }
      }
    });
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        if (info.buildNumber.isNotEmpty) {
          _version = '${info.version}+${info.buildNumber}';
        } else {
          _version = info.version;
        }
      });
    } catch (_) {
      // Fallback to default version if platform channel is unavailable (e.g. tests)
    }
  }

  bool get _isEventManagePage => widget.isEventManagePage ?? !widget.showAppBar;

  String _formatThresholdOption(BuildContext context, int value) {
    if (value <= kEscalateToDqOff) {
      return context.l10n.settingsEscalateToDqOptionOff;
    }
    return context.l10n.settingsEscalateToDqOptionCount(value);
  }

  Future<void> _openExternalUrl(BuildContext context, String urlString) async {
    final trimmed = urlString.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return;

    final scheme = uri.scheme.toLowerCase();
    final copyValue = scheme == 'mailto' && uri.path.isNotEmpty ? uri.path : trimmed;

    bool launched = false;
    try {
      launched = await launchExternalUrl(uri);
    } catch (_) {
      launched = false;
    }

    if (!launched) {
      await Clipboard.setData(ClipboardData(text: copyValue));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(context.l10n.commonLinkCopiedToClipboard(copyValue)),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }
  }

  @override
  void dispose() {
    try {
      ref.read(shareControllerProvider.notifier).flushRefereeNameChange();
    } catch (_) {}
    _nameFocusNode.dispose();
    _serverFocusNode.dispose();
    _nameController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final settings = ref.watch(syncSettingsProvider);
        final themeMode = ref.watch(themeModeProvider);
        final selectedLocale = ref.watch(localeProvider);
        final selectedLocaleCode = localeToOptionCode(selectedLocale);
        final currentSku = (widget.eventSku ?? settings.currentSku).trim().toUpperCase();
        final shareState = ref.watch(shareControllerProvider);
        final activeEventAsync = ref.watch(activeEventProvider);
        final event = activeEventAsync.value;
        final effectiveEventThreshold = ref.watch(activeEventEscalateToDqThresholdProvider);

        final isEventShared = _isEventManagePage && (
          (event != null && event.sku == currentSku && event.isShared) ||
          (shareState.sku == currentSku && shareState.isShared)
        );
        final isShareAdmin = _isEventManagePage && isEventShared && (
          (event != null && event.sku == currentSku && event.shareRole == 'admin') ||
          (shareState.sku == currentSku && shareState.role == ShareRole.admin)
        );
        final refereeNames = ref.watch(refereeNameMapProvider);
        final fallbackAdminName = (event?.adminRefereeName?.isNotEmpty ?? false)
            ? event!.adminRefereeName!
            : (shareState.adminRefereeName ?? context.l10n.commonHeadReferee);
        final adminName = resolveRefereeName(
          deviceId: event?.adminDeviceId ?? shareState.adminDeviceId,
          fallbackName: fallbackAdminName,
          refereeNames: refereeNames,
        );

        final vexEventsUrl = currentSku.isNotEmpty
            ? 'https://events.vex.com/$currentSku.html'
            : 'https://events.vex.com';
        final actualEnv = ref.watch(syncSettingsEnvironmentProvider) ?? getAppEnvironment();
        final isActualNonLiveEnv =
            actualEnv == AppEnvironment.local || actualEnv == AppEnvironment.test;
        final effectiveEnv = ref.watch(effectiveAppEnvironmentProvider);
        final isEffectiveNonLiveEnv =
            effectiveEnv == AppEnvironment.local || effectiveEnv == AppEnvironment.test;
        final effectiveExperimentalEnabled =
            ref.watch(effectiveExperimentalFeaturesEnabledProvider);
        final showSyncServerConfig = isEffectiveNonLiveEnv;
        final canEditSyncServer = !_isEventManagePage || !isEventShared || isShareAdmin;
        final colorScheme = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final successGreen = isDark ? Colors.green.shade300 : Colors.green.shade800;
        final errorRed = isDark ? Colors.red.shade300 : Colors.red.shade800;
        final infoBlue = isDark ? Colors.blue.shade300 : Colors.blue.shade800;

        if (!_initialized) {
          _nameController = TextEditingController(text: settings.refereeName);
          _serverController = TextEditingController(text: settings.serverUrl);
          _lastSyncedServerUrl = settings.serverUrl;
          _selectedServerPreset = detectSyncServerPreset(settings.serverUrl);
          _initialized = true;
        } else {
          if (!_nameFocusNode.hasFocus && _nameController.text != settings.refereeName) {
            _nameController.text = settings.refereeName;
          }
          if (settings.serverUrl != _lastSyncedServerUrl && !_isTestingConnection) {
            _lastSyncedServerUrl = settings.serverUrl;
            if (!_serverFocusNode.hasFocus && _serverController.text != settings.serverUrl) {
              _serverController.text = settings.serverUrl;
            }
            _selectedServerPreset = detectSyncServerPreset(settings.serverUrl);
          }
        }

        final dateRange = event != null
            ? formatEventDateRange(
                event.startDate,
                event.endDate,
                getUserLocale(context),
              )
            : '';
        final locationSummary = event != null
            ? [event.venue, event.city, event.region]
                .where((s) => s != null && s.isNotEmpty)
                .join(', ')
            : '';
        final skuColor = currentSku.isNotEmpty ? getSkuColor(currentSku) : colorScheme.primary;
        final skuTextColor = currentSku.isNotEmpty
            ? getSkuForegroundColor(currentSku, Theme.of(context).brightness)
            : colorScheme.primary;
        final serverType = getLocalizedServerTypeDisplayName(context, settings.serverUrl);

        return Scaffold(
          appBar: widget.showAppBar
              ? RoboRefAppBar(
                  title: Text(
                    context.l10n.settingsTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              // Current Event Banner (Event Manage Page only)
              if (_isEventManagePage) ...[
                Text(
                  context.l10n.settingsCurrentEventSection,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Card(
                  key: const ValueKey('manage_connected_event_card'),
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (currentSku.isNotEmpty || dateRange.isNotEmpty || isEventShared)
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (currentSku.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: skuColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: skuColor.withValues(alpha: 0.4)),
                                  ),
                                  child: Text(
                                    currentSku,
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
                                    if (currentSku.isNotEmpty) ...[
                                      ExcludeSemantics(
                                        child: Text(
                                          '•',
                                          style: TextStyle(color: colorScheme.onSurfaceVariant),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Flexible(
                                      child: Text(
                                        dateRange,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              if (isEventShared)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: isDark ? 0.2 : 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ExcludeSemantics(
                                        child: Icon(Icons.share, size: 12, color: successGreen),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          context.l10n.homeSharingLabel(serverType),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: successGreen,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        if (event != null && event.name.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            event.name,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                        if (locationSummary.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  locationSummary,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final textScale = MediaQuery.textScalerOf(context).scale(14.0) / 14.0;
                            final stackButtons = constraints.maxWidth < 360 * textScale;
                            final vexEventsButton = OutlinedButton.icon(
                              key: const ValueKey('manage_vex_events_button'),
                              onPressed: () => _openExternalUrl(context, vexEventsUrl),
                              icon: const Icon(Icons.public, size: 18),
                              label: Text(context.l10n.settingsVexEventsPage),
                            );
                            final switchEventButton = OutlinedButton.icon(
                              key: const ValueKey('manage_switch_event_button'),
                              onPressed: () => AppRouter.goHome(context),
                              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                              label: Text(context.l10n.settingsSwitchEventButton),
                            );
                            if (stackButtons) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  vexEventsButton,
                                  const SizedBox(height: 8),
                                  switchEventButton,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: vexEventsButton),
                                const SizedBox(width: 8),
                                Expanded(child: switchEventButton),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
              ],

              // Referee Setup Section
              Text(
                context.l10n.settingsRefereeSetupSection,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                focusNode: _nameFocusNode,
                decoration: InputDecoration(
                  labelText: context.l10n.settingsRefereeNameLabel,
                  hintText: context.l10n.settingsRefereeNameHint,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixText: ref.watch(localRefereeDisambiguationSuffixProvider),
                  suffixStyle: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onChanged: (val) => ref.read(syncSettingsProvider.notifier).setRefereeName(val.trim()),
                onSubmitted: (_) => ref.read(shareControllerProvider.notifier).flushRefereeNameChange(),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 24),

              // Escalate to DQ Section
              Text(
                context.l10n.settingsEscalateToDqSection,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                !_isEventManagePage
                    ? context.l10n.settingsEscalateToDqDefaultDescription
                    : (!isEventShared
                        ? context.l10n.settingsEscalateToDqEventDescription
                        : (isShareAdmin
                            ? context.l10n.settingsEscalateToDqSharedAdminDescription
                            : context.l10n.settingsEscalateToDqSharedMemberDescription)),
                style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (_isEventManagePage && isEventShared && !isShareAdmin) ...[
                Container(
                  key: const ValueKey('event_escalate_to_dq_member_lock_notice'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(Icons.lock_outline, size: 20, color: infoBlue),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.l10n.settingsEscalateToDqManagedByHostNotice(adminName),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: infoBlue),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  key: const ValueKey('event_escalate_to_dq_readonly_card'),
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: const ExcludeSemantics(child: Icon(Icons.gavel_outlined)),
                    title: Text(
                      _formatThresholdOption(context, effectiveEventThreshold),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      context.l10n.settingsEscalateToDqReadOnlySubtitle,
                      style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ] else ...[
                DropdownButtonFormField<int>(
                  key: ValueKey(
                    _isEventManagePage
                        ? 'event_escalate_to_dq_dropdown_$effectiveEventThreshold'
                        : 'default_escalate_to_dq_dropdown_${settings.defaultEscalateToDqThreshold}',
                  ),
                  initialValue: _isEventManagePage
                      ? effectiveEventThreshold
                      : settings.defaultEscalateToDqThreshold,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsEscalateToDqLabel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: const Icon(Icons.gavel_outlined),
                  ),
                  items: kEscalateToDqOptions
                      .map(
                        (val) => DropdownMenuItem<int>(
                          value: val,
                          child: Text(
                            _formatThresholdOption(context, val),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (newVal) {
                    if (newVal == null) return;
                    if (_isEventManagePage) {
                      ref
                          .read(shareControllerProvider.notifier)
                          .updateEventEscalateToDqThreshold(currentSku, newVal);
                    } else {
                      ref
                          .read(syncSettingsProvider.notifier)
                          .setDefaultEscalateToDqThreshold(newVal);
                    }
                  },
                ),
              ],
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 24),


              // Sync & Sharing Section (on Event Manage Page when sharing is NOT enabled)
              if (_isEventManagePage && !isEventShared) ...[
                Text(
                  context.l10n.settingsSyncSharingSection,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.cloud_off_outlined, color: colorScheme.onSurfaceVariant, size: 22),
                            const SizedBox(width: 8),
                            Text(
                              context.l10n.settingsSharingNotEnabled,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.l10n.settingsSharingNotEnabledDescription,
                          style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                              ),
                              builder: (ctx) => EventShareSheet(sku: currentSku),
                            );
                          },
                          icon: const Icon(Icons.share, size: 18),
                          label: Text(context.l10n.commonShareEventOnline),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
              ],

              // Sync Server Configuration (Test/Local builds only)
              if (showSyncServerConfig) ...[
                Text(
                  context.l10n.settingsSyncServerConfigSection,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  canEditSyncServer
                      ? context.l10n.settingsSyncServerConfigAdminDesc
                      : context.l10n.settingsSyncServerConfigMemberDesc,
                  style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 12),

                if (!canEditSyncServer) ...[
                  // Member View: Notice that host manages the sync server
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        ExcludeSemantics(
                          child: Icon(Icons.lock_outline, size: 20, color: infoBlue),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            context.l10n.settingsManagedByHostNotice(adminName),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: infoBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: ListTile(
                      leading: const ExcludeSemantics(child: Icon(Icons.dns_outlined)),
                      title: Text(
                        settings.serverUrl,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        getLocalizedServerTypeDisplayName(context, settings.serverUrl),
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                ] else ...[
                  // Admin / Main Settings View: Sync Server Mode Dropdown
                  DropdownButtonFormField<SyncServerPreset>(
                    key: ValueKey('sync_server_mode_dropdown_${_selectedServerPreset.name}'),
                    initialValue: _selectedServerPreset,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.l10n.settingsSyncServerModeLabel,
                      border: const OutlineInputBorder(),
                      isDense: true,
                      prefixIcon: const Icon(Icons.dns_outlined),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: SyncServerPreset.local,
                        child: Text(
                          context.l10n.settingsServerOptionLocal,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: SyncServerPreset.test,
                        child: Text(
                          context.l10n.settingsServerOptionTest,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: SyncServerPreset.live,
                        child: Text(
                          context.l10n.settingsServerOptionLive,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: SyncServerPreset.custom,
                        child: Text(
                          context.l10n.settingsServerOptionCustom,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (newPreset) {
                      if (newPreset == null) return;
                      final presetUrl = urlForSyncServerPreset(newPreset);
                      setState(() {
                        _selectedServerPreset = newPreset;
                        if (presetUrl != null) {
                          _serverController.text = presetUrl;
                          _lastSyncedServerUrl = presetUrl;
                          ref.read(syncSettingsProvider.notifier).setServerUrl(
                                presetUrl,
                                sku: _isEventManagePage ? currentSku : null,
                                clearEventOverrides: !_isEventManagePage,
                              );
                        }
                      });
                    },
                  ),

                  // Custom Server URL free-text input
                  if (_selectedServerPreset == SyncServerPreset.custom) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _serverController,
                      focusNode: _serverFocusNode,
                      decoration: InputDecoration(
                        labelText: context.l10n.settingsServerOptionCustom,
                        hintText: context.l10n.settingsCustomServerUrlHint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: const Icon(Icons.link),
                      ),
                      onChanged: (val) {
                        final trimmed = val.trim();
                        _lastSyncedServerUrl = trimmed;
                        ref.read(syncSettingsProvider.notifier).setServerUrl(
                              trimmed,
                              sku: _isEventManagePage ? currentSku : null,
                              clearEventOverrides: !_isEventManagePage,
                            );
                      },
                    ),
                  ],
                ],

                const SizedBox(height: 16),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(context.l10n.settingsServerStatusLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                              _buildConnectionBadge(context, settings.connectionStatus, settings.serverUrl),
                            ],
                          ),
                        ),
                        if (settings.lastConnectionMessage != null) ...[
                          const SizedBox(height: 6),
                          Semantics(
                            container: true,
                            liveRegion: true,
                            child: Row(
                              children: [
                                ExcludeSemantics(
                                  child: Icon(
                                    settings.lastConnectionSuccess == true
                                        ? Icons.check_circle
                                        : Icons.error_outline,
                                    size: 14,
                                    color: settings.lastConnectionSuccess == true
                                        ? successGreen
                                        : errorRed,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    settings.lastConnectionMessage!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: settings.lastConnectionSuccess == true
                                          ? successGreen
                                          : errorRed,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(context.l10n.settingsSyncStatusLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                              if (settings.isSyncing)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                                    const SizedBox(width: 6),
                                    Text(context.l10n.settingsSyncingStatus, style: TextStyle(color: infoBlue)),
                                  ],
                                )
                              else
                                Text(context.l10n.settingsIdleReadyStatus, style: TextStyle(color: successGreen, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(context.l10n.settingsDeviceUuid(settings.deviceId), style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant)),
                        if (settings.lastSyncTime != null) ...[
                          const SizedBox(height: 4),
                          Text(context.l10n.settingsLastSync(settings.lastSyncTime!), style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant)),
                        ],
                        if (settings.lastError != null) ...[
                          const SizedBox(height: 6),
                          Semantics(
                            container: true,
                            liveRegion: true,
                            child: Text(context.l10n.settingsErrorPrefix(settings.lastError!), style: TextStyle(fontSize: 12, color: errorRed)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: const ValueKey('settings_test_connection_button'),
                    onPressed: (_isTestingConnection || settings.isSyncing)
                        ? null
                        : () async {
                            final targetUrl = canEditSyncServer
                                ? _serverController.text.trim()
                                : settings.serverUrl.trim();
                            if (canEditSyncServer) {
                              _lastSyncedServerUrl = targetUrl;
                              ref.read(syncSettingsProvider.notifier).setServerUrl(
                                    targetUrl,
                                    sku: _isEventManagePage ? currentSku : null,
                                    clearEventOverrides: !_isEventManagePage,
                                    checkHealth: false,
                                  );
                            }

                            setState(() => _isTestingConnection = true);

                            final messenger = ScaffoldMessenger.of(context);
                            final testingMsg = context.l10n.settingsTestingConnectionTo(
                              targetUrl.isEmpty ? context.l10n.settingsTestingDefaultTarget : targetUrl,
                            );
                            messenger.hideCurrentSnackBar();
                            messenger.showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 4),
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
                                        testingMsg,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );

                            final result = await ref
                                .read(syncSettingsProvider.notifier)
                                .checkServerHealth(targetUrl);

                            if (!context.mounted) return;
                            setState(() => _isTestingConnection = false);

                            messenger.hideCurrentSnackBar();
                            messenger.showSnackBar(
                              SnackBar(
                                backgroundColor: result.isSuccess ? Colors.green.shade800 : Colors.red.shade800,
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 4),
                                content: Row(
                                  children: [
                                    Icon(
                                      result.isSuccess ? Icons.check_circle_outline : Icons.error_outline,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        result.isSuccess
                                            ? context.l10n.settingsConnectionSuccessful(result.message)
                                            : context.l10n.settingsConnectionFailed(result.message),
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );

                            if (result.isSuccess) {
                              unawaited(
                                ref
                                    .read(incidentControllerProvider.notifier)
                                    .triggerSync(fullResync: true),
                              );
                            }
                          },
                    icon: _isTestingConnection
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_find),
                    label: Text(_isTestingConnection ? context.l10n.settingsTestingButton : context.l10n.settingsTestConnectionButton),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
              ],

              // Appearance Section
              Text(
                context.l10n.settingsAppearanceSection,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.settingsThemeDescription,
                style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      label: Text(context.l10n.settingsThemeDevice),
                      icon: const Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text(context.l10n.settingsThemeLight),
                      icon: const Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text(context.l10n.settingsThemeDark),
                      icon: const Icon(Icons.dark_mode_outlined),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (Set<ThemeMode> newSelection) {
                    ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
                  },
                ),
              ),
              if (effectiveExperimentalEnabled) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('language_dropdown_$selectedLocaleCode'),
                  initialValue: selectedLocaleCode,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsLanguageLabel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: const Icon(Icons.language_outlined),
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: 'system',
                      child: Text(
                        context.l10n.settingsLanguageSystemDefault,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...supportedLocaleOptions.map(
                      (option) => DropdownMenuItem<String>(
                        value: option.code,
                        child: Text(option.nativeName),
                      ),
                    ),
                  ],
                  onChanged: (newCode) {
                    if (newCode == null) return;
                    ref.read(localeProvider.notifier).setLocaleByCode(newCode);
                  },
                ),
              ],
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 24),

              // About RoboRef Section
              Text(
                context.l10n.settingsAboutSection,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _buildVersionCard(
                context,
                Theme.of(context).brightness == Brightness.dark,
                settings,
                effectiveEnv,
              ),
              const SizedBox(height: 10),
              if (AppRouter.isChangelogAvailable(
                isWeb: widget.overrideIsWeb ?? kIsWeb,
                emulateIos: settings.emulateIosEnabled,
                environment: effectiveEnv,
              )) ...[
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.history_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      context.l10n.changelogTitle,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () {
                      AppRouter.push(context, AppRoutes.changelog);
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
              // Hidden on native iOS (App Store Guideline 2.3.10 — repo README links to Android/Google Play)
              if (!AppRouter.isEffectiveIosPlatform(
                isWeb: widget.overrideIsWeb ?? kIsWeb,
                emulateIos: settings.emulateIosEnabled,
                environment: effectiveEnv,
              )) ...[
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.code_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      context.l10n.settingsViewSourceItem,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => _openExternalUrl(context, 'https://github.com/FrogletApps/RoboRef'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: ListTile(
                  leading: Icon(
                    Icons.shield_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    context.l10n.privacyTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    AppRouter.push(context, AppRoutes.privacy);
                  },
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: ListTile(
                  key: const ValueKey('settings_acceptable_use_tile'),
                  leading: Icon(
                    Icons.gavel_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    context.l10n.acceptableUseTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => showAcceptableUseAgreementDialog(context),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: ListTile(
                  leading: Icon(
                    Icons.mail_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    context.l10n.settingsContactUsItem,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => _showContactUsDialog(context),
                ),
              ),
              // Debug Mode & Experimental Features (only shown in local or test deployments)
              if (isActualNonLiveEnv) ...[
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
                Text(
                  context.l10n.settingsDebugModeSection,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isEffectiveNonLiveEnv) ...[
                        CheckboxListTile(
                          key: const ValueKey('debug_emulate_ios_checkbox'),
                          title: Text(context.l10n.settingsDebugEmulateIosLabel),
                          subtitle: Text(context.l10n.settingsDebugEmulateIosDescription),
                          value: settings.emulateIosEnabled,
                          onChanged: (val) {
                            ref
                                .read(syncSettingsProvider.notifier)
                                .setEmulateIosEnabled(val ?? false);
                          },
                        ),
                        if (settings.emulateIosEnabled && settings.ugcTermsAccepted) ...[
                          const Divider(height: 1),
                          ListTile(
                            key: const ValueKey('debug_reset_terms_tile'),
                            dense: true,
                            leading: Icon(
                              Icons.restart_alt,
                              color: colorScheme.primary,
                            ),
                            title: Text(context.l10n.settingsDebugResetTermsButton),
                            onTap: () {
                              ref
                                  .read(syncSettingsProvider.notifier)
                                  .setUgcTermsAccepted(false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(context.l10n.settingsDebugResetTermsSnackbar),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                        ],
                        const Divider(height: 1),
                      ],
                      CheckboxListTile(
                        key: const ValueKey('debug_emulate_live_checkbox'),
                        title: Text(context.l10n.settingsDebugEmulateLiveLabel),
                        subtitle: Text(context.l10n.settingsDebugEmulateLiveDescription),
                        value: settings.emulateLiveEnabled,
                        onChanged: (val) {
                          ref
                              .read(syncSettingsProvider.notifier)
                              .setEmulateLiveEnabled(val ?? false);
                        },
                      ),
                    ],
                  ),
                ),
                if (isEffectiveNonLiveEnv) ...[
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 24),
                  Text(
                    context.l10n.settingsExperimentalSection,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: CheckboxListTile(
                      title: Text(
                        context.l10n.settingsExperimentalCheckboxLabel,
                      ),
                      value: settings.experimentalFeaturesEnabled,
                      onChanged: (val) async {
                        if (val == true) {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(ctx.l10n.settingsExperimentalWarningTitle),
                              content: Text(
                                ctx.l10n.settingsExperimentalWarningContent,
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: Text(ctx.l10n.commonCancel),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(ctx.l10n.commonEnable),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            ref.read(syncSettingsProvider.notifier).setExperimentalFeaturesEnabled(true);
                          }
                        } else {
                          ref.read(syncSettingsProvider.notifier).setExperimentalFeaturesEnabled(false);
                        }
                      },
                    ),
                  ),

                  if (settings.experimentalFeaturesEnabled) ...[
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 24),
                    Text(
                      context.l10n.settingsImportEventDataSection,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.l10n.settingsImportEventDataDescription,
                      style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                          ),
                          builder: (ctx) => const EventImportSheet(),
                        );
                      },
                      icon: const Icon(Icons.file_upload_outlined),
                      label: Text(context.l10n.settingsImportEventDataButton),
                    ),
                  ],
                ],
                const SizedBox(height: 24),
              ],
            const SizedBox(height: 16),
          ],
        ),
        );
      },
    );
  }

  void _showContactUsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.mail_outline_rounded,
                color: Theme.of(dialogContext).colorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dialogContext.l10n.settingsContactUsItem,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dialogContext.l10n.settingsContactUsDescription,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(dialogContext).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.email_outlined,
                      color: Theme.of(dialogContext).colorScheme.primary,
                    ),
                    title: const Text(
                      'dev@roboref.app',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openExternalUrl(context, 'mailto:dev@roboref.app'),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(dialogContext).colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.bug_report_outlined,
                      color: Theme.of(dialogContext).colorScheme.primary,
                    ),
                    title: Text(
                      dialogContext.l10n.settingsContactUsGithubIssues,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'https://github.com/FrogletApps/RoboRef/issues',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openExternalUrl(context, 'https://github.com/FrogletApps/RoboRef/issues'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.l10n.commonClose),
            ),
          ],
        );
      },
    );
  }

  Widget _buildConnectionBadge(BuildContext context, ServerConnectionStatus status, [String? serverUrl]) {
    switch (status) {
      case ServerConnectionStatus.connectedLocal:
        final urlLower = (serverUrl ?? '').toLowerCase();
        final isLocalhost = urlLower.contains('localhost') || urlLower.contains('127.0.0.1');
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.green.shade100,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi, size: 14, color: Colors.green.shade900),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  isLocalhost ? context.l10n.settingsBadgeLocalhost : context.l10n.settingsBadgeVenueLan,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      case ServerConnectionStatus.connectedCloud:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.blue.shade100,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_done, size: 14, color: Colors.blue.shade900),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  context.l10n.settingsBadgeCloudServer,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      case ServerConnectionStatus.unreachable:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.red.shade100,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 14, color: Colors.red.shade900),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  context.l10n.settingsBadgeOffline,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      case ServerConnectionStatus.unknown:
        return Text(
          context.l10n.settingsBadgeChecking,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
        );
    }
  }

  Widget _buildVersionText(String text, TextStyle style) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: style,
      ),
    );
  }

  Widget _buildCopyInfoButton(
    BuildContext context, {
    required SyncSettingsState settings,
    required AppEnvironment appEnvironment,
  }) {
    return TextButton.icon(
      key: const ValueKey('copy_debug_info_button'),
      onPressed: () {
        final debugInfo = buildDebugInfoText(
          appVersion: _version,
          appEnvironment: appEnvironment,
          serverUrl: settings.serverUrl,
          connectionStatus: settings.connectionStatus,
          serverName: settings.serverName,
          serverVersion: settings.serverVersion,
          serverEnvironment: settings.serverEnvironment,
        );
        Clipboard.setData(ClipboardData(text: debugInfo));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.settingsDebugInfoCopied),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      icon: const Icon(Icons.copy, size: 16),
      label: Text(context.l10n.settingsCopyInfoButton),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildVersionValueContainer(
    BuildContext context, {
    required bool isDark,
    required Widget child,
    double? width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: child,
    );
  }

  double _measureTextWidth(
    BuildContext context,
    String text,
    TextStyle? style,
    TextScaler textScaler,
  ) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(text: text, style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width.ceilToDouble() + 4.0;
  }

  Widget _buildVersionEntry(
    BuildContext context, {
    required bool isDark,
    required double maxWidth,
    required double labelWidth,
    required double? alignedLabelWidth,
    required double minBoxWidth,
    required String label,
    required TextStyle labelStyle,
    required String displayValue,
    required TextStyle valueStyle,
  }) {
    const labelFieldGap = 12.0;
    final effectiveLabelWidth = alignedLabelWidth ?? labelWidth;
    final canPlaceSideBySide =
        effectiveLabelWidth + labelFieldGap + minBoxWidth <= maxWidth;

    if (canPlaceSideBySide) {
      // Stage 1: Full label to the left of the version box on a single row
      final labelWidget = Text(
        label,
        style: labelStyle,
        maxLines: 1,
        softWrap: false,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (alignedLabelWidth != null)
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: alignedLabelWidth),
              child: labelWidget,
            )
          else
            labelWidget,
          const SizedBox(width: labelFieldGap),
          Expanded(
            child: _buildVersionValueContainer(
              context,
              isDark: isDark,
              child: _buildVersionText(displayValue, valueStyle),
            ),
          ),
        ],
      );
    }

    // Stage 2: Label above the full-width version box
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: labelStyle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        _buildVersionValueContainer(
          context,
          isDark: isDark,
          width: double.infinity,
          child: _buildVersionText(displayValue, valueStyle),
        ),
      ],
    );
  }

  /// Version Card with a single top-right Copy Info button and RoboRef / Server version rows
  Widget _buildVersionCard(
    BuildContext context,
    bool isDark,
    SyncSettingsState settings,
    AppEnvironment appEnvironment,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: colorScheme.onSurfaceVariant,
    );
    const activeVersionStyle = TextStyle(
      fontFamily: 'monospace',
      fontWeight: FontWeight.bold,
      fontSize: 15,
    );
    final placeholderVersionStyle = TextStyle(
      fontSize: 14,
      color: colorScheme.onSurfaceVariant,
    );

    final appLabel = context.l10n.settingsRoboRefVersionLabel;
    final appDisplayValue = 'v$_version';

    final serverLabel =
        settings.serverName ?? context.l10n.settingsServerVersionFallbackLabel;
    final serverVersion = settings.serverVersion;
    final serverDisplayValue = serverVersion ??
        (settings.connectionStatus == ServerConnectionStatus.unknown
            ? context.l10n.settingsBadgeChecking
            : context.l10n.settingsServerVersionUnavailable);
    final serverValueStyle =
        serverVersion != null ? activeVersionStyle : placeholderVersionStyle;

    return Card(
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScaler = MediaQuery.textScalerOf(context);
            final maxWidth = constraints.maxWidth;

            const titleStyle = TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            );
            final titleWidth = _measureTextWidth(
              context,
              context.l10n.settingsCurrentVersionTitle,
              titleStyle,
              textScaler,
            );
            final copyBtnWidth = (_measureTextWidth(
                      context,
                      context.l10n.settingsCopyInfoButton,
                      Theme.of(context).textTheme.labelLarge,
                      textScaler,
                    ) +
                    52.0)
                .clamp(84.0, double.infinity);

            final headerFitsSingleLine =
                (18.0 + 8.0 + titleWidth + 8.0 + copyBtnWidth) <= maxWidth;

            final copyInfoButton = _buildCopyInfoButton(
              context,
              settings: settings,
              appEnvironment: appEnvironment,
            );

            const boxChromeWidth = 26.0;
            const labelFieldGap = 12.0;

            final appLabelWidth = _measureTextWidth(
              context,
              appLabel,
              labelStyle,
              textScaler,
            );
            final appValueWidth = _measureTextWidth(
              context,
              appDisplayValue,
              activeVersionStyle,
              textScaler,
            );
            final appMinBoxWidth = boxChromeWidth + appValueWidth;

            final serverLabelWidth = _measureTextWidth(
              context,
              serverLabel,
              labelStyle,
              textScaler,
            );
            final serverValueWidth = _measureTextWidth(
              context,
              serverDisplayValue,
              serverValueStyle,
              textScaler,
            );
            final serverMinBoxWidth = boxChromeWidth + serverValueWidth;

            final candidateAlignedLabelWidth =
                math.max(appLabelWidth, serverLabelWidth);
            final bothAlignSideBySide =
                candidateAlignedLabelWidth + labelFieldGap + appMinBoxWidth <=
                    maxWidth &&
                candidateAlignedLabelWidth +
                        labelFieldGap +
                        serverMinBoxWidth <=
                    maxWidth;

            final alignedWidth =
                bothAlignSideBySide ? candidateAlignedLabelWidth : null;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (headerFitsSingleLine)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.settingsCurrentVersionTitle,
                          style: titleStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      copyInfoButton,
                    ],
                  )
                else ...[
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.settingsCurrentVersionTitle,
                          style: titleStyle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  copyInfoButton,
                ],
                const SizedBox(height: 4),
                Text(
                  context.l10n.settingsCurrentVersionDescription,
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                _buildVersionEntry(
                  context,
                  isDark: isDark,
                  maxWidth: maxWidth,
                  labelWidth: appLabelWidth,
                  alignedLabelWidth: alignedWidth,
                  minBoxWidth: appMinBoxWidth,
                  label: appLabel,
                  labelStyle: labelStyle,
                  displayValue: appDisplayValue,
                  valueStyle: activeVersionStyle,
                ),
                const SizedBox(height: 10),
                _buildVersionEntry(
                  context,
                  isDark: isDark,
                  maxWidth: maxWidth,
                  labelWidth: serverLabelWidth,
                  alignedLabelWidth: alignedWidth,
                  minBoxWidth: serverMinBoxWidth,
                  label: serverLabel,
                  labelStyle: labelStyle,
                  displayValue: serverDisplayValue,
                  valueStyle: serverValueStyle,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

