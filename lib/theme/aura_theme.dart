import 'package:flutter/material.dart';

class AuraColors {
  static const bgDeep = Color(0xFF06070A);
  static const surfaceCard = Color(0xFF101219);
  static const surfaceElevated = Color(0xFF181B25);
  static const glassWhite = Color(0x14FFFFFF);
  static const glassBorder = Color(0x28FFFFFF);
  static const borderSubtle = Color(0xFF232736);
  static const accentOrange = Color(0xFFFF4D15);
  static const accentAmber = Color(0xFFFF8C3B);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF9EA5B5);
}

ThemeData buildAuraTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AuraColors.bgDeep,
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: AuraColors.accentOrange,
      secondary: AuraColors.accentAmber,
      surface: AuraColors.surfaceCard,
      onPrimary: Colors.black,
      onSecondary: Colors.black,
      onSurface: AuraColors.textPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
  );
}
