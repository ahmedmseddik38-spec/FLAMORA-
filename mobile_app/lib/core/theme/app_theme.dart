import 'package:flutter/material.dart';

class AppTheme {
  // User-provided FLAMORA Color Palette (#2B0F0F, #6C0E0F, #767D6F, #EDEAD7)
  static const Color navyBackground = Color(0xFF2B0F0F);
  static const Color navySurface = Color(0xFF381616);
  static const Color navyCard = Color(0xFF451C1C);
  static const Color navyBorder = Color(0xFF767D6F);

  static const Color brandCrimson = Color(0xFF6C0E0F);
  static const Color ivoryText = Color(0xFFEDEAD7);
  static const Color sageGrey = Color(0xFF767D6F);

  static const Color fireRed = Color(0xFFE63946);
  static const Color normalGreen = Color(0xFF22C55E);
  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color infoBlue = Color(0xFFEDEAD7);
  static const Color mutedSlate = Color(0xFFC5C2B0);

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: navyBackground,
    colorScheme: const ColorScheme.dark(
      primary: brandCrimson,
      secondary: sageGrey,
      surface: navySurface,
      onPrimary: ivoryText,
      onSurface: ivoryText,
      error: fireRed,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: navyBackground,
      foregroundColor: ivoryText,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardTheme(
      color: navyCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: sageGrey.withOpacity(0.45), width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: navySurface,
      labelStyle: const TextStyle(color: mutedSlate),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: sageGrey),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: sageGrey.withOpacity(0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ivoryText, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: brandCrimson,
        foregroundColor: ivoryText,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: navySurface,
      indicatorColor: brandCrimson.withOpacity(0.65),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(color: ivoryText, fontSize: 11),
      ),
    ),
  );
}
