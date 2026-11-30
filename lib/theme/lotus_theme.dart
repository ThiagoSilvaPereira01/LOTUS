import 'package:material_ui/material_ui.dart';

/// Lotus Dark Mode Design System.
class LotusColors {
  LotusColors._();

  static const Color primaryBackground = Color(0xFF0A0A0A);
  static const Color secondaryBackground = Color(0xFF141414);
  static const Color elevatedBackground = Color(0xFF1C1C1C);
  static const Color border = Color(0xFF262626);

  static const Color primary = Color(0xFFE50914); // Carmesim
  static const Color secondary = Color(0xFF10B981); // Esmeralda (Receitas)
  static const Color warning = Color(0xFFF59E0B); // Atenção de limite

  static const Color primaryText = Color(0xFFFFFFFF);
  static const Color secondaryText = Color(0xFFA3A3A3);
  static const Color mutedText = Color(0xFF666666);

  static const List<Color> categoryPalette = <Color>[
    Color(0xFFE50914),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFFF97316),
  ];
}

class LotusTheme {
  LotusTheme._();

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: LotusColors.primary,
      onPrimary: LotusColors.primaryText,
      secondary: LotusColors.secondary,
      onSecondary: LotusColors.primaryText,
      surface: LotusColors.secondaryBackground,
      onSurface: LotusColors.primaryText,
      error: LotusColors.primary,
      onError: LotusColors.primaryText,
      outline: LotusColors.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: LotusColors.primaryBackground,
      canvasColor: LotusColors.secondaryBackground,
      dividerColor: LotusColors.border,
      appBarTheme: const AppBarTheme(
        backgroundColor: LotusColors.primaryBackground,
        foregroundColor: LotusColors.primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: LotusColors.secondaryBackground,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: LotusColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LotusColors.primaryBackground,
        hintStyle: const TextStyle(color: LotusColors.secondaryText),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LotusColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LotusColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LotusColors.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: LotusColors.elevatedBackground,
        contentTextStyle: const TextStyle(
          color: LotusColors.primaryText,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: LotusColors.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: LotusColors.secondaryBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: LotusColors.border),
        ),
      ),
    );
  }
}
