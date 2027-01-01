import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/qr_image_view.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/sku_utils.dart';
import '../../../core/widgets/roboref_app_bar.dart';
import '../../settings/state/sync_settings_controller.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key});

  static String shareUrlForEnvironment(AppEnvironment env) {
    if (env == AppEnvironment.test) {
      return 'https://test.roboref.app';
    }
    return 'https://roboref.app';
  }

  String get shareUrl => shareUrlForEnvironment(getAppEnvironment());

  @override
  Widget build(BuildContext context) {
    final hasProviderScope =
        context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
            null;
    if (hasProviderScope) {
      return Consumer(
        builder: (context, ref, _) {
          final env = ref.watch(effectiveAppEnvironmentProvider);
          return _buildContent(context, shareUrlForEnvironment(env));
        },
      );
    }
    return _buildContent(context, shareUrl);
  }

  Widget _buildContent(BuildContext context, String url) {

    return Scaffold(
      appBar: RoboRefAppBar(
        title: Text(
          context.l10n.shareTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // App Logo & Title
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/icons/roboref-512x512.png',
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    children: [
                      const TextSpan(text: 'RoboRef'),
                      TextSpan(
                        text: '.app',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.shareDescription,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5),
                ),
                const SizedBox(height: 28),

                // QR Code Display Card
                Card(
                  color: Colors.white,
                  elevation: 4,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        // Functional QR code linking to app URL
                        Semantics(
                          container: true,
                          image: true,
                          label: context.l10n.qrCodeForUrlSemantics(url),
                          excludeSemantics: true,
                          child: QrImageView(
                            data: url,
                            size: 200,
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.all(8.0),
                            errorCorrectionLevel: QrErrorCorrectLevel.medium,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          url,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // Share Link Actions
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            url,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                          ),
                          ElevatedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: url));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(context.l10n.shareLinkCopied),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: Text(context.l10n.shareCopyLink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
