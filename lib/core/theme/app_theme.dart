import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Organic Paper-Notebook Design System supporting both Warm Light Paper
/// and Cozy Dark Charcoal Journal modes.
class AppTheme {
  AppTheme._();

  // --- Light Paper Palette ---
  static const Color bgLight = Color(0xFFFBF7EF); // Warm cream notebook paper
  static const Color surfaceLight = Color(0xFFFFFDF9); // Crisp ivory sheet
  static const Color surfaceElevatedLight = Color(0xFFF3EDE1); // Soft kraft tint
  static const Color borderLight = Color(0xFFE6DEC8); // Delicate paper edge
  static const Color inkPrimaryLight = Color(0xFF231F1A); // Fountain-pen ink
  static const Color inkSecondaryLight = Color(0xFF766E63); // Graphite pencil

  // --- Dark Charcoal Journal Palette ---
  static const Color bgDark = Color(0xFF171614); // Warm charcoal notebook
  static const Color surfaceDark = Color(0xFF22201D); // Dark kraft card
  static const Color surfaceElevated = Color(0xFF2C2925);
  static const Color borderDark = Color(0xFF38342E);
  static const Color textPrimary = Color(0xFFF3EEE4); // Warm cream ink
  static const Color textSecondary = Color(0xFFA39B8E); // Chalk gray

  // --- Semantic & Accent Colors (aligned with DailyUse Emerald brand) ---
  static const Color defaultAccent = Color(0xFF087F68); // Brand emerald teal
  static const Color incomeGreen = Color(0xFF2E9E5B);
  static const Color expenseRed = Color(0xFFD94B4B);
  static const Color warningAmber = Color(0xFFD98A1C);

  // Sticky-note pastel tints (Light / Dark)
  static const List<Color> stickyLight = [
    Color(0xFFFFF8DC), // Butter cream
    Color(0xFFEAF7EE), // Soft sage
    Color(0xFFFCEBF1), // Warm blush
    Color(0xFFEAF3FC), // Soft sky
  ];
  static const List<Color> stickyDark = [
    Color(0xFF2A261B),
    Color(0xFF1C2821),
    Color(0xFF2B2024),
    Color(0xFF1D252E),
  ];

  static const double radius = 20.0;
  static const double space = 8.0;

  static Color parseHexColor(String? hex, {Color fallback = defaultAccent}) {
    if (hex == null || hex.isEmpty) return fallback;
    final clean = hex.replaceFirst('#', '');
    final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
    return value != null ? Color(value) : fallback;
  }

  static ThemeData light({Color accent = defaultAccent}) => _buildTheme(
        brightness: Brightness.light,
        accent: accent,
        bg: bgLight,
        surface: surfaceLight,
        elevated: surfaceElevatedLight,
        border: borderLight,
        inkPrimary: inkPrimaryLight,
        inkSecondary: inkSecondaryLight,
      );

  static ThemeData dark({Color accent = defaultAccent}) => _buildTheme(
        brightness: Brightness.dark,
        accent: accent,
        bg: bgDark,
        surface: surfaceDark,
        elevated: surfaceElevated,
        border: borderDark,
        inkPrimary: textPrimary,
        inkSecondary: textSecondary,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color accent,
    required Color bg,
    required Color surface,
    required Color elevated,
    required Color border,
    required Color inkPrimary,
    required Color inkSecondary,
  }) {
    final isDark = brightness == Brightness.dark;
    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final headingFont = GoogleFonts.lora().fontFamily;
    final bodyFont = GoogleFonts.plusJakartaSans().fontFamily;

    final textTheme = base.textTheme.copyWith(
      headlineLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 30,
        fontWeight: FontWeight.w700,
        color: inkPrimary,
        letterSpacing: -0.4,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: inkPrimary,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: inkPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: bodyFont,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: inkPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFont,
        fontSize: 14,
        color: inkPrimary,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFont,
        fontSize: 12,
        color: inkSecondary,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: (isDark ? const ColorScheme.dark() : const ColorScheme.light())
          .copyWith(
        primary: accent,
        secondary: accent,
        surface: surface,
        onSurface: inkPrimary,
        error: expenseRed,
        outline: border,
      ),
      textTheme: textTheme,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: bg.withValues(alpha: 0.92),
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: inkPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
        hintStyle: TextStyle(color: inkSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: TextStyle(
            fontFamily: bodyFont,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        elevation: 0,
        indicatorColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: bodyFont,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accent : inkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? accent : inkSecondary);
        }),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: elevated,
        selectedColor: accent.withValues(alpha: isDark ? 0.26 : 0.16),
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelStyle: TextStyle(fontFamily: bodyFont, fontSize: 12, color: inkPrimary),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: inkSecondary, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? accent : Colors.transparent;
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    );
  }
}

extension PaperThemeContext on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get paperBg => isDark ? AppTheme.bgDark : AppTheme.bgLight;
  Color get paperSurface => isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight;
  Color get paperElevated =>
      isDark ? AppTheme.surfaceElevated : AppTheme.surfaceElevatedLight;
  Color get paperBorder => isDark ? AppTheme.borderDark : AppTheme.borderLight;
  Color get inkPrimary =>
      isDark ? AppTheme.textPrimary : AppTheme.inkPrimaryLight;
  Color get inkSecondary =>
      isDark ? AppTheme.textSecondary : AppTheme.inkSecondaryLight;

  Color stickyColor(int index) {
    final palette = isDark ? AppTheme.stickyDark : AppTheme.stickyLight;
    return palette[index % palette.length];
  }
}
