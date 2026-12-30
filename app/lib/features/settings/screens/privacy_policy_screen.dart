import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/external_url_launcher.dart';
import '../../../core/widgets/responsive_content_container.dart';
import '../../../core/widgets/roboref_app_bar.dart';

/// Screen displaying the RoboRef Privacy Policy offline from local assets.
class PrivacyPolicyScreen extends StatefulWidget {
  final String? privacyAssetPath;

  const PrivacyPolicyScreen({
    super.key,
    this.privacyAssetPath,
  });

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  late Future<String> _privacyPolicyFuture;

  @override
  void initState() {
    super.initState();
    final path = widget.privacyAssetPath ?? 'assets/privacy.md';
    _privacyPolicyFuture = loadLocalizedAssetString(path);
  }

  void _reloadPrivacyPolicy() {
    setState(() {
      final path = widget.privacyAssetPath ?? 'assets/privacy.md';
      _privacyPolicyFuture = loadLocalizedAssetString(
        path,
        locale: Localizations.maybeLocaleOf(context),
      );
    });
  }

  Future<void> _openWebPolicy(BuildContext context) async {
    const urlStr = 'https://roboref.app/privacy';
    final uri = Uri.parse(urlStr);
    try {
      final launched = await launchExternalUrl(uri);
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.privacyCouldNotOpenBrowser),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.privacyCouldNotOpenLink),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _openMarkdownLink(BuildContext context, String? href) async {
    final trimmed = href?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'mailto' && scheme != 'https' && scheme != 'http') return;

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.commonLinkCopiedToClipboard(copyValue)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: RoboRefAppBar(
        title: Text(
          context.l10n.privacyTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!kIsWeb)
            IconButton(
              icon: const Icon(Icons.open_in_browser_rounded),
              tooltip: context.l10n.privacyOpenInBrowserTooltip,
              onPressed: () => _openWebPolicy(context),
            ),
        ],
      ),
      body: FutureBuilder<String>(
        future: _privacyPolicyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: ResponsiveContentContainer(
                maxWidth: ResponsiveMaxWidths.prose,
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.privacyUnableToLoad,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _reloadPrivacyPolicy,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(context.l10n.commonRetry),
                    ),
                  ],
                ),
              ),
            );
          }

          final content = snapshot.data ?? '';

          return LayoutBuilder(
            builder: (context, constraints) => Scrollbar(
              child: ListView(
                padding: ResponsiveContentContainer.listPadding(
                  constraints.maxWidth,
                  maxContentWidth: ResponsiveMaxWidths.prose,
                  basePadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
                ),
                children: [
                // Markdown body
                SelectionArea(
                  child: MarkdownBody(
                    data: content,
                    styleSheet: MarkdownStyleSheet(
                      h1: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                        height: 1.3,
                      ),
                      h2: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                        height: 1.3,
                      ),
                      h3: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                        height: 1.3,
                      ),
                      p: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: isDark ? const Color(0xFFD1D5DB) : const Color(0xFF374151),
                      ),
                      listBullet: TextStyle(
                        fontSize: 13.5,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                      strong: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      code: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: theme.colorScheme.primary,
                        backgroundColor: isDark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
                      ),
                      codeblockDecoration: BoxDecoration(
                        color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? const Color(0xFF3F3F46) : const Color(0xFFE4E4E7),
                        ),
                      ),
                      horizontalRuleDecoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: isDark ? const Color(0xFF374151) : const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                      ),
                      a: TextStyle(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: theme.colorScheme.primary,
                      ),
                    ),
                    onTapLink: (text, href, title) => _openMarkdownLink(context, href),
                  ),
                ),
                const SizedBox(height: 32),

                // Footer with web link (mobile/desktop app only)
                if (!kIsWeb) ...[
                  const SizedBox(height: 32),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => _openWebPolicy(context),
                      icon: const Icon(Icons.public, size: 16),
                      label: Text(context.l10n.privacyViewOnWebButton),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
          );
        },
      ),
    );
  }
}
