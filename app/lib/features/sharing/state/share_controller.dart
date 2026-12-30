import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../incidents/state/incident_controller.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';
import '../../../database/app_database.dart';
import '../models/share_models.dart';
import '../services/share_client.dart';
import 'moderation_controller.dart';

class EventShareState {
  static const Object _unset = Object();

  final String sku;
  final bool isShared;
  final String? shareId;
  final ShareRole? role;
  final String? sessionToken;
  final String? adminToken;
  final String? adminRefereeName;
  final String? adminDeviceId;
  final int? escalateToDqThreshold;
  final List<ShareParticipantModel> participants;
  final bool isLoading;
  final String? errorMessage;
  final bool isConflict;
  final String? conflictMessage;
  final List<ActiveShareSummary> existingShares;
  final bool isSessionTimedOut;

  const EventShareState({
    required this.sku,
    this.isShared = false,
    this.shareId,
    this.role,
    this.sessionToken,
    this.adminToken,
    this.adminRefereeName,
    this.adminDeviceId,
    this.escalateToDqThreshold,
    this.participants = const [],
    this.isLoading = false,
    this.errorMessage,
    this.isConflict = false,
    this.conflictMessage,
    this.existingShares = const [],
    this.isSessionTimedOut = false,
  });

  String? get effectiveSessionToken {
    final primary = sessionToken?.trim();
    if (primary != null && primary.isNotEmpty) return primary;
    final fallback = adminToken?.trim();
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return null;
  }

  String? get effectiveAdminToken {
    final primary = adminToken?.trim();
    if (primary != null && primary.isNotEmpty) return primary;
    final fallback = sessionToken?.trim();
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return null;
  }

  List<ShareParticipantModel> effectiveParticipants({
    String? localDeviceId,
    String? localRefereeName,
    String fallbackHostName = 'Head Referee',
  }) {
    if (!isShared) return const [];

    final result = List<ShareParticipantModel>.from(participants);
    final trimmedLocalId = localDeviceId?.trim() ?? '';
    final trimmedLocalName = localRefereeName?.trim() ?? '';
    final trimmedAdminId = adminDeviceId?.trim() ?? '';
    final trimmedAdminName = adminRefereeName?.trim() ?? '';

    final effectiveHostId = trimmedAdminId.isNotEmpty
        ? trimmedAdminId
        : (role == ShareRole.admin ? trimmedLocalId : '');
    final effectiveHostName = trimmedAdminName.isNotEmpty
        ? trimmedAdminName
        : (role == ShareRole.admin && trimmedLocalName.isNotEmpty
            ? trimmedLocalName
            : fallbackHostName);

    final hasHostInList = result.any(
      (p) =>
          (effectiveHostId.isNotEmpty && p.deviceId.trim() == effectiveHostId) ||
          p.role == ShareRole.admin,
    );
    if (!hasHostInList &&
        (effectiveHostId.isNotEmpty ||
            role == ShareRole.admin ||
            trimmedAdminName.isNotEmpty)) {
      result.insert(
        0,
        ShareParticipantModel(
          deviceId: effectiveHostId,
          refereeName: effectiveHostName,
          role: ShareRole.admin,
          joinedAt: 0,
        ),
      );
    }

    if (role == ShareRole.member &&
        participants.isEmpty &&
        trimmedLocalId.isNotEmpty &&
        !result.any((p) => p.deviceId.trim() == trimmedLocalId)) {
      result.add(
        ShareParticipantModel(
          deviceId: trimmedLocalId,
          refereeName:
              trimmedLocalName.isNotEmpty ? trimmedLocalName : fallbackHostName,
          role: ShareRole.member,
          joinedAt: 0,
        ),
      );
    }

    return result;
  }

  EventShareState copyWith({
    String? sku,
    bool? isShared,
    String? shareId,
    ShareRole? role,
    Object? sessionToken = _unset,
    Object? adminToken = _unset,
    String? adminRefereeName,
    String? adminDeviceId,
    Object? escalateToDqThreshold = _unset,
    List<ShareParticipantModel>? participants,
    bool? isLoading,
    String? errorMessage,
    bool? isConflict,
    String? conflictMessage,
    List<ActiveShareSummary>? existingShares,
    bool? isSessionTimedOut,
  }) {
    return EventShareState(
      sku: sku ?? this.sku,
      isShared: isShared ?? this.isShared,
      shareId: shareId ?? this.shareId,
      role: role ?? this.role,
      sessionToken: identical(sessionToken, _unset)
          ? this.sessionToken
          : sessionToken as String?,
      adminToken: identical(adminToken, _unset)
          ? this.adminToken
          : adminToken as String?,
      adminRefereeName: adminRefereeName ?? this.adminRefereeName,
      adminDeviceId: adminDeviceId ?? this.adminDeviceId,
      escalateToDqThreshold: identical(escalateToDqThreshold, _unset)
          ? this.escalateToDqThreshold
          : escalateToDqThreshold as int?,
      participants: participants ?? this.participants,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      isConflict: isConflict ?? this.isConflict,
      conflictMessage: conflictMessage ?? this.conflictMessage,
      existingShares: existingShares ?? this.existingShares,
      isSessionTimedOut: isSessionTimedOut ?? this.isSessionTimedOut,
    );
  }
}

class ShareController extends Notifier<EventShareState> {
  AppDatabase get _db => ref.read(databaseProvider);
  SyncSettingsState get _settings => ref.read(syncSettingsProvider);

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  static String _sessionTimedOutPrefKey(String sku) =>
      'share_session_expired_${sku.trim().toUpperCase()}';

  bool _readSessionTimedOut(String sku) {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return false;
    return _prefs?.getBool(_sessionTimedOutPrefKey(cleanSku)) ?? false;
  }

  Future<void> _setSessionTimedOut(String sku, bool value) async {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return;
    final prefs = _prefs;
    if (prefs == null) return;
    final key = _sessionTimedOutPrefKey(cleanSku);
    if (value) {
      await prefs.setBool(key, true);
    } else {
      await prefs.remove(key);
    }
  }

  /// Clear the persisted session-timed-out notice for an event SKU.
  Future<void> dismissSessionTimedOutNotice(String sku) async {
    await _setSessionTimedOut(sku, false);
    if (!ref.mounted) return;
    if (state.sku.trim().toUpperCase() == sku.trim().toUpperCase()) {
      state = state.copyWith(isSessionTimedOut: false);
    }
  }

  ShareClient get _client => _clientForSku(state.sku);

  ShareClient _clientForSku(String sku) {
    final cleanSku = sku.trim().toUpperCase();
    final currentSku = _settings.currentSku.trim().toUpperCase();
    final serverUrl = (cleanSku.isEmpty || cleanSku == currentSku)
        ? _settings.serverUrl
        : ref.read(syncSettingsProvider.notifier).getServerUrlForSku(cleanSku);
    return ShareClient(
      baseUrl: serverUrl,
      httpClient: ref.read(syncSettingsHttpClientProvider),
    );
  }

  String get _effectiveRefereeName {
    final trimmed = _settings.refereeName.trim();
    return trimmed.isNotEmpty ? trimmed : lookupL10n().commonHeadReferee;
  }

  Timer? _nameDebounceTimer;
  String? _lastCommittedName;
  bool _hasUnsyncedNameChange = false;
  bool _hasUnsyncedThresholdChange = false;
  String? _pendingThresholdSku;
  int? _pendingThresholdValue;

  Future<void> _persistSessionRefereeNames(
    ShareSessionModel session, {
    bool skipLocalDevice = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final localId = _settings.deviceId.trim();
    final observations = <RefereeNameObservation>[];

    final adminId = session.adminDeviceId.trim();
    final adminName = session.adminRefereeName.trim();
    if (adminId.isNotEmpty &&
        adminName.isNotEmpty &&
        (!skipLocalDevice || adminId != localId)) {
      observations.add((
        deviceId: adminId,
        refereeName: adminName,
        updatedAt: now,
        isAuthoritative: true,
        joinedAt: session.createdAt > 0 ? session.createdAt : null,
      ));
    }

    for (final participant in session.participants) {
      final pId = participant.deviceId.trim();
      final pName = participant.refereeName.trim();
      if (pId.isNotEmpty &&
          pName.isNotEmpty &&
          (!skipLocalDevice || pId != localId)) {
        observations.add((
          deviceId: pId,
          refereeName: pName,
          updatedAt: now,
          isAuthoritative: true,
          joinedAt: participant.joinedAt > 0 ? participant.joinedAt : null,
        ));
      }
    }

    if (observations.isNotEmpty) {
      try {
        await _db.upsertRefereeNames(observations);
      } catch (_) {}
    }
  }

  @override
  EventShareState build() {
    ref.onDispose(() {
      _nameDebounceTimer?.cancel();
    });
    _lastCommittedName = ref.read(syncSettingsProvider).refereeName.trim();

    ref.listen<SyncSettingsState>(syncSettingsProvider, (previous, next) {
      if (previous?.currentSku != next.currentSku) {
        loadEventShareState(next.currentSku);
      }
      if (previous != null &&
          previous.refereeName.trim() != next.refereeName.trim() &&
          next.refereeName.trim().isNotEmpty) {
        _onRefereeNameChanged(next.refereeName.trim());
      }
    });

    final currentSku = ref.read(syncSettingsProvider).currentSku;
    Future.microtask(() {
      if (ref.mounted) {
        loadEventShareState(currentSku);
      }
    });
    return EventShareState(sku: currentSku);
  }

  void _onRefereeNameChanged(String newName) {
    _nameDebounceTimer?.cancel();
    if (newName == _lastCommittedName) return;
    _nameDebounceTimer = Timer(const Duration(milliseconds: 600), () {
      flushRefereeNameChange();
    });
  }

  void flushRefereeNameChange() {
    _nameDebounceTimer?.cancel();
    final currentName = ref.read(syncSettingsProvider).refereeName.trim();
    if (currentName.isEmpty || currentName == _lastCommittedName) return;
    _lastCommittedName = currentName;
    updateRefereeName(currentName);
  }

  /// Update referee name across all connected events and on the remote sync server
  Future<void> updateRefereeName(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;

    _nameDebounceTimer?.cancel();
    _lastCommittedName = trimmed;

    final deviceId = _settings.deviceId;

    // Persist locally in RefereeNames table immediately (works offline & for unshared events)
    try {
      await _db.upsertRefereeName(
        deviceId: deviceId,
        refereeName: trimmed,
        isAuthoritative: true,
      );
    } catch (_) {}

    // 1. If currently active share, update in local state immediately
    if (state.isShared) {
      final updatedParticipants = state.participants.map((p) {
        if (p.deviceId == deviceId && p.refereeName != trimmed) {
          final previousNames = List<String>.from(p.previousNames);
          if (p.refereeName.isNotEmpty && !previousNames.contains(p.refereeName)) {
            previousNames.add(p.refereeName);
          }
          return ShareParticipantModel(
            deviceId: p.deviceId,
            refereeName: trimmed,
            role: p.role,
            joinedAt: p.joinedAt,
            previousNames: previousNames,
          );
        }
        return p;
      }).toList();

      final newAdminName = state.role == ShareRole.admin ? trimmed : state.adminRefereeName;

      state = state.copyWith(
        participants: updatedParticipants,
        adminRefereeName: newAdminName,
      );

      if (state.role == ShareRole.admin) {
        await _db.updateAdminRefereeName(state.sku, trimmed);
      }
    }

    // 2. Fetch all shared events in local DB and update server & DB
    var anyRemoteFailed = false;
    try {
      final sharedEvents = await _db.getSharedEvents();
      final visitedShareIds = <String>{};

      for (final event in sharedEvents) {
        if (event.shareRole == 'admin') {
          await _db.updateAdminRefereeName(event.sku, trimmed);
        }
        if (event.shareId != null) {
          visitedShareIds.add(event.shareId!);
          final updatedSession = await _clientForSku(event.sku).updateRefereeName(
            deviceId: deviceId,
            refereeName: trimmed,
            shareId: event.shareId,
            sku: event.sku,
            sessionToken: event.shareSessionToken ?? event.shareAdminToken,
          );
          if (updatedSession != null) {
            await _persistSessionRefereeNames(updatedSession);
            if (event.sku == state.sku) {
              state = state.copyWith(
                participants: updatedSession.participants,
                adminRefereeName: updatedSession.adminRefereeName,
              );
            }
          } else {
            anyRemoteFailed = true;
          }
        }
      }

      // Also ensure current active share is updated on server if not in sharedEvents list
      if (state.isShared && state.shareId != null && !visitedShareIds.contains(state.shareId)) {
        final updatedSession = await _client.updateRefereeName(
          deviceId: deviceId,
          refereeName: trimmed,
          shareId: state.shareId,
          sku: state.sku,
          sessionToken: state.effectiveSessionToken,
        );
        if (updatedSession != null) {
          await _persistSessionRefereeNames(updatedSession);
          state = state.copyWith(
            participants: updatedSession.participants,
            adminRefereeName: updatedSession.adminRefereeName,
          );
        } else {
          anyRemoteFailed = true;
        }
      }
    } catch (_) {
      anyRemoteFailed = true;
    }

    _hasUnsyncedNameChange = anyRemoteFailed;
  }

  /// Load persistent share state from local database for an event SKU
  Future<void> loadEventShareState(String sku) async {
    if (!ref.mounted) return;
    final isSameSku =
        state.sku.trim().toUpperCase() == sku.trim().toUpperCase();
    final previousShareId = isSameSku && state.isShared ? state.shareId : null;
    final previousParticipants = isSameSku && state.isShared
        ? state.participants
        : const <ShareParticipantModel>[];

    state = isSameSku
        ? state.copyWith(sku: sku, isLoading: true, errorMessage: null)
        : EventShareState(sku: sku, isLoading: true);

    try {
      final event = await _db.getEventBySku(sku);
      if (!ref.mounted) return;
      if (event != null && event.isShared && event.shareId != null) {
        final role = ShareRole.fromString(event.shareRole);
        final eventAdminDeviceId = event.adminDeviceId?.trim() ?? '';
        final resolvedAdminDeviceId = eventAdminDeviceId.isNotEmpty
            ? eventAdminDeviceId
            : (role == ShareRole.admin ? _settings.deviceId.trim() : null);
        final seededParticipants =
            previousShareId == event.shareId && previousParticipants.isNotEmpty
                ? previousParticipants
                : const <ShareParticipantModel>[];
        final baseState = EventShareState(
          sku: sku,
          isShared: true,
          shareId: event.shareId,
          role: role,
          sessionToken: event.shareSessionToken,
          adminToken: event.shareAdminToken,
          adminRefereeName: event.adminRefereeName,
          adminDeviceId: resolvedAdminDeviceId,
          escalateToDqThreshold: event.escalateToDqThreshold,
          participants: seededParticipants,
          isLoading: false,
          isSessionTimedOut: false,
        );
        state = baseState.copyWith(
          participants: baseState.effectiveParticipants(
            localDeviceId: _settings.deviceId,
            localRefereeName: _settings.refereeName,
            fallbackHostName: lookupL10n().commonHeadReferee,
          ),
        );
        // Refresh live status from server
        refreshShareStatus(sku);
      } else {
        state = EventShareState(
          sku: sku,
          isShared: false,
          isLoading: false,
          isSessionTimedOut: _readSessionTimedOut(sku),
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  /// Check active shares on server for existing share conflict detection
  Future<List<ActiveShareSummary>> checkActiveShares(String sku) async {
    return _clientForSku(sku).checkActiveShares(sku);
  }

  /// Create a new share session for an event
  Future<CreateShareResult> createShare(String sku, {bool force = false}) async {
    if (!ref.mounted) {
      return CreateShareResult(success: false, errorMessage: lookupL10n().errorControllerDisposed);
    }
    state = state.copyWith(sku: sku, isLoading: true, errorMessage: null, isConflict: false);

    try {
      final existingEvent = await _db.getEventBySku(sku);
      final initialThreshold = normalizeEscalateToDqThreshold(
        existingEvent?.escalateToDqThreshold,
        fallback: _settings.defaultEscalateToDqThreshold,
      );
      if (!ref.mounted) {
        return CreateShareResult(success: false, errorMessage: lookupL10n().errorControllerDisposed);
      }
      final result = await _clientForSku(sku).createShareSession(
        sku: sku,
        adminDeviceId: _settings.deviceId,
        adminRefereeName: _effectiveRefereeName,
        force: force,
        escalateToDqThreshold: initialThreshold,
      );
      if (!ref.mounted) return result;

      final session = result.session;
      if (result.success && session != null) {
        final effectiveThreshold = session.escalateToDqThreshold ?? initialThreshold;
        final previousShareId = existingEvent?.shareId?.trim().toUpperCase();
        final newShareId = session.id.trim().toUpperCase();
        if (previousShareId != newShareId) {
          await _db.resetSyncCursorForSku(sku);
        }
        await _db.updateEventShareState(
          sku,
          isShared: true,
          shareId: session.id,
          shareRole: 'admin',
          shareSessionToken: Value(result.sessionToken),
          shareAdminToken: Value(result.adminToken),
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
          escalateToDqThreshold: Value(effectiveThreshold),
        );
        await _persistSessionRefereeNames(session);
        await _setSessionTimedOut(sku, false);
        await ref.read(seenReportsProvider.notifier).clearSeenReports(sku);
        if (!ref.mounted) return result;

        state = EventShareState(
          sku: sku,
          isShared: true,
          shareId: session.id,
          role: ShareRole.admin,
          sessionToken: result.sessionToken,
          adminToken: result.adminToken,
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
          escalateToDqThreshold: effectiveThreshold,
          participants: session.participants,
          isLoading: false,
          isConflict: false,
          isSessionTimedOut: false,
        );

        // Trigger initial full resync to sync server
        ref.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);
      } else if (result.isConflict) {
        state = state.copyWith(
          isLoading: false,
          isConflict: true,
          conflictMessage: result.conflictMessage,
          existingShares: result.existingShares,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: result.errorMessage ?? lookupL10n().errorFailedToCreateShare,
        );
      }

      return result;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e.toString(),
        );
      }
      return CreateShareResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Join an existing share session
  Future<bool> joinShare({
    required String shareId,
    required String sku,
  }) async {
    if (!ref.mounted) return false;
    state = state.copyWith(sku: sku, isLoading: true, errorMessage: null);

    try {
      final joinResult = await _clientForSku(sku).joinShareSessionResult(
        shareId: shareId.trim().toUpperCase(),
        sku: sku,
        deviceId: _settings.deviceId,
        refereeName: _effectiveRefereeName,
      );
      if (!ref.mounted) return false;

      final session = joinResult.session;
      if (session != null) {
        final role = session.adminDeviceId == _settings.deviceId ? ShareRole.admin : ShareRole.member;
        final existingEvent = await _db.getEventBySku(sku);
        final previousShareId = existingEvent?.shareId?.trim().toUpperCase();
        final newShareId = session.id.trim().toUpperCase();
        if (previousShareId != newShareId) {
          await _db.resetSyncCursorForSku(sku);
        }
        await _db.updateEventShareState(
          sku,
          isShared: true,
          shareId: session.id,
          shareRole: role.name,
          shareSessionToken: Value(joinResult.sessionToken),
          shareAdminToken: Value(joinResult.adminToken),
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
          escalateToDqThreshold: session.escalateToDqThreshold != null
              ? Value(session.escalateToDqThreshold)
              : const Value.absent(),
        );
        await _persistSessionRefereeNames(session);
        await _setSessionTimedOut(sku, false);
        if (!ref.mounted) return false;

        state = EventShareState(
          sku: sku,
          isShared: true,
          shareId: session.id,
          role: role,
          sessionToken: joinResult.sessionToken,
          adminToken: joinResult.adminToken,
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
          escalateToDqThreshold:
              session.escalateToDqThreshold ?? existingEvent?.escalateToDqThreshold,
          participants: session.participants,
          isLoading: false,
          isConflict: false,
          isSessionTimedOut: false,
        );

        // Perform full resync with server for the joined session
        ref.read(incidentControllerProvider.notifier).triggerSync(fullResync: true);
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: lookupL10n().errorCouldNotJoinShareSession,
        );
        return false;
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: lookupL10n().errorCouldNotJoinShareSession,
        );
      }
      return false;
    }
  }

  /// Leave the current share session
  Future<LeaveShareResult> leaveShare(String sku) async {
    final shareId = state.shareId;
    if (shareId == null) {
      return LeaveShareResult(success: true);
    }

    state = state.copyWith(isLoading: true, errorMessage: null);

    if (sku.trim().toUpperCase() == _settings.currentSku.trim().toUpperCase()) {
      try {
        await ref
            .read(incidentControllerProvider.notifier)
            .triggerSync(quiet: true)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Best-effort sync before disconnecting; never block leaving if offline or timed out
      }
      if (!ref.mounted) {
        return LeaveShareResult(
          success: false,
          errorMessage: lookupL10n().errorControllerDisposed,
        );
      }
    }

    try {
      final result = await _clientForSku(sku).leaveShareSession(
        shareId: shareId,
        deviceId: _settings.deviceId,
        sessionToken: state.effectiveSessionToken,
      );
      if (!ref.mounted) return result;

      if (result.success) {
        await _db.updateEventShareState(
          sku,
          isShared: false,
          shareId: null,
          shareRole: null,
          adminRefereeName: null,
          adminDeviceId: null,
        );
        await _setSessionTimedOut(sku, false);
        await ref.read(seenReportsProvider.notifier).clearSeenReports(sku);
        if (!ref.mounted) return result;

        state = EventShareState(
          sku: sku,
          isShared: false,
          isLoading: false,
          isSessionTimedOut: false,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: result.errorMessage,
        );
      }

      return result;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e.toString(),
        );
      }
      return LeaveShareResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Admin removes/kicks a participant from the share session
  Future<bool> removeParticipant({
    required String sku,
    required String targetDeviceId,
  }) async {
    final shareId = state.shareId;
    if (shareId == null || state.role != ShareRole.admin) return false;

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final session = await _clientForSku(sku).removeParticipant(
        shareId: shareId,
        adminDeviceId: _settings.deviceId,
        targetDeviceId: targetDeviceId,
        sessionToken: state.effectiveAdminToken,
      );
      if (!ref.mounted) return false;

      if (session != null) {
        await _persistSessionRefereeNames(session);
        if (!ref.mounted) return false;
        state = state.copyWith(
          participants: session.participants,
          isLoading: false,
        );
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: lookupL10n().errorFailedToRemoveParticipant,
        );
        return false;
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e.toString(),
        );
      }
      return false;
    }
  }

  /// Rename a participant in the active share session.
  /// All users can rename themselves; admins can also rename any other participant.
  Future<bool> renameParticipant({
    required String sku,
    required String targetDeviceId,
    required String newName,
  }) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;

    if (targetDeviceId == _settings.deviceId) {
      _nameDebounceTimer?.cancel();
      _lastCommittedName = trimmed;
      ref.read(syncSettingsProvider.notifier).setRefereeName(trimmed);
      await updateRefereeName(trimmed);
      return true;
    }

    final shareId = state.shareId;
    if (shareId == null || !state.isShared || state.role != ShareRole.admin) {
      return false;
    }

    final existing = state.participants
        .where((p) => p.deviceId == targetDeviceId)
        .firstOrNull;
    if (existing != null && existing.refereeName.trim() == trimmed) {
      return true;
    }

    state = state.copyWith(errorMessage: null);

    try {
      final session = await _clientForSku(sku).updateRefereeName(
        deviceId: targetDeviceId,
        refereeName: trimmed,
        shareId: shareId,
        sku: sku,
        adminDeviceId: _settings.deviceId,
        sessionToken: state.effectiveAdminToken,
      );
      if (!ref.mounted) return false;

      if (session != null) {
        final hasPendingLocalEdit =
            _hasUnsyncedNameChange || (_nameDebounceTimer?.isActive ?? false);
        await _persistSessionRefereeNames(
          session,
          skipLocalDevice: hasPendingLocalEdit,
        );
        if (!ref.mounted) return false;

        state = state.copyWith(
          participants: session.participants,
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
        );
        return true;
      } else {
        state = state.copyWith(
          errorMessage: lookupL10n().errorFailedToRenameParticipant,
        );
        return false;
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: e.toString(),
        );
      }
      return false;
    }
  }

  /// Update the Escalate to DQ threshold for an event.
  /// Local events can always be updated; shared events can only be updated by the admin.
  Future<bool> updateEventEscalateToDqThreshold(String sku, int threshold) async {
    final cleanSku = sku.trim().toUpperCase();
    if (cleanSku.isEmpty) return false;
    final normalized = normalizeEscalateToDqThreshold(threshold);

    final event = await _db.getEventBySku(cleanSku);
    if (!ref.mounted) return false;
    final isStateForSku = state.sku.trim().toUpperCase() == cleanSku;
    final isShared = (event?.isShared ?? false) || (isStateForSku && state.isShared);
    final isAdmin = (event?.shareRole == 'admin') ||
        (isStateForSku && state.role == ShareRole.admin);

    if (isShared && !isAdmin) {
      return false;
    }

    await _db.updateEventEscalateToDqThreshold(cleanSku, normalized);
    if (!ref.mounted) return true;

    if (isShared && isAdmin) {
      final shareId = (isStateForSku ? state.shareId : null) ?? event?.shareId;
      if (isStateForSku) {
        state = state.copyWith(escalateToDqThreshold: normalized);
      }
      if (shareId != null && shareId.isNotEmpty) {
        final updatedSession = await _clientForSku(cleanSku).updateShareSettings(
          shareId: shareId,
          adminDeviceId: _settings.deviceId,
          escalateToDqThreshold: normalized,
          sessionToken: (isStateForSku ? state.effectiveAdminToken : null) ??
              event?.shareAdminToken ??
              event?.shareSessionToken,
        );
        if (!ref.mounted) return true;
        if (updatedSession != null) {
          _hasUnsyncedThresholdChange = false;
          _pendingThresholdSku = null;
          _pendingThresholdValue = null;
          final serverThreshold = updatedSession.escalateToDqThreshold;
          if (serverThreshold != null && serverThreshold != normalized) {
            await _db.updateEventEscalateToDqThreshold(cleanSku, serverThreshold);
            if (!ref.mounted) return true;
            if (state.sku.trim().toUpperCase() == cleanSku) {
              state = state.copyWith(escalateToDqThreshold: serverThreshold);
            }
          }
        } else {
          _hasUnsyncedThresholdChange = true;
          _pendingThresholdSku = cleanSku;
          _pendingThresholdValue = normalized;
        }
      }
    } else if (isStateForSku) {
      state = state.copyWith(escalateToDqThreshold: normalized);
    }

    return true;
  }

  /// Refresh share status and participants list for all events currently marked as shared.
  Future<void> refreshAllSharedEventsStatus() async {
    if (!ref.mounted) return;
    try {
      final sharedEvents = await _db.getSharedEvents();
      for (final event in sharedEvents) {
        if (!ref.mounted) return;
        final shareId = event.shareId?.trim();
        if (shareId == null || shareId.isEmpty) continue;
        final statusResult = await _clientForSku(event.sku).getShareStatusResult(
          shareId,
          deviceId: _settings.deviceId,
          sessionToken: event.shareSessionToken ?? event.shareAdminToken,
        );
        if (!ref.mounted) return;
        await _applyShareStatusResult(
          sku: event.sku,
          shareId: shareId,
          statusResult: statusResult,
          isAdmin: ShareRole.fromString(event.shareRole) == ShareRole.admin,
          currentAdminRefereeName: event.adminRefereeName,
          currentEscalateToDqThreshold: event.escalateToDqThreshold,
        );
      }
    } catch (_) {}
  }

  /// Refresh share status and participants list from server
  Future<void> refreshShareStatus(String sku) async {
    if (!ref.mounted) return;
    final cleanSku = sku.trim().toUpperCase();
    final isStateForSku =
        state.sku.trim().toUpperCase() == cleanSku && state.isShared;

    String? shareId = isStateForSku ? state.shareId : null;
    String? sessionToken = isStateForSku ? state.effectiveSessionToken : null;
    var isAdmin = isStateForSku && state.role == ShareRole.admin;
    String? currentAdminRefereeName = isStateForSku ? state.adminRefereeName : null;
    int? currentEscalateToDqThreshold =
        isStateForSku ? state.escalateToDqThreshold : null;

    if (shareId == null || shareId.isEmpty) {
      final event = await _db.getEventBySku(sku);
      if (!ref.mounted) return;
      if (event == null || !event.isShared || event.shareId == null || event.shareId!.isEmpty) {
        return;
      }
      shareId = event.shareId;
      sessionToken = event.shareSessionToken ?? event.shareAdminToken;
      isAdmin = ShareRole.fromString(event.shareRole) == ShareRole.admin;
      currentAdminRefereeName = event.adminRefereeName;
      currentEscalateToDqThreshold = event.escalateToDqThreshold;
    }

    final resolvedShareId = shareId!;
    try {
      final statusResult = await _clientForSku(sku).getShareStatusResult(
        resolvedShareId,
        deviceId: _settings.deviceId,
        sessionToken: sessionToken,
      );
      if (!ref.mounted) return;
      final isStillMatchingState =
          state.sku.trim().toUpperCase() == cleanSku &&
          (!state.isShared || state.shareId != resolvedShareId);
      if (isStillMatchingState) return;

      await _applyShareStatusResult(
        sku: sku,
        shareId: resolvedShareId,
        statusResult: statusResult,
        isAdmin: isAdmin,
        currentAdminRefereeName: currentAdminRefereeName,
        currentEscalateToDqThreshold: currentEscalateToDqThreshold,
      );
    } catch (_) {}
  }

  Future<void> _applyShareStatusResult({
    required String sku,
    required String shareId,
    required ShareStatusResult statusResult,
    required bool isAdmin,
    String? currentAdminRefereeName,
    int? currentEscalateToDqThreshold,
  }) async {
    final cleanSku = sku.trim().toUpperCase();
    final isStateForSku = state.sku.trim().toUpperCase() == cleanSku;

    if (statusResult.isEnded) {
      await _db.updateEventShareState(
        sku,
        isShared: false,
        shareId: null,
        shareRole: null,
        adminRefereeName: null,
        adminDeviceId: null,
      );
      await _setSessionTimedOut(sku, true);
      if (!ref.mounted) return;
      if (state.sku.trim().toUpperCase() != cleanSku) return;

      state = EventShareState(
        sku: sku,
        isShared: false,
        isSessionTimedOut: true,
      );
      return;
    }

    if (statusResult.isRemoved) {
      await _db.updateEventShareState(
        sku,
        isShared: false,
        shareId: null,
        shareRole: null,
        adminRefereeName: null,
        adminDeviceId: null,
      );
      await _setSessionTimedOut(sku, false);
      if (!ref.mounted) return;
      if (state.sku.trim().toUpperCase() != cleanSku) return;

      state = EventShareState(
        sku: sku,
        isShared: false,
        isSessionTimedOut: false,
        errorMessage: lookupL10n().errorRemovedFromSharedSession,
      );
      return;
    }

    final session = statusResult.session;
    if (session != null) {
      final hasPendingLocalEdit =
          _hasUnsyncedNameChange || (_nameDebounceTimer?.isActive ?? false);
      await _persistSessionRefereeNames(
        session,
        skipLocalDevice: hasPendingLocalEdit,
      );
      if (!ref.mounted) return;

      final localDeviceId = _settings.deviceId.trim();
      final isStillMember =
          session.participants.any((p) => p.deviceId.trim() == localDeviceId);

      if (!isStillMember) {
        // Device was removed / kicked by admin
        await _db.updateEventShareState(
          sku,
          isShared: false,
          shareId: null,
          shareRole: null,
          adminRefereeName: null,
          adminDeviceId: null,
        );
        await _setSessionTimedOut(sku, false);
        if (!ref.mounted) return;
        if (state.sku.trim().toUpperCase() != cleanSku) return;

        state = EventShareState(
          sku: sku,
          isShared: false,
          isSessionTimedOut: false,
          errorMessage: lookupL10n().errorRemovedFromSharedSession,
        );
        return;
      }

      if (session.adminRefereeName.trim().isNotEmpty &&
          session.adminRefereeName != currentAdminRefereeName) {
        await _db.updateAdminRefereeName(sku, session.adminRefereeName);
        if (!ref.mounted) return;
      }

      if (_readSessionTimedOut(sku)) {
        await _setSessionTimedOut(sku, false);
        if (!ref.mounted) return;
      }

      if (isStateForSku && state.isShared && state.shareId == shareId) {
        state = state.copyWith(
          participants: session.participants,
          adminRefereeName: session.adminRefereeName,
          adminDeviceId: session.adminDeviceId,
          isSessionTimedOut: false,
        );
      }

      if (isAdmin &&
          _hasUnsyncedThresholdChange &&
          _pendingThresholdSku == cleanSku &&
          _pendingThresholdValue != null) {
        if (session.escalateToDqThreshold == _pendingThresholdValue) {
          _hasUnsyncedThresholdChange = false;
          _pendingThresholdSku = null;
          _pendingThresholdValue = null;
        } else {
          unawaited(updateEventEscalateToDqThreshold(sku, _pendingThresholdValue!));
        }
      } else if (session.escalateToDqThreshold != null) {
        final serverThreshold = session.escalateToDqThreshold!;
        if (serverThreshold != currentEscalateToDqThreshold) {
          await _db.updateEventEscalateToDqThreshold(cleanSku, serverThreshold);
          if (!ref.mounted) return;
          if (state.sku.trim().toUpperCase() == cleanSku &&
              state.isShared &&
              state.shareId == shareId) {
            state = state.copyWith(escalateToDqThreshold: serverThreshold);
          }
        }
      }

      final localParticipant = session.participants
          .where((p) => p.deviceId.trim() == localDeviceId)
          .firstOrNull;
      if (localParticipant != null) {
        final serverLocalName = localParticipant.refereeName.trim();
        if (_hasUnsyncedNameChange) {
          final desiredName = _effectiveRefereeName;
          if (serverLocalName != desiredName) {
            unawaited(updateRefereeName(desiredName));
          } else {
            _hasUnsyncedNameChange = false;
          }
        } else if (!(_nameDebounceTimer?.isActive ?? false) &&
            serverLocalName.isNotEmpty &&
            serverLocalName != _effectiveRefereeName) {
          // Name was updated remotely (e.g. renamed by session admin)
          _lastCommittedName = serverLocalName;
          ref.read(syncSettingsProvider.notifier).setRefereeName(serverLocalName);
        }
      }
    }
  }
}

final shareControllerProvider =
    NotifierProvider<ShareController, EventShareState>(ShareController.new);
