import 'package:flutter/material.dart';

class AppTheme {
  // Warm walnut & brass tabletop palette
  static const Color bgDark = Color(0xFF17120F);
  static const Color bgMid = Color(0xFF231B16);
  static const Color surface = Color(0xFF2C221C);
  static const Color surfaceElevated = Color(0xFF362A22);
  static const Color borderSubtle = Color(0xFF4A3A2E);

  static const Color brass = Color(0xFFD4AE62);
  static const Color brassDeep = Color(0xFF9F7A33);
  static const Color ivory = Color(0xFFFBF5E8);
  static const Color ivoryDim = Color(0xFFD8CEBC);
  static const Color textPrimary = Color(0xFFF9F3E7);
  static const Color textSecondary = Color(0xFFBBA992);

  // Rich tactile player pigments
  static const Color redPrimary = Color(0xFFDC3545);
  static const Color redLight = Color(0xFFFBE2E5);
  static const Color redDeep = Color(0xFF961B28);

  static const Color greenPrimary = Color(0xFF1E9B5B);
  static const Color greenLight = Color(0xFFDEF4E7);
  static const Color greenDeep = Color(0xFF106036);

  static const Color yellowPrimary = Color(0xFFE6A117);
  static const Color yellowLight = Color(0xFFFFF2CF);
  static const Color yellowDeep = Color(0xFF9B6800);

  static const Color bluePrimary = Color(0xFF2568D8);
  static const Color blueLight = Color(0xFFE0ECFF);
  static const Color blueDeep = Color(0xFF15418C);

  static const Color success = Color(0xFF34C77B);
  static const Color danger = Color(0xFFEB5757);
  static const Color warning = Color(0xFFF2B63D);

  static ThemeData darkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: brass,
        onPrimary: bgDark,
        secondary: greenPrimary,
        onSecondary: ivory,
        surface: surface,
        onSurface: textPrimary,
        error: danger,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
        iconTheme: IconThemeData(color: ivory),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderSubtle, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brass,
          foregroundColor: bgDark,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ivory,
          side: const BorderSide(color: borderSubtle, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bgMid,
        hintStyle: const TextStyle(color: textSecondary),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: brass, width: 1.6),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
    );
  }
}
