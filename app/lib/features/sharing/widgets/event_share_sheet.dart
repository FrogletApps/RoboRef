import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/sheet_drag_handle.dart';
import '../../event_selection/state/event_controller.dart';
import '../../incidents/state/referee_name_provider.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../models/share_models.dart';
import '../state/moderation_controller.dart';
import '../state/share_controller.dart';
import 'acceptable_use_dialog.dart';
import 'user_reports_screen.dart';

class EventShareSheet extends ConsumerStatefulWidget {
  final String sku;
  final bool? overrideIsWeb;
  final TargetPlatform? overrideTargetPlatform;

  const EventShareSheet({
    super.key,
    required this.sku,
    this.overrideIsWeb,
    this.overrideTargetPlatform,
  });

  @override
  ConsumerState<EventShareSheet> createState() => _EventShareSheetState();
}

class _EventShareSheetState extends ConsumerState<EventShareSheet> {
  final TextEditingController _joinCodeController = TextEditingController();
  bool _isChecking = false;
  EventShareState? _frozenShareState;
  String? _conflictCodeError;
  String? _inlineNotice;
  Timer? _inlineNoticeTimer;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(shareControllerProvider.notifier).loadEventShareState(widget.sku);
      }
    });
  }

  @override
  void dispose() {
    _inlineNoticeTimer?.cancel();
    _joinCodeController.dispose();
    super.dispose();
  }

  void _showInlineNotice(String message) {
    _inlineNoticeTimer?.cancel();
    setState(() => _inlineNotice = message);
    _inlineNoticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _inlineNotice = null);
      }
    });
  }

  Future<void> _submitJoinCode(
    BuildContext context, {
    bool showEmptyError = false,
  }) async {
    final code = _joinCodeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      if (showEmptyError) {
        setState(() {
          _conflictCodeError = context.l10n.eventShareEnterCodeRequired;
        });
      }
      return;
    }
    if (_conflictCodeError != null) {
      setState(() => _conflictCodeError = null);
    }
    final agreed = await ensureAcceptableUseAgreed(
      context,
      ref,
      overrideIsWeb: widget.overrideIsWeb,
      overrideTargetPlatform: widget.overrideTargetPlatform,
    );
    if (!agreed || !context.mounted) return;
    final success = await ref
        .read(shareControllerProvider.notifier)
        .joinShare(shareId: code, sku: widget.sku);
    if (success && context.mounted) {
      _joinCodeController.clear();
      _showInlineNotice(context.l10n.eventShareJoinedSuccessSnackbar);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveShareState = ref.watch(shareControllerProvider);
    final shareState = _frozenShareState ?? liveShareState;
    final settings = ref.watch(syncSettingsProvider);
    final activeEventAsync = ref.watch(activeEventProvider);
    final event = activeEventAsync.value;
    final eventName = (event != null && event.sku == widget.sku && event.name.isNotEmpty)
        ? event.name
        : widget.sku;
    final skuColor = getSkuColor(widget.sku);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final skuTextColor = getSkuForegroundColor(widget.sku, Theme.of(context).brightness);

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag Handle
          SheetDragHandle(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            color: Colors.grey.withValues(alpha: 0.4),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 4.0, 8.0, 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                              color: skuColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: skuColor.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              widget.sku,
                              style: TextStyle(
                                color: skuTextColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          Text(
                            context.l10n.eventShareTitle,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: context.l10n.commonClose,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Text(
                    eventName,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_inlineNotice != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Container(
                key: const ValueKey('event_share_inline_notice'),
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.inverseSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.onInverseSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _inlineNotice!,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onInverseSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Body Content
          Flexible(
            child: shareState.isLoading
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40.0),
                      child: CircularProgressIndicator(),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16.0),
                    shrinkWrap: true,
                    children: [
                      // Error display
                      if (shareState.errorMessage != null) ...[
                        Semantics(
                          container: true,
                          liveRegion: true,
                          child: Container(
                            key: const ValueKey('event_share_error_banner'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ExcludeSemantics(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.error_outline,
                                      color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    shareState.errorMessage ?? '',
                                    style: TextStyle(
                                      color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Existing Share Conflict Warning Box
                      if (shareState.isConflict && shareState.existingShares.isNotEmpty) ...[
                        _buildConflictCard(context, shareState),
                        const SizedBox(height: 16),
                      ],

                      // Timed-out session warning card above normal Local-Only view
                      if (!shareState.isShared &&
                          shareState.isSessionTimedOut &&
                          !(shareState.isConflict && shareState.existingShares.isNotEmpty)) ...[
                        Semantics(
                          container: true,
                          liveRegion: true,
                          child: Container(
                            key: const ValueKey('event_share_session_timed_out_card'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.red.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ExcludeSemantics(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.error_outline,
                                      color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                                      size: 22,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        context.l10n.eventShareSessionTimedOutTitle,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        context.l10n.eventShareSessionTimedOutMessage,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: isDark ? Colors.red.shade200 : Colors.red.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.close,
                                    size: 18,
                                    color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                                  ),
                                  tooltip: context.l10n.commonClose,
                                  onPressed: () => ref
                                      .read(shareControllerProvider.notifier)
                                      .dismissSessionTimedOutNotice(widget.sku),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // 1. If Local Only:
                      if (!shareState.isShared &&
                          !(shareState.isConflict && shareState.existingShares.isNotEmpty)) ...[
                        _buildLocalOnlyView(context, settings),
                      ],

                      // 2. If Shared Online:
                      if (shareState.isShared) ...[
                        _buildSharedOnlineView(context, shareState, settings, isDark),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// View when event is strictly local-only
  Widget _buildLocalOnlyView(BuildContext context, SyncSettingsState settings) {
    final localName = settings.refereeName.trim().isNotEmpty
        ? settings.refereeName.trim()
        : context.l10n.commonHeadReferee;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Join an existing share
        Text(
          context.l10n.eventShareJoinExistingHeader,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _joinCodeController,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: context.l10n.eventShareEnterCodeLabel,
                  hintText: context.l10n.eventShareEnterCodeHint,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: const Icon(Icons.pin),
                ),
                onSubmitted: (_) => _submitJoinCode(context),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
              onPressed: () => _submitJoinCode(context),
              child: Text(context.l10n.eventShareJoinButton),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Divider(height: 1),
        const SizedBox(height: 16),

        // Start a new share
        Text(
          context.l10n.eventShareStartNewHeader,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        // Prominent "Share Event Online" button
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.vividGreen,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: _isChecking
              ? null
              : () async {
                  final agreed = await ensureAcceptableUseAgreed(
                    context,
                    ref,
                    overrideIsWeb: widget.overrideIsWeb,
                    overrideTargetPlatform: widget.overrideTargetPlatform,
                  );
                  if (!agreed || !mounted) return;
                  setState(() {
                    _isChecking = true;
                    _conflictCodeError = null;
                  });
                  await ref.read(shareControllerProvider.notifier).createShare(widget.sku);
                  if (mounted) setState(() => _isChecking = false);
                },
          icon: _isChecking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.share, size: 20),
          label: Text(
            _isChecking
                ? context.l10n.eventShareCheckingServerButton
                : context.l10n.commonShareEventOnline,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 20),

        // Current Referee Name Card (allow changing own name before sharing/joining)
        Card(
          margin: EdgeInsets.zero,
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                Icons.person,
                size: 16,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            title: Text(
              context.l10n.eventShareYourNameLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            subtitle: Text(
              localName,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              tooltip: context.l10n.eventShareRenameSelfTooltip,
              onPressed: () => _showRenameRefereeDialog(
                context,
                targetDeviceId: settings.deviceId,
                currentBaseName: localName,
                currentDisplayName: localName,
                isMe: true,
              ),
            ),
            onTap: () => _showRenameRefereeDialog(
              context,
              targetDeviceId: settings.deviceId,
              currentBaseName: localName,
              currentDisplayName: localName,
              isMe: true,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Local Only Status Card
        Container(
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          context.l10n.eventShareBadgeLocalOnly,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.eventShareLocalOnlyTitle,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.eventShareLocalOnlyDescription,
                style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Warning Card when one or more referees have already shared this event SKU
  Widget _buildConflictCard(BuildContext context, EventShareState shareState) {
    final existingShares = shareState.existingShares;
    final hasMultiple = existingShares.length > 1;
    final firstExisting = existingShares.first;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasMultiple
                      ? context.l10n.eventShareConflictTitleMultiple
                      : context.l10n.eventShareConflictTitle,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hasMultiple
                ? context.l10n.eventShareConflictDescriptionMultiple(
                    widget.sku,
                    existingShares.length,
                  )
                : context.l10n.eventShareConflictDescription(
                    widget.sku,
                    firstExisting.adminRefereeName,
                    firstExisting.participantCount,
                  ),
            style: const TextStyle(fontSize: 13),
          ),
          if (hasMultiple) ...[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < existingShares.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              existingShares[i].adminRefereeName,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            context.l10n.eventShareConflictParticipantCount(
                              existingShares[i].participantCount,
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            hasMultiple
                ? context.l10n.eventShareConflictEnterCodePromptMultiple
                : context.l10n.eventShareConflictEnterCodePrompt(
                    firstExisting.adminRefereeName,
                  ),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _joinCodeController,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: context.l10n.eventShareEnterCodeLabel,
                    hintText: context.l10n.eventShareEnterCodeHint,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                    prefixIcon: const Icon(Icons.pin),
                    errorText: _conflictCodeError,
                  ),
                  onChanged: (_) {
                    if (_conflictCodeError != null) {
                      setState(() => _conflictCodeError = null);
                    }
                  },
                  onSubmitted: (_) => _submitJoinCode(context, showEmptyError: true),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.vividGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                onPressed: () => _submitJoinCode(context, showEmptyError: true),
                child: Text(context.l10n.eventShareJoinButton),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () {
                  if (_conflictCodeError != null) {
                    setState(() => _conflictCodeError = null);
                  }
                  ref.read(shareControllerProvider.notifier).loadEventShareState(widget.sku);
                },
                child: Text(context.l10n.commonCancel),
              ),
              TextButton(
                onPressed: () async {
                  if (_conflictCodeError != null) {
                    setState(() => _conflictCodeError = null);
                  }
                  final agreed = await ensureAcceptableUseAgreed(
                    context,
                    ref,
                    overrideIsWeb: widget.overrideIsWeb,
                    overrideTargetPlatform: widget.overrideTargetPlatform,
                  );
                  if (!agreed || !mounted) return;
                  await ref
                      .read(shareControllerProvider.notifier)
                      .createShare(widget.sku, force: true);
                },
                child: Text(
                  context.l10n.eventShareCreateSeparateAnywayButton,
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.orange.shade300
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// View when event is shared online (either as Admin or Member)
  Widget _buildSharedOnlineView(
    BuildContext context,
    EventShareState shareState,
    SyncSettingsState settings,
    bool isDark,
  ) {
    final isAdmin = shareState.role == ShareRole.admin;
    final serverType = getLocalizedServerTypeDisplayName(context, settings.serverUrl);
    final shareId = shareState.shareId ?? '';
    final joinUrl = buildJoinUrl(
      shareId: shareId,
      sku: widget.sku,
      serverUrl: settings.serverUrl,
    );
    final participants = shareState.effectiveParticipants(
      localDeviceId: settings.deviceId,
      localRefereeName: settings.refereeName,
      fallbackHostName: context.l10n.commonHeadReferee,
    );
    final participantCount = participants.length;
    final otherParticipantCount = participantCount > 1 ? participantCount - 1 : 0;
    final resolution = ref.watch(refereeNameResolutionProvider);
    final totalReportCount = ref.watch(totalReportCountProvider);
    final unreadReportCount = ref.watch(unreadReportCountProvider);
    final activeReportKeys = ref.watch(activeReportKeysProvider);
    final hiddenParticipants = ref.watch(hiddenParticipantsProvider);

    // Build disambiguated display names for the share session participants while
    // respecting participant names reported by the session and keeping numbering
    // consistent with any other referees in the same event.
    final shareBaseNames = <String, String>{};
    final shareOrderHints = <String, int>{...resolution.orderHintByDeviceId};
    for (final id in resolution.activeEventDeviceIds) {
      final known = resolution.baseNamesByDeviceId[id];
      if (known != null && known.isNotEmpty) {
        shareBaseNames[id] = known;
      }
    }
    final sessionAdminId = shareState.adminDeviceId?.trim() ?? '';
    final sessionAdminName = shareState.adminRefereeName?.trim() ?? '';
    if (sessionAdminId.isNotEmpty && sessionAdminName.isNotEmpty) {
      shareBaseNames[sessionAdminId] = sessionAdminName;
    }
    for (final p in participants) {
      final pId = p.deviceId.trim();
      final pName = p.refereeName.trim();
      if (pId.isNotEmpty && pName.isNotEmpty) {
        shareBaseNames[pId] = pName;
      }
      if (pId.isNotEmpty && p.joinedAt > 0) {
        shareOrderHints[pId] = p.joinedAt;
      }
    }
    final participantDisplayNames = disambiguateRefereeNames(
      baseNamesByDeviceId: shareBaseNames,
      orderHintByDeviceId: shareOrderHints,
      adminDeviceId: sessionAdminId.isNotEmpty ? sessionAdminId : resolution.adminDeviceId,
    );
    final adminDisplayName = resolveRefereeName(
      deviceId: shareState.adminDeviceId,
      fallbackName: shareState.adminRefereeName ?? context.l10n.commonHeadReferee,
      refereeNames: participantDisplayNames,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status Badge Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isAdmin
                ? Colors.green.withValues(alpha: 0.1)
                : Colors.blue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isAdmin
                  ? Colors.green.withValues(alpha: 0.3)
                  : Colors.blue.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isAdmin ? Icons.admin_panel_settings : Icons.cloud_done,
                color: isAdmin
                    ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                    : (isDark ? Colors.blue.shade300 : Colors.blue.shade800),
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAdmin
                          ? context.l10n.eventShareSharingStatusAdmin(serverType)
                          : context.l10n.eventShareSharingStatusMember(serverType),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isAdmin
                            ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                            : (isDark ? Colors.blue.shade300 : Colors.blue.shade800),
                      ),
                    ),
                    Text(
                      isAdmin
                          ? context.l10n.eventShareAdminRoleDescription(serverType)
                          : context.l10n.eventShareMemberRoleDescription(
                              adminDisplayName,
                              serverType,
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (isAdmin && totalReportCount > 0) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('event_share_user_reports_button'),
            style: OutlinedButton.styleFrom(
              backgroundColor: unreadReportCount > 0
                  ? Colors.amber.withValues(alpha: isDark ? 0.16 : 0.12)
                  : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
              foregroundColor: unreadReportCount > 0
                  ? (isDark ? Colors.amber.shade200 : const Color(0xFF92400E))
                  : Theme.of(context).colorScheme.onSurface,
              side: BorderSide(
                color: unreadReportCount > 0
                    ? (isDark ? Colors.amber.shade400 : Colors.amber.shade700)
                    : Theme.of(context).colorScheme.outlineVariant,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              ref.read(seenReportsProvider.notifier).markReportsSeen(
                    sku: widget.sku,
                    activeReportKeys: activeReportKeys,
                  );
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const UserReportsScreen(),
                ),
              );
            },
            child: Semantics(
              label: context.l10n.eventShareUserReportsSemantics(totalReportCount),
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    unreadReportCount > 0
                        ? Icons.warning_amber_rounded
                        : Icons.flag_outlined,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.eventShareUserReportsButton,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    key: const ValueKey('event_share_user_reports_count'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: unreadReportCount > 0
                          ? (isDark ? Colors.amber.shade300 : Colors.amber.shade800)
                          : Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$totalReportCount',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: unreadReportCount > 0
                            ? (isDark ? Colors.black : Colors.white)
                            : Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),

        // QR Code & Join Code Card
        Card(
          elevation: 2,
          color: isDark ? const Color(0xFF27272A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Text(
                  context.l10n.eventShareScanToJoinTitle,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Semantics(
                  container: true,
                  image: true,
                  label: context.l10n.qrCodeForUrlSemantics(joinUrl),
                  excludeSemantics: true,
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(8),
                    child: QrImageView(
                      data: joinUrl,
                      version: QrVersions.auto,
                      size: 160,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.eventShareCodeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SelectableText(
                        shareId,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 16),
                        tooltip: context.l10n.eventShareCopyCodeTooltip,
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: shareId));
                          _showInlineNotice(context.l10n.eventShareCodeCopiedSnackbar);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: joinUrl));
                    _showInlineNotice(context.l10n.eventShareJoinLinkCopiedSnackbar);
                  },
                  icon: const Icon(Icons.link, size: 16),
                  label: Text(context.l10n.eventShareCopyJoinLinkButton),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Connected Participants List
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.l10n.eventShareConnectedRefereesTitle(participantCount),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, size: 18),
              tooltip: context.l10n.eventShareRefreshParticipantsTooltip,
              onPressed: () => ref.read(shareControllerProvider.notifier).refreshShareStatus(widget.sku),
            ),
          ],
        ),
        const SizedBox(height: 6),

        Card(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: participants.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, idx) {
              final participant = participants[idx];
              final isMe = participant.deviceId == settings.deviceId;
              final isItemAdmin = participant.role == ShareRole.admin;
              final canRename = isMe || isAdmin;
              final isHidden =
                  !isAdmin && !isMe && hiddenParticipants.contains(participant.deviceId.trim());
              final displayName = resolveRefereeName(
                deviceId: participant.deviceId,
                fallbackName: participant.refereeName,
                refereeNames: participantDisplayNames,
              );
              final shownName = isHidden
                  ? context.l10n.eventShareHiddenParticipantLabel
                  : displayName;
              final currentBaseName = isMe && settings.refereeName.trim().isNotEmpty
                  ? settings.refereeName.trim()
                  : participant.refereeName.trim();

              return ListTile(
                dense: true,
                onTap: isHidden
                    ? null
                    : () => isMe
                        ? _showRenameRefereeDialog(
                            context,
                            targetDeviceId: participant.deviceId,
                            currentBaseName: currentBaseName,
                            currentDisplayName: displayName,
                            isMe: true,
                          )
                        : _showRefereePreviousNamesDialog(context, participant, displayName),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isHidden
                      ? Theme.of(context).colorScheme.surfaceContainerHighest
                      : (isItemAdmin ? Colors.green.shade700 : Colors.blue.shade700),
                  child: Icon(
                    isHidden
                        ? Icons.visibility_off_outlined
                        : (isItemAdmin ? Icons.shield : Icons.person),
                    size: 16,
                    color: isHidden
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : Colors.white,
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        shownName,
                        style: TextStyle(
                          fontWeight: isMe ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13.5,
                          color: isHidden
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : null,
                          fontStyle: isHidden ? FontStyle.italic : FontStyle.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.l10n.eventShareBadgeYou,
                          style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (isItemAdmin) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.l10n.eventShareBadgeAdmin,
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? Colors.green.shade300 : Colors.green.shade800,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                    if (isHidden) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.l10n.eventShareBadgeHidden,
                          style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canRename)
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: isMe
                            ? context.l10n.eventShareRenameSelfTooltip
                            : context.l10n.eventShareRenameParticipantTooltip(displayName),
                        onPressed: () => _showRenameRefereeDialog(
                          context,
                          targetDeviceId: participant.deviceId,
                          currentBaseName: currentBaseName,
                          currentDisplayName: displayName,
                          isMe: isMe,
                        ),
                      ),
                    if (!isHidden)
                      IconButton(
                        icon: const Icon(Icons.info_outline, size: 18),
                        tooltip: context.l10n.eventSharePreviousNamesForTooltip(displayName),
                        onPressed: () => _showRefereePreviousNamesDialog(context, participant, displayName),
                      ),
                    if (isAdmin && !isMe)
                      IconButton(
                        icon: const Icon(Icons.person_remove_outlined, size: 18, color: Colors.redAccent),
                        tooltip: context.l10n.eventShareRemoveParticipantTooltip(displayName),
                        onPressed: () => _confirmRemoveParticipant(context, participant, displayName),
                      ),
                    if (!isAdmin && !isMe)
                      IconButton(
                        key: ValueKey('event_share_hide_participant_${participant.deviceId}'),
                        icon: Icon(
                          isHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 18,
                          color: isHidden
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        tooltip: isHidden
                            ? context.l10n.eventShareUnhideParticipantTooltip(shownName)
                            : context.l10n.eventShareHideParticipantTooltip(displayName),
                        onPressed: () => isHidden
                            ? _unhideParticipant(context, participant, displayName)
                            : _confirmHideParticipant(context, participant, displayName),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),

        // Leave / Close Share Button
        if (isAdmin) ...[
          // Admin leave button (prevented if other participants exist)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.red.shade300 : Colors.red.shade800,
              side: BorderSide(color: isDark ? Colors.red.shade300 : Colors.red.shade800),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => _handleAdminLeave(context, otherParticipantCount),
            icon: const Icon(Icons.delete_forever, size: 20),
            label: Text(context.l10n.eventShareCloseAndDeleteButton),
          ),
          if (otherParticipantCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              context.l10n.eventShareAdminCannotLeaveNote,
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.orange.shade300 : const Color(0xFFB45309),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ] else ...[
          // Member leave button
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.red.shade300 : Colors.red.shade800,
              side: BorderSide(color: isDark ? Colors.red.shade300 : Colors.red.shade800),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => _confirmMemberLeave(context),
            icon: const Icon(Icons.exit_to_app, size: 20),
            label: Text(context.l10n.eventShareLeaveSharedEventButton),
          ),
        ],
      ],
    );
  }

  Future<void> _showRenameRefereeDialog(
    BuildContext context, {
    required String targetDeviceId,
    required String currentBaseName,
    required String currentDisplayName,
    required bool isMe,
  }) async {
    final updatedName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _RenameRefereeDialog(
        currentBaseName: currentBaseName,
        currentDisplayName: currentDisplayName,
        isMe: isMe,
        onSave: (newName) => ref.read(shareControllerProvider.notifier).renameParticipant(
              sku: widget.sku,
              targetDeviceId: targetDeviceId,
              newName: newName,
            ),
      ),
    );

    if (updatedName != null && context.mounted) {
      _showInlineNotice(
        isMe
            ? context.l10n.eventShareNameUpdatedSnackbar(updatedName)
            : context.l10n.eventShareParticipantRenamedSnackbar(
                currentDisplayName,
                updatedName,
              ),
      );
    }
  }

  void _confirmHideParticipant(
    BuildContext context,
    ShareParticipantModel participant,
    String displayName,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.eventShareHideParticipantTitle(displayName)),
        content: Text(ctx.l10n.eventShareHideParticipantConfirm(displayName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('event_share_hide_confirm_button'),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(hiddenParticipantsProvider.notifier).hideParticipant(
                    sku: widget.sku,
                    deviceId: participant.deviceId,
                  );
              if (mounted) {
                _showInlineNotice(
                  this.context.l10n.eventShareParticipantHiddenSnackbar(displayName),
                );
              }
            },
            child: Text(ctx.l10n.eventShareHideButton),
          ),
        ],
      ),
    );
  }

  Future<void> _unhideParticipant(
    BuildContext context,
    ShareParticipantModel participant,
    String displayName,
  ) async {
    await ref.read(hiddenParticipantsProvider.notifier).unhideParticipant(
          sku: widget.sku,
          deviceId: participant.deviceId,
        );
    if (mounted) {
      _showInlineNotice(
        this.context.l10n.eventShareParticipantUnhiddenSnackbar(displayName),
      );
    }
  }

  void _confirmRemoveParticipant(
    BuildContext context,
    ShareParticipantModel participant,
    String displayName,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.eventShareRemoveParticipantTitle(displayName)),
        content: Text(
          ctx.l10n.eventShareRemoveParticipantConfirm(displayName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.l10n.commonCancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref
                  .read(shareControllerProvider.notifier)
                  .removeParticipant(sku: widget.sku, targetDeviceId: participant.deviceId);
            },
            child: Text(ctx.l10n.commonRemove),
          ),
        ],
      ),
    );
  }

  void _handleAdminLeave(BuildContext context, int otherParticipantCount) {
    if (otherParticipantCount > 0) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.block, color: Colors.red),
              const SizedBox(width: 8),
              Text(ctx.l10n.eventShareCannotLeaveTitle),
            ],
          ),
          content: Text(
            ctx.l10n.eventShareCannotLeaveContent(otherParticipantCount),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(ctx.l10n.commonOk),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) {
        var isSubmitting = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isSubmitting,
            child: AlertDialog(
              title: Text(dialogContext.l10n.eventShareCloseDeleteTitle),
              content: Text(
                dialogContext.l10n.eventShareCloseDeleteContent,
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.l10n.commonCancel),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final snackbarMessage = context.l10n.eventShareClosedDeletedSnackbar;
                          setDialogState(() => isSubmitting = true);
                          setState(() => _frozenShareState = ref.read(shareControllerProvider));
                          final result = await ref.read(shareControllerProvider.notifier).leaveShare(widget.sku);
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                          if (result.success) {
                            if (context.mounted && Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                            messenger.showSnackBar(
                              SnackBar(content: Text(snackbarMessage)),
                            );
                          } else if (mounted) {
                            setState(() => _frozenShareState = null);
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(dialogContext.l10n.eventShareCloseDeleteConfirmButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _confirmMemberLeave(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        var isSubmitting = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => PopScope(
            canPop: !isSubmitting,
            child: AlertDialog(
              title: Text(dialogContext.l10n.eventShareLeaveEventTitle),
              content: Text(
                dialogContext.l10n.eventShareLeaveEventContent,
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.l10n.commonCancel),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final snackbarMessage = context.l10n.eventShareLeftEventSnackbar;
                          setDialogState(() => isSubmitting = true);
                          setState(() => _frozenShareState = ref.read(shareControllerProvider));
                          final result = await ref.read(shareControllerProvider.notifier).leaveShare(widget.sku);
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                          if (result.success) {
                            if (context.mounted && Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                            messenger.showSnackBar(
                              SnackBar(content: Text(snackbarMessage)),
                            );
                          } else if (mounted) {
                            setState(() => _frozenShareState = null);
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(dialogContext.l10n.eventShareLeaveEventConfirmButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showRefereePreviousNamesDialog(
    BuildContext context,
    ShareParticipantModel participant,
    String displayName,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.history, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dialogContext.l10n.eventShareNameHistoryDialogTitle,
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
                  dialogContext.l10n.eventShareCurrentNameLabel(displayName),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Text(
                  dialogContext.l10n.eventSharePreviousNamesLabel,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (participant.previousNames.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            dialogContext.l10n.eventShareNoPreviousNamesForReferee,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final name in participant.previousNames) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 16,
                            color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
}

class _RenameRefereeDialog extends StatefulWidget {
  final String currentBaseName;
  final String currentDisplayName;
  final bool isMe;
  final Future<bool> Function(String newName) onSave;

  const _RenameRefereeDialog({
    required this.currentBaseName,
    required this.currentDisplayName,
    required this.isMe,
    required this.onSave,
  });

  @override
  State<_RenameRefereeDialog> createState() => _RenameRefereeDialogState();
}

class _RenameRefereeDialogState extends State<_RenameRefereeDialog> {
  late final TextEditingController _controller;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentBaseName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    if (_isSaving) return false;
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty && trimmed != widget.currentBaseName.trim();
  }

  Future<void> _submit() async {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty || trimmed == widget.currentBaseName.trim() || _isSaving) {
      return;
    }
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final success = await widget.onSave(trimmed);
    if (!mounted) return;

    if (success) {
      Navigator.of(context).pop(trimmed);
    } else {
      setState(() {
        _isSaving = false;
        _errorText = context.l10n.errorFailedToRenameParticipant;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isMe
            ? context.l10n.eventShareRenameSelfTitle
            : context.l10n.eventShareRenameParticipantTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.isMe) ...[
            Text(
              context.l10n.eventShareRenamingParticipantSubtitle(
                widget.currentDisplayName,
              ),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !_isSaving,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: context.l10n.settingsRefereeNameLabel,
              hintText: context.l10n.settingsRefereeNameHint,
              border: const OutlineInputBorder(),
              isDense: true,
              errorText: _errorText,
            ),
            onChanged: (_) {
              setState(() {
                if (_errorText != null) _errorText = null;
              });
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _canSubmit ? _submit : null,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}
