import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_radius.dart';
import 'app_theme_extensions.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData get light {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.burgundy,
      onPrimary: AppColors.white,
      primaryContainer: AppColors.lightActivePill,
      onPrimaryContainer: AppColors.burgundy,
      secondary: AppColors.cherry,
      onSecondary: AppColors.white,
      secondaryContainer: AppColors.cream,
      onSecondaryContainer: AppColors.burgundy,
      tertiary: AppColors.caramel,
      onTertiary: AppColors.lightTextPrimary,
      error: AppColors.lightError,
      onError: AppColors.white,
      surface: AppColors.lightSurfacePrimary,
      onSurface: AppColors.lightTextPrimary,
      surfaceContainerHighest: AppColors.lightSurfaceSecondary,
      onSurfaceVariant: AppColors.lightTextSecondary,
      outline: AppColors.lightBorder,
    );

    final textTheme = AppTypography.buildTextTheme(
      AppColors.lightTextPrimary,
      AppColors.lightTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      textTheme: textTheme,
      extensions: const [DulceThemeExtension.light],
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        foregroundColor: AppColors.burgundy,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          color: AppColors.burgundy,
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderXl,
          side: BorderSide(color: AppColors.lightBorder),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.burgundy,
        unselectedLabelColor: AppColors.lightTextSecondary,
        indicatorColor: AppColors.burgundy,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle:
            textTheme.bodyMedium?.copyWith(color: AppColors.lightTextSecondary),
        border: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.burgundy, width: 1.6),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.lightError),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.lightError, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.burgundy,
          foregroundColor: AppColors.white,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          shape:
              const RoundedRectangleBorder(borderRadius: AppRadius.borderPill),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.burgundy,
          minimumSize: const Size.fromHeight(54),
          side: const BorderSide(color: AppColors.burgundy, width: 1.25),
          shape:
              const RoundedRectangleBorder(borderRadius: AppRadius.borderPill),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.burgundy,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  static ThemeData get dark {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.darkAccent,
      onPrimary: AppColors.darkActionText,
      primaryContainer: AppColors.darkActivePill,
      onPrimaryContainer: AppColors.cream,
      secondary: AppColors.cherry,
      onSecondary: AppColors.darkTextPrimary,
      secondaryContainer: AppColors.darkSurfaceSecondary,
      onSecondaryContainer: AppColors.caramel,
      tertiary: AppColors.caramel,
      onTertiary: AppColors.darkActionText,
      error: AppColors.darkError,
      onError: AppColors.darkActionText,
      surface: AppColors.darkSurfacePrimary,
      onSurface: AppColors.darkTextPrimary,
      surfaceContainerHighest: AppColors.darkSurfaceSecondary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.darkBorder,
    );

    final textTheme = AppTypography.buildTextTheme(
      AppColors.darkTextPrimary,
      AppColors.darkTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      textTheme: textTheme,
      extensions: const [DulceThemeExtension.dark],
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          color: AppColors.darkTextPrimary,
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.darkSurfacePrimary,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderXl,
          side: BorderSide(color: AppColors.darkBorder),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.caramel,
        unselectedLabelColor: AppColors.darkTextSecondary,
        indicatorColor: AppColors.caramel,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurfaceSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle:
            textTheme.bodyMedium?.copyWith(color: AppColors.darkTextSecondary),
        border: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.darkAccent, width: 1.6),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.darkError),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.borderLg,
          borderSide: BorderSide(color: AppColors.darkError, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.darkAccent,
          foregroundColor: AppColors.darkActionText,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          shape:
              const RoundedRectangleBorder(borderRadius: AppRadius.borderPill),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkTextPrimary,
          minimumSize: const Size.fromHeight(54),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.25),
          shape:
              const RoundedRectangleBorder(borderRadius: AppRadius.borderPill),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.caramel,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
