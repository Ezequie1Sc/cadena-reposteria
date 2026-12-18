import 'package:flutter/material.dart';
import 'app_colors.dart';

@immutable
class DulceThemeExtension extends ThemeExtension<DulceThemeExtension> {
  const DulceThemeExtension({
    required this.headerBackground,
    required this.headerAccent,
    required this.headerForeground,
    required this.surfaceSecondary,
    required this.creamSurface,
    required this.searchFill,
    required this.activePill,
    required this.border,
    required this.caramelAccent,
    required this.cherryAccent,
    required this.textSecondary,
    required this.success,
    required this.warning,
    required this.info,
    required this.skeletonBase,
    required this.skeletonHighlight,
  });

  final Color headerBackground;
  final Color headerAccent;
  final Color headerForeground;
  final Color surfaceSecondary;
  final Color creamSurface;
  final Color searchFill;
  final Color activePill;
  final Color border;
  final Color caramelAccent;
  final Color cherryAccent;
  final Color textSecondary;
  final Color success;
  final Color warning;
  final Color info;
  final Color skeletonBase;
  final Color skeletonHighlight;

  static const light = DulceThemeExtension(
    headerBackground: AppColors.burgundy,
    headerAccent: AppColors.cherry,
    headerForeground: AppColors.white,
    surfaceSecondary: AppColors.lightSurfaceSecondary,
    creamSurface: AppColors.cream,
    searchFill: AppColors.lightSearchFill,
    activePill: AppColors.lightActivePill,
    border: AppColors.lightBorder,
    caramelAccent: AppColors.caramel,
    cherryAccent: AppColors.cherry,
    textSecondary: AppColors.lightTextSecondary,
    success: AppColors.lightSuccess,
    warning: AppColors.lightWarning,
    info: AppColors.lightInfo,
    skeletonBase: Color(0xFFEFE3D8),
    skeletonHighlight: Color(0xFFFAF3EC),
  );

  static const dark = DulceThemeExtension(
    headerBackground: Color(0xFF3E0810),
    headerAccent: AppColors.burgundy,
    headerForeground: AppColors.darkTextPrimary,
    surfaceSecondary: AppColors.darkSurfaceSecondary,
    creamSurface: AppColors.darkSurfaceSecondary,
    searchFill: AppColors.darkSearchFill,
    activePill: AppColors.darkActivePill,
    border: AppColors.darkBorder,
    caramelAccent: AppColors.darkAccent,
    cherryAccent: AppColors.cherry,
    textSecondary: AppColors.darkTextSecondary,
    success: AppColors.darkSuccess,
    warning: AppColors.darkWarning,
    info: AppColors.darkInfo,
    skeletonBase: Color(0xFF301A1E),
    skeletonHighlight: Color(0xFF47272C),
  );

  @override
  DulceThemeExtension copyWith({
    Color? headerBackground,
    Color? headerAccent,
    Color? headerForeground,
    Color? surfaceSecondary,
    Color? creamSurface,
    Color? searchFill,
    Color? activePill,
    Color? border,
    Color? caramelAccent,
    Color? cherryAccent,
    Color? textSecondary,
    Color? success,
    Color? warning,
    Color? info,
    Color? skeletonBase,
    Color? skeletonHighlight,
  }) {
    return DulceThemeExtension(
      headerBackground: headerBackground ?? this.headerBackground,
      headerAccent: headerAccent ?? this.headerAccent,
      headerForeground: headerForeground ?? this.headerForeground,
      surfaceSecondary: surfaceSecondary ?? this.surfaceSecondary,
      creamSurface: creamSurface ?? this.creamSurface,
      searchFill: searchFill ?? this.searchFill,
      activePill: activePill ?? this.activePill,
      border: border ?? this.border,
      caramelAccent: caramelAccent ?? this.caramelAccent,
      cherryAccent: cherryAccent ?? this.cherryAccent,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
    );
  }

  @override
  DulceThemeExtension lerp(
    ThemeExtension<DulceThemeExtension>? other,
    double t,
  ) {
    if (other is! DulceThemeExtension) return this;
    return DulceThemeExtension(
      headerBackground:
          Color.lerp(headerBackground, other.headerBackground, t)!,
      headerAccent: Color.lerp(headerAccent, other.headerAccent, t)!,
      headerForeground:
          Color.lerp(headerForeground, other.headerForeground, t)!,
      surfaceSecondary:
          Color.lerp(surfaceSecondary, other.surfaceSecondary, t)!,
      creamSurface: Color.lerp(creamSurface, other.creamSurface, t)!,
      searchFill: Color.lerp(searchFill, other.searchFill, t)!,
      activePill: Color.lerp(activePill, other.activePill, t)!,
      border: Color.lerp(border, other.border, t)!,
      caramelAccent: Color.lerp(caramelAccent, other.caramelAccent, t)!,
      cherryAccent: Color.lerp(cherryAccent, other.cherryAccent, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
    );
  }
}

extension DulceThemeContext on BuildContext {
  DulceThemeExtension get dulce =>
      Theme.of(this).extension<DulceThemeExtension>() ??
      DulceThemeExtension.light;
}
