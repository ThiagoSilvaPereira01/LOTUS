import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Legacy static constants kept for backward compatibility while all Lotus 2.0
/// screens migrate to dynamic `context.lotus` semantic tokens.
class LotusColors {
  LotusColors._();

  static const Color primaryBackground = Color(0xFF090B10);
  static const Color secondaryBackground = Color(0xFF12161F);
  static const Color elevatedBackground = Color(0xFF1A202D);
  static const Color border = Color(0xFF232B3A);
  static const Color borderSubtle = Color(0xFF1A202D);

  static const Color primary = Color(0xFF10B981); // Modern Fintech Emerald
  static const Color primaryBright = Color(0xFF34D399);
  static const Color primaryDeep = Color(0xFF059669);

  static const Color accent = Color(0xFF6366F1); // Indigo for credit/transfers
  static const Color secondary = Color(0xFF10B981);
  static const Color secondaryBright = Color(0xFF34D399);
  static const Color danger = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  static const Color primaryText = Color(0xFFF8FAFC);
  static const Color secondaryText = Color(0xFF94A3B8);
  static const Color mutedText = Color(0xFF64748B);

  static const List<Color> categoryPalette = <Color>[
    Color(0xFF10B981),
    Color(0xFF6366F1),
    Color(0xFF3B82F6),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFFF97316),
    Color(0xFFEF4444),
  ];

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];
}

/// Dynamic semantic color tokens supporting both refined Dark and clean Light modes.
@immutable
class LotusPalette extends ThemeExtension<LotusPalette> {
  const LotusPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.borderSubtle,
    required this.primary,
    required this.primaryBright,
    required this.primaryDeep,
    required this.accent,
    required this.income,
    required this.expense,
    required this.warning,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.heroStart,
    required this.heroEnd,
    required this.shadowColor,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color borderSubtle;
  final Color primary;
  final Color primaryBright;
  final Color primaryDeep;
  final Color accent;
  final Color income;
  final Color expense;
  final Color warning;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color heroStart;
  final Color heroEnd;
  final Color shadowColor;

  bool get isDark => brightness == Brightness.dark;

  static const LotusPalette dark = LotusPalette(
    brightness: Brightness.dark,
    background: Color(0xFF090B10),
    surface: Color(0xFF12161F),
    surfaceElevated: Color(0xFF1A202D),
    border: Color(0xFF232B3A),
    borderSubtle: Color(0xFF181E2A),
    primary: Color(0xFF10B981),
    primaryBright: Color(0xFF34D399),
    primaryDeep: Color(0xFF059669),
    accent: Color(0xFF6366F1),
    income: Color(0xFF10B981),
    expense: Color(0xFFEF4444),
    warning: Color(0xFFF59E0B),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    heroStart: Color(0xFF121A26),
    heroEnd: Color(0xFF0D141D),
    shadowColor: Color(0x40000000),
  );

  static const LotusPalette light = LotusPalette(
    brightness: Brightness.light,
    background: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEEF2F7),
    border: Color(0xFFE2E8F0),
    borderSubtle: Color(0xFFF1F5F9),
    primary: Color(0xFF059669),
    primaryBright: Color(0xFF10B981),
    primaryDeep: Color(0xFF047857),
    accent: Color(0xFF4F46E5),
    income: Color(0xFF059669),
    expense: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF94A3B8),
    heroStart: Color(0xFF0F172A),
    heroEnd: Color(0xFF1E293B),
    shadowColor: Color(0x140F172A),
  );

  @override
  LotusPalette copyWith({
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? borderSubtle,
    Color? primary,
    Color? primaryBright,
    Color? primaryDeep,
    Color? accent,
    Color? income,
    Color? expense,
    Color? warning,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? heroStart,
    Color? heroEnd,
    Color? shadowColor,
  }) {
    return LotusPalette(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      primary: primary ?? this.primary,
      primaryBright: primaryBright ?? this.primaryBright,
      primaryDeep: primaryDeep ?? this.primaryDeep,
      accent: accent ?? this.accent,
      income: income ?? this.income,
      expense: expense ?? this.expense,
      warning: warning ?? this.warning,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      shadowColor: shadowColor ?? this.shadowColor,
    );
  }

  @override
  LotusPalette lerp(ThemeExtension<LotusPalette>? other, double t) {
    if (other is! LotusPalette) return this;
    return LotusPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryBright: Color.lerp(primaryBright, other.primaryBright, t)!,
      primaryDeep: Color.lerp(primaryDeep, other.primaryDeep, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
    );
  }
}

extension LotusThemeContext on BuildContext {
  LotusPalette get lotus =>
      Theme.of(this).extension<LotusPalette>() ?? LotusPalette.dark;
}

/// Manages persisted Light / Dark / System theme mode across the entire app.
class LotusThemeController extends ChangeNotifier {
  LotusThemeController(this._prefs) {
    final stored = _prefs?.getString(_prefKey);
    _themeMode = _parseMode(stored);
  }

  static const String _prefKey = 'lotus_theme_mode_v2';

  final SharedPreferences? _prefs;
  ThemeMode _themeMode = ThemeMode.dark;

  ThemeMode get themeMode => _themeMode;

  static ThemeMode _parseMode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  static String _serializeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.dark:
        return 'dark';
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _prefs?.setString(_prefKey, _serializeMode(mode));
  }

  Future<void> toggleLightDark(Brightness currentPlatformBrightness) async {
    final currentlyDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system &&
            currentPlatformBrightness == Brightness.dark);
    await setThemeMode(currentlyDark ? ThemeMode.light : ThemeMode.dark);
  }
}

class LotusTheme {
  LotusTheme._();

  static ThemeData get darkTheme => _buildTheme(LotusPalette.dark);
  static ThemeData get lightTheme => _buildTheme(LotusPalette.light);

  static ThemeData _buildTheme(LotusPalette p) {
    final isDark = p.isDark;
    final colorScheme = ColorScheme(
      brightness: p.brightness,
      primary: p.primary,
      onPrimary: Colors.white,
      secondary: p.accent,
      onSecondary: Colors.white,
      error: p.expense,
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.textPrimary,
      outline: p.border,
    );

    final baseTextTheme = GoogleFonts.interTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    ).apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: colorScheme,
      extensions: <ThemeExtension<dynamic>>[p],
      textTheme: baseTextTheme,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      dividerColor: p.border,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceElevated,
        hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 13),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.primary, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? p.surfaceElevated : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: p.border),
        ),
      ),
    );
  }
}
