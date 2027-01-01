import 'package:flutter/foundation.dart' show TargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/sku_utils.dart';
import '../../settings/state/sync_settings_controller.dart';

Widget _buildAcceptableUseDialog(
  BuildContext dialogContext, {
  required List<Widget> actions,
}) {
  final colorScheme = Theme.of(dialogContext).colorScheme;
  return AlertDialog(
    key: const ValueKey('acceptable_use_agreement_dialog'),
    title: Row(
      children: [
        ExcludeSemantics(
          child: Icon(
            Icons.gavel_outlined,
            color: colorScheme.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            dialogContext.l10n.acceptableUseTitle,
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
            dialogContext.l10n.acceptableUseIntro,
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          Text(
            dialogContext.l10n.acceptableUsePolicy,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            dialogContext.l10n.acceptableUseControls,
            style: TextStyle(
              fontSize: 13.5,
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            dialogContext.l10n.acceptableUseEnforcement,
            style: TextStyle(
              fontSize: 13.5,
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
    actions: actions,
  );
}

/// Displays RoboRef's Acceptable Use Agreement in read-only/closeable mode
/// (e.g., from Settings → About RoboRef).
Future<void> showAcceptableUseAgreementDialog(BuildContext context) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _buildAcceptableUseDialog(
      dialogContext,
      actions: [
        TextButton(
          key: const ValueKey('acceptable_use_close_button'),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(dialogContext.l10n.commonClose),
        ),
      ],
    ),
  );
}

/// Prompts the user to agree to RoboRef's Acceptable Use Agreement before
/// creating or joining a shared event session when running on native iOS
/// (or when Debug Mode "Emulate iOS" is enabled in local/test deployments).
///
/// On non-iOS platforms (Android, Web, Desktop) without iOS emulation, returns
/// `true` immediately with zero additional friction.
Future<bool> ensureAcceptableUseAgreed(
  BuildContext context,
  WidgetRef ref, {
  bool? overrideIsWeb,
  TargetPlatform? overrideTargetPlatform,
  AppEnvironment? overrideEnvironment,
}) async {
  final settings = ref.read(syncSettingsProvider);
  final env = overrideEnvironment ??
      ref.read(syncSettingsEnvironmentProvider) ??
      getAppEnvironment();
  final effectiveEnv = resolveEffectiveAppEnvironment(
    environment: env,
    emulateLive: settings.emulateLiveEnabled,
  );
  final isIos = AppRouter.isEffectiveIosPlatform(
    isWeb: overrideIsWeb ?? kIsWeb,
    targetPlatform: overrideTargetPlatform,
    emulateIos: settings.emulateIosEnabled,
    environment: effectiveEnv,
  );
  if (!isIos || settings.ugcTermsAccepted) {
    return true;
  }

  if (!context.mounted) return false;
  final agreed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _buildAcceptableUseDialog(
      dialogContext,
      actions: [
        TextButton(
          key: const ValueKey('acceptable_use_cancel_button'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(dialogContext.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('acceptable_use_agree_button'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(dialogContext.l10n.acceptableUseAgreeButton),
        ),
      ],
    ),
  );

  if (agreed == true) {
    ref.read(syncSettingsProvider.notifier).setUgcTermsAccepted(true);
    return true;
  }
  return false;
}
