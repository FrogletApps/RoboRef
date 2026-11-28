import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../settings/state/sync_settings_controller.dart';
import '../../sharing/state/share_controller.dart';
import 'incident_controller.dart';

/// Streams the persisted `deviceId -> refereeName` mapping from Drift.
final persistedRefereeNamesProvider =
    StreamProvider.autoDispose<Map<String, String>>((ref) {
  try {
    final db = ref.watch(databaseProvider);
    return db.watchRefereeNameMap().handleError((_) {});
  } catch (_) {
    return Stream.value(const <String, String>{});
  }
});

/// Reactive lookup map from referee UUID (`deviceId`) to the latest known display name.
///
/// Resolution priority (highest wins):
/// 1. Local device's active display name in [syncSettingsProvider]
/// 2. Live share session participants/admin in [shareControllerProvider]
/// 3. Persisted `RefereeNames` table in Drift (offline-first & departed peers)
final refereeNameMapProvider = Provider.autoDispose<Map<String, String>>((ref) {
  final resolved = <String, String>{};

  // 1. Persisted Drift RefereeNames table
  final persisted = ref.watch(persistedRefereeNamesProvider).value;
  if (persisted != null) {
    resolved.addAll(persisted);
  }

  // 2. Live share session participants and admin
  try {
    final shareState = ref.watch(shareControllerProvider);
    final adminId = shareState.adminDeviceId?.trim() ?? '';
    final adminName = shareState.adminRefereeName?.trim() ?? '';
    if (adminId.isNotEmpty && adminName.isNotEmpty) {
      resolved[adminId] = adminName;
    }
    for (final participant in shareState.participants) {
      final pId = participant.deviceId.trim();
      final pName = participant.refereeName.trim();
      if (pId.isNotEmpty && pName.isNotEmpty) {
        resolved[pId] = pName;
      }
    }
  } catch (_) {}

  // 3. Local referee's own active display name (always authoritative for this device)
  try {
    final settings = ref.watch(syncSettingsProvider);
    final localId = settings.deviceId.trim();
    final localName = settings.refereeName.trim();
    if (localId.isNotEmpty && localName.isNotEmpty) {
      resolved[localId] = localName;
    }
  } catch (_) {}

  return resolved;
});

/// Resolves a referee's display name for [deviceId] using [refereeNames],
/// falling back to the stored snapshot [fallbackName] when no mapping exists.
String resolveRefereeName({
  required String? deviceId,
  required String fallbackName,
  required Map<String, String> refereeNames,
}) {
  final cleanId = deviceId?.trim() ?? '';
  if (cleanId.isNotEmpty) {
    final mapped = refereeNames[cleanId]?.trim();
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
  }
  return fallbackName;
}
