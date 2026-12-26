import 'package:flutter/material.dart';
import '../models/models.dart';

class ThemeVisualSpec {
  final Color bgTop;
  final Color bgBottom;
  final Color glowPrimary;
  final Color glowSecondary;
  final Color cardSurface;
  final Color primary;
  final Color secondary;
  final List<Color> chartPalette;

  const ThemeVisualSpec({
    required this.bgTop,
    required this.bgBottom,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.cardSurface,
    required this.primary,
    required this.secondary,
    required this.chartPalette,
  });
}

class AppTheme {
  static const Color bgDark = Color(0xFF08090F);
  static const Color panelDark = Color(0xFF131522);
  static const Color panelElevated = Color(0xFF1B1E30);
  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color positive = Color(0xFF22C55E);
  static const Color negative = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  static const TextStyle moneyBase = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
  );

  static const Map<String, ThemeVisualSpec> _specs = {
    'cyber-shinobi': ThemeVisualSpec(
      bgTop: Color(0xFF190C33),
      bgBottom: Color(0xFF090A14),
      glowPrimary: Color(0xFF7C3AED),
      glowSecondary: Color(0xFF22D3EE),
      cardSurface: Color(0xFF17132B),
      primary: Color(0xFF8B5CF6),
      secondary: Color(0xFF22D3EE),
      chartPalette: [Color(0xFF8B5CF6), Color(0xFF22D3EE), Color(0xFF22C55E), Color(0xFFF59E0B)],
    ),
    'crimson-spirit': ThemeVisualSpec(
      bgTop: Color(0xFF2E0B12),
      bgBottom: Color(0xFF110508),
      glowPrimary: Color(0xFFEF4444),
      glowSecondary: Color(0xFFF59E0B),
      cardSurface: Color(0xFF241016),
      primary: Color(0xFFEF4444),
      secondary: Color(0xFFF59E0B),
      chartPalette: [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFFFB7185), Color(0xFF22C55E)],
    ),
    'emerald-mecha': ThemeVisualSpec(
      bgTop: Color(0xFF07211B),
      bgBottom: Color(0xFF040E0C),
      glowPrimary: Color(0xFF10B981),
      glowSecondary: Color(0xFF34D399),
      cardSurface: Color(0xFF0B1F1B),
      primary: Color(0xFF10B981),
      secondary: Color(0xFF34D399),
      chartPalette: [Color(0xFF10B981), Color(0xFF34D399), Color(0xFF38BDF8), Color(0xFFF59E0B)],
    ),
    'sakura-blade': ThemeVisualSpec(
      bgTop: Color(0xFF290D1E),
      bgBottom: Color(0xFF10060D),
      glowPrimary: Color(0xFFEC4899),
      glowSecondary: Color(0xFFFB7185),
      cardSurface: Color(0xFF22101D),
      primary: Color(0xFFEC4899),
      secondary: Color(0xFFFB7185),
      chartPalette: [Color(0xFFEC4899), Color(0xFFFB7185), Color(0xFFA855F7), Color(0xFF22C55E)],
    ),
    'moonlight-alchemy': ThemeVisualSpec(
      bgTop: Color(0xFF141138),
      bgBottom: Color(0xFF070617),
      glowPrimary: Color(0xFF6366F1),
      glowSecondary: Color(0xFFE879F9),
      cardSurface: Color(0xFF151432),
      primary: Color(0xFF6366F1),
      secondary: Color(0xFFE879F9),
      chartPalette: [Color(0xFF6366F1), Color(0xFFE879F9), Color(0xFF38BDF8), Color(0xFF22C55E)],
    ),
    'astral-ronin': ThemeVisualSpec(
      bgTop: Color(0xFF241708),
      bgBottom: Color(0xFF0B0A12),
      glowPrimary: Color(0xFFF59E0B),
      glowSecondary: Color(0xFF38BDF8),
      cardSurface: Color(0xFF1E170E),
      primary: Color(0xFFF59E0B),
      secondary: Color(0xFF38BDF8),
      chartPalette: [Color(0xFFF59E0B), Color(0xFF38BDF8), Color(0xFF22C55E), Color(0xFFFB7185)],
    ),
  };

  static ThemeVisualSpec specFor(String? themeId) {
    return _specs[themeId] ?? _specs['cyber-shinobi']!;
  }

  static Color hexToColor(String hex, {Color fallback = const Color(0xFF7C3AED)}) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      return parsed != null ? Color(parsed) : fallback;
    }
    if (cleaned.length == 8) {
      final parsed = int.tryParse(cleaned, radix: 16);
      return parsed != null ? Color(parsed) : fallback;
    }
    return fallback;
  }

  static ThemeData buildDarkTheme(AnimeThemeModel? activeTheme, Color accentColor) {
    final spec = specFor(activeTheme?.id);
    final elevated = Color.lerp(spec.cardSurface, spec.primary, 0.1) ?? panelElevated;

    final colorScheme = ColorScheme.dark(
      primary: spec.primary,
      secondary: spec.secondary,
      surface: spec.cardSurface,
      error: negative,
      onPrimary: Colors.white,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: spec.bgBottom,
      textTheme: const TextTheme(
        headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.7, color: textPrimary),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: textPrimary),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: textPrimary),
        bodyMedium: TextStyle(fontSize: 14, color: textPrimary),
        bodySmall: TextStyle(fontSize: 12, color: textMuted),
      ),
      cardTheme: CardThemeData(
        color: spec.cardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: spec.primary.withValues(alpha: 0.28), width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: spec.primary.withValues(alpha: 0.25)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: spec.primary.withValues(alpha: 0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: spec.primary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: spec.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: spec.primary.withValues(alpha: 0.4)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return textMuted;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return spec.primary.withValues(alpha: 0.34);
            }
            return spec.cardSurface;
          }),
          side: WidgetStateProperty.all(BorderSide(color: spec.primary.withValues(alpha: 0.3))),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: spec.cardSurface,
        indicatorColor: spec.primary.withValues(alpha: 0.28),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
