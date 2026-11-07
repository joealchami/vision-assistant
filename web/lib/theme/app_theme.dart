import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_sizes.dart';
import 'app_text.dart';

/// The app-wide theme. Use it in MaterialApp(theme: AppTheme.light).
class AppTheme {
  AppTheme._();

  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: AppColors.teal,
      onPrimary: AppColors.white,
      secondary: AppColors.sun,
      onSecondary: AppColors.navy,
      error: AppColors.red,
      onError: AppColors.white,
      surface: AppColors.white,
      onSurface: AppColors.charcoal,
    );

    final baseText = GoogleFonts.getTextTheme(
      AppText.fontFamily,
      ThemeData.light().textTheme,
    ).apply(bodyColor: AppColors.charcoal, displayColor: AppColors.navy);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.white,
      textTheme: baseText.copyWith(
        headlineMedium: AppText.mTitle.copyWith(color: AppColors.navy),
        titleLarge: AppText.mRow.copyWith(color: AppColors.navy),
        bodyLarge: AppText.mBody.copyWith(color: AppColors.charcoal),
        bodyMedium: AppText.mCaption.copyWith(color: AppColors.muted),
      ),
      // Every tappable thing is at least 48 x 48.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.gray100,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.teal, width: 2),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(AppColors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.teal : const Color(0xFF94A3B8),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
