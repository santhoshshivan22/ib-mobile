import 'package:flutter/material.dart';

/// Color tokens mirrored by hand from
/// Feedback_Board/web/src/index.css's `:root` and `:root[data-theme='dark']`
/// blocks (PRD §8.8/8.9), so the mobile palette matches web as closely as
/// Material 3's ColorScheme roles allow.
class _LightColors {
  static const primary = Color(0xFF3B82F6);
  static const primaryDark = Color(0xFF2563EB);
  static const primarySoft = Color(0xFFEAF1FF);
  static const bg = Color(0xFFEEF2FB);
  static const card = Color(0xFFFFFFFF);
  static const text = Color(0xFF1F2438);
  static const muted = Color(0xFF6B7280);
  static const border = Color(0xFFE6E9F5);
  static const danger = Color(0xFFDC2626);
  static const dangerSoft = Color(0xFFFDECEC);
}

class _DarkColors {
  static const primary = Color(0xFF3B82F6);
  static const primaryDark = Color(0xFF7FB0FB);
  static const primarySoft = Color(0xFF1C2A45);
  static const bg = Color(0xFF0F1220);
  static const card = Color(0xFF171B2C);
  static const text = Color(0xFFE8EAF6);
  static const muted = Color(0xFF9AA1BA);
  static const border = Color(0xFF2B3049);
  static const danger = Color(0xFFF87171);
  static const dangerSoft = Color(0xFF3A1A1C);
}

ThemeData buildLightTheme() {
  const colorScheme = ColorScheme.light(
    primary: _LightColors.primary,
    onPrimary: Colors.white,
    primaryContainer: _LightColors.primarySoft,
    onPrimaryContainer: _LightColors.primaryDark,
    secondary: _LightColors.muted,
    onSecondary: Colors.white,
    surface: _LightColors.card,
    onSurface: _LightColors.text,
    error: _LightColors.danger,
    onError: Colors.white,
    errorContainer: _LightColors.dangerSoft,
    onErrorContainer: _LightColors.danger,
    outline: _LightColors.border,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: _LightColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: _LightColors.card,
      foregroundColor: _LightColors.text,
      elevation: 0,
      titleTextStyle: TextStyle(
        color: _LightColors.text,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardColor: _LightColors.card,
    dividerColor: _LightColors.border,
    cardTheme: CardThemeData(
      elevation: 0,
      color: _LightColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      shadowColor: _LightColors.text.withValues(alpha: 0.08),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _LightColors.card,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _LightColors.primary, width: 1.5),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: _LightColors.bg,
      selectedColor: _LightColors.primarySoft,
      labelStyle: TextStyle(color: _LightColors.muted, fontWeight: FontWeight.w500),
      secondaryLabelStyle: TextStyle(color: _LightColors.primaryDark, fontWeight: FontWeight.w600),
      side: BorderSide(color: _LightColors.border),
      shape: StadiumBorder(),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: _LightColors.card,
      indicatorColor: _LightColors.primarySoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _LightColors.primary,
      foregroundColor: Colors.white,
      elevation: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

ThemeData buildDarkTheme() {
  const colorScheme = ColorScheme.dark(
    primary: _DarkColors.primary,
    onPrimary: Colors.white,
    primaryContainer: _DarkColors.primarySoft,
    onPrimaryContainer: _DarkColors.primaryDark,
    secondary: _DarkColors.muted,
    onSecondary: Colors.black,
    surface: _DarkColors.card,
    onSurface: _DarkColors.text,
    error: _DarkColors.danger,
    onError: Colors.black,
    errorContainer: _DarkColors.dangerSoft,
    onErrorContainer: _DarkColors.danger,
    outline: _DarkColors.border,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: _DarkColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: _DarkColors.card,
      foregroundColor: _DarkColors.text,
      elevation: 0,
      titleTextStyle: TextStyle(
        color: _DarkColors.text,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardColor: _DarkColors.card,
    dividerColor: _DarkColors.border,
    cardTheme: CardThemeData(
      elevation: 0,
      color: _DarkColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      shadowColor: Colors.black.withValues(alpha: 0.4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _DarkColors.card,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _DarkColors.primary, width: 1.5),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: _DarkColors.bg,
      selectedColor: _DarkColors.primarySoft,
      labelStyle: TextStyle(color: _DarkColors.muted, fontWeight: FontWeight.w500),
      secondaryLabelStyle: TextStyle(color: _DarkColors.primaryDark, fontWeight: FontWeight.w600),
      side: BorderSide(color: _DarkColors.border),
      shape: StadiumBorder(),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: _DarkColors.card,
      indicatorColor: _DarkColors.primarySoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _DarkColors.primary,
      foregroundColor: Colors.white,
      elevation: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
