import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

class AppTheme {
  /// Primary RoboRef brand green extracted from official SVG icon (#00731F)
  static const Color brandGreen = Color(0xFF00731F);

  /// Deep forest green used for icon borders and high-contrast accents (#004613)
  static const Color brandGreenDark = Color(0xFF004613);

  /// Vibrant emerald green for Dark Theme Material 3 high-contrast accessibility (#66E07A)
  static const Color brandGreenLight = Color(0xFF66E07A);

  /// Vivid energetic green for prominent primary call-to-action buttons (#088226, >= 4.5:1 with white text)
  static const Color vividGreen = Color(0xFF088226);

  /// Light theme screen background color (#F8FAF8)
  static const Color lightBackground = Color(0xFFF8FAF8);

  /// Light theme AppBar foreground color (Zinc-900)
  static const Color lightAppBarForeground = Color(0xFF18181B);

  /// Dark theme screen background color (#121212)
  static const Color darkBackground = Color(0xFF121212);

  /// Hex string for [lightBackground]
  static const String lightBackgroundHex = '#F8FAF8';

  /// Hex string for [darkBackground]
  static const String darkBackgroundHex = '#121212';

  static Color backgroundColorForBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? darkBackground : lightBackground;

  static String backgroundHexForBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? darkBackgroundHex : lightBackgroundHex;

  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: brandGreen,
      brightness: Brightness.light,
      primary: brandGreen,
      secondary: const Color(0xFFD32F2F),
      surface: Colors.white,
      surfaceContainerHighest: const Color(0xFFF1F5F2),
    ),
    scaffoldBackgroundColor: lightBackground,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: lightBackground,
      foregroundColor: lightAppBarForeground,
      iconTheme: IconThemeData(color: lightAppBarForeground),
      systemOverlayStyle: kIsWeb
          ? SystemUiOverlayStyle(
              statusBarColor: lightBackground,
              statusBarBrightness: Brightness.light,
              statusBarIconBrightness: Brightness.dark,
            )
          : null,
      titleTextStyle: TextStyle(
        color: lightAppBarForeground,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: brandGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brandGreen,
        side: const BorderSide(color: brandGreen),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: brandGreen,
      foregroundColor: Colors.white,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
      ),
    ),
    chipTheme: const ChipThemeData(
      side: BorderSide.none,
      shape: StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: brandGreen, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 2,
      backgroundColor: Colors.white,
      indicatorColor: brandGreen.withValues(alpha: 0.15),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: brandGreen.withValues(alpha: 0.15),
      useIndicator: true,
      minWidth: 80,
      minExtendedWidth: 196,
      selectedIconTheme: const IconThemeData(color: brandGreen),
      unselectedIconTheme: const IconThemeData(color: Color(0xFF52525B)),
      selectedLabelTextStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: brandGreen,
      ),
      unselectedLabelTextStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: Color(0xFF3F3F46),
      ),
    ),
  );

  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: brandGreen,
      brightness: Brightness.dark,
      primary: brandGreenLight,
      secondary: const Color(0xFFEF5350),
      surface: const Color(0xFF1E1E1E),
      surfaceContainerHighest: const Color(0xFF2A2E2B),
    ),
    scaffoldBackgroundColor: darkBackground,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      elevation: 0,
      backgroundColor: darkBackground,
      foregroundColor: Colors.white,
      iconTheme: IconThemeData(color: Colors.white),
      systemOverlayStyle: kIsWeb
          ? SystemUiOverlayStyle(
              statusBarColor: darkBackground,
              statusBarBrightness: Brightness.dark,
              statusBarIconBrightness: Brightness.light,
            )
          : null,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: vividGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: vividGreen,
        foregroundColor: Colors.white,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brandGreenLight,
        side: const BorderSide(color: brandGreenLight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: vividGreen,
      foregroundColor: Colors.white,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF2E332F), width: 1),
      ),
    ),
    chipTheme: const ChipThemeData(
      side: BorderSide.none,
      shape: StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF1E1E1E),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF3F3F46)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF27272A)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: brandGreenLight, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 2,
      backgroundColor: const Color(0xFF18181B),
      indicatorColor: brandGreenLight.withValues(alpha: 0.2),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: const Color(0xFF18181B),
      indicatorColor: brandGreenLight.withValues(alpha: 0.2),
      useIndicator: true,
      minWidth: 80,
      minExtendedWidth: 196,
      selectedIconTheme: const IconThemeData(color: brandGreenLight),
      unselectedIconTheme: const IconThemeData(color: Color(0xFFA1A1AA)),
      selectedLabelTextStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: brandGreenLight,
      ),
      unselectedLabelTextStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: Color(0xFFD4D4D8),
      ),
    ),
  );
}
