import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AuraColors {
  static const bgDeep = Color(0xFF06070A);
  static const surfaceCard = Color(0xFF101219);
  static const surfaceElevated = Color(0xFF181B25);
  static const glassWhite = Color(0x14FFFFFF);
  static const glassBorder = Color(0x28FFFFFF);
  static const borderSubtle = Color(0xFF232736);
  static const accentOrange = Color(0xFF76EE00);
  static const accentAmber = Color(0xFFA8FF4D);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF9EA5B5);

  static const lightBg = Color(0xFFF5F6FA);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFE2E5EE);
  static const lightText = Color(0xFF11131A);
  static const lightSubtext = Color(0xFF5F6678);

  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static Color bg(BuildContext context) => isDark(context) ? bgDeep : lightBg;
  static Color card(BuildContext context) => isDark(context) ? surfaceCard : lightCard;
  static Color elevated(BuildContext context) => isDark(context) ? surfaceElevated : lightCard;
  static Color border(BuildContext context) => isDark(context) ? glassBorder : lightBorder;
  static Color text(BuildContext context) => isDark(context) ? textPrimary : lightText;
  static Color subtext(BuildContext context) => isDark(context) ? textSecondary : lightSubtext;
  static Color accent(BuildContext context) => isDark(context) ? accentOrange : const Color(0xFF2D8A00);
}

ThemeData buildAuraTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AuraColors.bgDeep,
    useMaterial3: true,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      },
    ),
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

ThemeData buildAuraLightTheme() {
  return ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: AuraColors.lightBg,
    useMaterial3: true,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      },
    ),
    colorScheme: const ColorScheme.light(
      primary: Color(0xFF2D8A00),
      secondary: AuraColors.accentOrange,
      surface: AuraColors.lightCard,
      onPrimary: Colors.white,
      onSecondary: Colors.black,
      onSurface: AuraColors.lightText,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
  );
}
