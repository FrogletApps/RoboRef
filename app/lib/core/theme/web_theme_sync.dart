import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'web_theme_sync_stub.dart'
    if (dart.library.js_interop) 'web_theme_sync_web.dart' as impl;

/// Computed DOM visual configuration for synchronizing the web/PWA chrome
/// (status bar, browser toolbar, root background, and color-scheme) with the
/// active Flutter theme.
@immutable
class WebThemeVisualConfig {
  final String backgroundHex;
  final String colorScheme;
  final String appleStatusBarStyle;
  final String? dataTheme;

  const WebThemeVisualConfig({
    required this.backgroundHex,
    required this.colorScheme,
    required this.appleStatusBarStyle,
    required this.dataTheme,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WebThemeVisualConfig &&
        other.backgroundHex == backgroundHex &&
        other.colorScheme == colorScheme &&
        other.appleStatusBarStyle == appleStatusBarStyle &&
        other.dataTheme == dataTheme;
  }

  @override
  int get hashCode =>
      Object.hash(backgroundHex, colorScheme, appleStatusBarStyle, dataTheme);

  @override
  String toString() =>
      'WebThemeVisualConfig(backgroundHex: $backgroundHex, '
      'colorScheme: $colorScheme, '
      'appleStatusBarStyle: $appleStatusBarStyle, '
      'dataTheme: $dataTheme)';
}

/// Resolves the active [Brightness] given the user's [ThemeMode] preference
/// and the host platform's reported brightness.
Brightness resolveEffectiveBrightness(
  ThemeMode themeMode,
  Brightness platformBrightness,
) {
  switch (themeMode) {
    case ThemeMode.light:
      return Brightness.light;
    case ThemeMode.dark:
      return Brightness.dark;
    case ThemeMode.system:
      return platformBrightness;
  }
}

/// Builds the [WebThemeVisualConfig] corresponding to [themeMode] and
/// [effectiveBrightness].
WebThemeVisualConfig buildWebThemeVisualConfig({
  required ThemeMode themeMode,
  required Brightness effectiveBrightness,
}) {
  final isDark = effectiveBrightness == Brightness.dark;
  final backgroundHex = AppTheme.backgroundHexForBrightness(effectiveBrightness);
  final colorScheme = isDark ? 'dark' : 'light';
  final appleStatusBarStyle = isDark ? 'black' : 'default';
  final String? dataTheme;
  switch (themeMode) {
    case ThemeMode.light:
      dataTheme = 'light';
      break;
    case ThemeMode.dark:
      dataTheme = 'dark';
      break;
    case ThemeMode.system:
      dataTheme = null;
      break;
  }
  return WebThemeVisualConfig(
    backgroundHex: backgroundHex,
    colorScheme: colorScheme,
    appleStatusBarStyle: appleStatusBarStyle,
    dataTheme: dataTheme,
  );
}

/// Synchronizes web DOM theme metadata and root background colors.
///
/// On non-web platforms this is a no-op.
void syncWebTheme({
  required ThemeMode themeMode,
  required Brightness effectiveBrightness,
}) {
  final config = buildWebThemeVisualConfig(
    themeMode: themeMode,
    effectiveBrightness: effectiveBrightness,
  );
  impl.syncWebThemeImpl(config);
}
