import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../state/sync_settings_controller.dart';

class LocalServerPickerScreen extends StatefulWidget {
  final String initialServerUrl;
  final ValueChanged<String> onServerSelected;

  const LocalServerPickerScreen({
    super.key,
    required this.initialServerUrl,
    required this.onServerSelected,
  });

  @override
  State<LocalServerPickerScreen> createState() =>
      _LocalServerPickerScreenState();
}

class _LocalServerPickerScreenState extends State<LocalServerPickerScreen> {
  late SyncServerPreset _selectedPreset;
  late final TextEditingController _customUrlController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _selectedPreset = detectSyncServerPreset(widget.initialServerUrl);
    _customUrlController = TextEditingController(
      text: _selectedPreset == SyncServerPreset.custom
          ? widget.initialServerUrl
          : '',
    );
  }

  @override
  void dispose() {
    _customUrlController.dispose();
    super.dispose();
  }

  void _selectPreset(SyncServerPreset preset) {
    setState(() {
      _selectedPreset = preset;
      _validationError = null;
    });
  }

  void _submit() {
    if (_selectedPreset == SyncServerPreset.custom) {
      final raw = _customUrlController.text.trim();
      final uri = buildHealthCheckUri(raw);
      if (raw.isEmpty || uri == null || uri.host.isEmpty) {
        setState(() {
          _validationError = context.l10n.serverPickerCustomUrlError;
        });
        return;
      }
      widget.onServerSelected(normalizeServerBaseUrl(raw));
      return;
    }

    final presetUrl = urlForSyncServerPreset(_selectedPreset);
    if (presetUrl != null) {
      widget.onServerSelected(presetUrl);
    }
  }

  Widget _buildOptionCard({
    required BuildContext context,
    required Key key,
    required SyncServerPreset preset,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected = _selectedPreset == preset;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: MergeSemantics(
        child: Semantics(
          checked: isSelected,
          inMutuallyExclusiveGroup: true,
          child: Card(
            margin: EdgeInsets.zero,
            elevation: isSelected ? 1 : 0,
            color: isSelected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: isSelected ? 1.8 : 1.0,
              ),
            ),
            child: InkWell(
              key: key,
              borderRadius: BorderRadius.circular(12),
              onTap: () => _selectPreset(preset),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14.0,
                    vertical: 12.0,
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          isSelected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 12),
                      ExcludeSemantics(
                        child: Icon(
                          icon,
                          size: 20,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colorScheme.onSurfaceVariant,
                                fontFamily: preset == SyncServerPreset.custom
                                    ? null
                                    : 'monospace',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 20.0,
                vertical: 24.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        l10n.serverPickerLocalBadge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.serverPickerTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.serverPickerSubtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 20),
                  _buildOptionCard(
                    context: context,
                    key: const ValueKey('server_picker_option_local'),
                    preset: SyncServerPreset.local,
                    title: l10n.serverPickerOptionLocalTitle,
                    subtitle: kLocalSyncServerUrl,
                    icon: Icons.computer_outlined,
                  ),
                  _buildOptionCard(
                    context: context,
                    key: const ValueKey('server_picker_option_test'),
                    preset: SyncServerPreset.test,
                    title: l10n.serverPickerOptionTestTitle,
                    subtitle: kTestSyncServerUrl,
                    icon: Icons.science_outlined,
                  ),
                  _buildOptionCard(
                    context: context,
                    key: const ValueKey('server_picker_option_live'),
                    preset: SyncServerPreset.live,
                    title: l10n.serverPickerOptionLiveTitle,
                    subtitle: kLiveSyncServerUrl,
                    icon: Icons.cloud_outlined,
                  ),
                  _buildOptionCard(
                    context: context,
                    key: const ValueKey('server_picker_option_custom'),
                    preset: SyncServerPreset.custom,
                    title: l10n.serverPickerOptionCustomTitle,
                    subtitle: l10n.serverPickerOptionCustomSubtitle,
                    icon: Icons.link_outlined,
                  ),
                  if (_selectedPreset == SyncServerPreset.custom) ...[
                    const SizedBox(height: 6),
                    TextField(
                      key: const ValueKey('server_picker_custom_url_field'),
                      controller: _customUrlController,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: l10n.settingsServerOptionCustom,
                        hintText: l10n.settingsCustomServerUrlHint,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.link),
                      ),
                      onChanged: (_) {
                        if (_validationError != null) {
                          setState(() => _validationError = null);
                        }
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_validationError != null) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          _validationError!,
                          style: TextStyle(
                            color: colorScheme.error,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const ValueKey('server_picker_continue_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _submit,
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(l10n.serverPickerContinueButton),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
