import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Lotus Minimalist Ultra-Clean Design System (Apple / Stripe / Linear inspired).
/// Pure matte #0A0A0A canvas, razor-thin #1F1F1F hairlines, crisp crimson #E50914.
class LotusColors {
  LotusColors._();

  static const Color primaryBackground = Color(0xFF0A0A0A);
  static const Color secondaryBackground = Color(0xFF121212);
  static const Color elevatedBackground = Color(0xFF181818);
  static const Color border = Color(0xFF1F1F1F);
  static const Color borderSubtle = Color(0xFF171717);

  static const Color primary = Color(0xFFE50914); // Vermelho Carmesim
  static const Color primaryBright = Color(0xFFFF1F2B);
  static const Color primaryDeep = Color(0xFFB20710);

  static const Color secondary = Color(0xFF10B981); // Verde Esmeralda discreto
  static const Color secondaryBright = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);

  static const Color primaryText = Color(0xFFFFFFFF);
  static const Color secondaryText = Color(0xFFA3A3A3);
  static const Color mutedText = Color(0xFF5C5C5C);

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

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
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

    final baseTextTheme = GoogleFonts.interTextTheme(
      ThemeData.dark().textTheme,
    ).apply(
      bodyColor: LotusColors.primaryText,
      displayColor: LotusColors.primaryText,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      textTheme: baseTextTheme,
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
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: LotusColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LotusColors.secondaryBackground,
        hintStyle: const TextStyle(color: LotusColors.mutedText, fontSize: 14),
        labelStyle:
            const TextStyle(color: LotusColors.secondaryText, fontSize: 13),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
          borderSide: const BorderSide(color: LotusColors.primary, width: 1.2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: LotusColors.elevatedBackground,
        contentTextStyle: const TextStyle(
          color: LotusColors.primaryText,
          fontSize: 13,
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
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: LotusColors.border),
        ),
      ),
    );
  }
}
