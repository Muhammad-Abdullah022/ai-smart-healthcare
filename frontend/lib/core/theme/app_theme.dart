import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../widgets/motion.dart';
import '../i18n/lang.dart';
import 'app_colors.dart';

/// Spacing values so every screen uses the same gaps.
class AppSpacing {
  AppSpacing._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double radius = 16;
}

class AppTheme {
  AppTheme._();

  /// English: Poppins. Urdu: Noto Nastaliq Urdu (the script Urdu readers expect) for reading text, and the
  /// compact Noto Naskh for small labels (buttons, tabs, chips), whose heights are fixed. The fonts are
  /// downloaded once and kept on the phone; until then the phone's own font is used.
  static TextTheme _fonts(TextTheme base) {
    final poppins = GoogleFonts.poppinsTextTheme(base);
    if (!Lang.instance.urdu) return poppins;
    try {
      final nastaliq = GoogleFonts.getTextTheme('Noto Nastaliq Urdu', base);
      final naskh = GoogleFonts.getTextTheme('Noto Naskh Arabic', base);
      return nastaliq.copyWith(
        labelLarge: naskh.labelLarge,
        labelMedium: naskh.labelMedium,
        labelSmall: naskh.labelSmall,
        bodySmall: naskh.bodySmall,
      );
    } catch (_) {
      return poppins; // font not available in this version: keep the normal font
    }
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: AppColors.dark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        brightness: AppColors.dark ? Brightness.dark : Brightness.light,
        seedColor: AppColors.header,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        error: AppColors.critical,
        surface: AppColors.card,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );

    final textTheme = _fonts(base.textTheme).apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.border),
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // One title style for every screen: large, bold, calm.
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: AppColors.primary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.accent, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.critical),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.header,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.accent),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.card,
        indicatorColor: AppColors.accentTint,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: AppColors.border),
        backgroundColor: AppColors.card,
      ),
      dividerTheme: DividerThemeData(color: AppColors.border, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: AppColors.accent, refreshBackgroundColor: AppColors.card),
      // Smooth fade + slide between screens on every platform.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: SmoothPageTransitions(),
        TargetPlatform.iOS: SmoothPageTransitions(),
        TargetPlatform.windows: SmoothPageTransitions(),
        TargetPlatform.linux: SmoothPageTransitions(),
        TargetPlatform.macOS: SmoothPageTransitions(),
      }),
    );
  }
}
