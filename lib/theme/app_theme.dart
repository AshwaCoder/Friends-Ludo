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

  // Enamel board pigments (brighter, cleaner surface colors)
  static const Color redPrimary = Color(0xFFE24A56);
  static const Color redLight = Color(0xFFFCE6E8);
  static const Color redDeep = Color(0xFFB52F3A);

  static const Color greenPrimary = Color(0xFF2CA869);
  static const Color greenLight = Color(0xFFE0F5EA);
  static const Color greenDeep = Color(0xFF1F7D4E);

  static const Color yellowPrimary = Color(0xFFF2C037);
  static const Color yellowLight = Color(0xFFFFF5D6);
  static const Color yellowDeep = Color(0xFFC99714);

  static const Color bluePrimary = Color(0xFF3B80E3);
  static const Color blueLight = Color(0xFFE1EEFF);
  static const Color blueDeep = Color(0xFF235EB5);

  // Distinct high-contrast jewel-tone token shades (clearly separated from board colors)
  static const Color redToken = Color(0xFF8E0B1A);
  static const Color redTokenLight = Color(0xFFD92B3D);
  static const Color redTokenDeep = Color(0xFF4B040D);

  static const Color greenToken = Color(0xFF06522C);
  static const Color greenTokenLight = Color(0xFF128E50);
  static const Color greenTokenDeep = Color(0xFF022B17);

  static const Color yellowToken = Color(0xFF9C4F00);
  static const Color yellowTokenLight = Color(0xFFD9780A);
  static const Color yellowTokenDeep = Color(0xFF542800);

  static const Color blueToken = Color(0xFF0E2C73);
  static const Color blueTokenLight = Color(0xFF2158C4);
  static const Color blueTokenDeep = Color(0xFF06163D);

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
