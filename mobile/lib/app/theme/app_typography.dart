import 'package:flutter/material.dart';

/// Sistema tipográfico oficial DulceGestión V3.0.1 Editorial:
/// - Baloo 2 (empaquetada localmente, OFL) para encabezados, títulos y saludos expresivos.
/// - Poppins (empaquetada localmente, OFL) para textos de cuerpo, botones, precios y componentes.
/// No depende de descargas en tiempo de ejecución y funciona completamente sin conexión.
abstract final class AppTypography {
  static const String displayFontFamily = 'Baloo 2';
  static const String bodyFontFamily = 'Poppins';
  static const String fallbackFontFamily = 'Inter';
  static const String fontFamily = bodyFontFamily;

  static const List<String> _displayFallback = [
    bodyFontFamily,
    fallbackFontFamily,
  ];
  static const List<String> _bodyFallback = [fallbackFontFamily];

  static TextStyle _display({
    required double fontSize,
    required FontWeight fontWeight,
    required double height,
    required Color color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontFamilyFallback: _displayFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextStyle _body({
    required double fontSize,
    required FontWeight fontWeight,
    required double height,
    required Color color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: bodyFontFamily,
      fontFamilyFallback: _bodyFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextTheme buildTextTheme(Color primary, Color secondary) {
    return TextTheme(
      displaySmall: _display(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.4,
        color: primary,
      ),
      headlineMedium: _display(
        fontSize: 25,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.25,
        color: primary,
      ),
      headlineSmall: _display(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.15,
        color: primary,
      ),
      titleLarge: _display(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: primary,
      ),
      titleMedium: _body(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: primary,
      ),
      titleSmall: _body(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: primary,
      ),
      bodyLarge: _body(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: primary,
      ),
      bodyMedium: _body(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: primary,
      ),
      bodySmall: _body(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: secondary,
      ),
      labelLarge: _body(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: primary,
      ),
      labelMedium: _body(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.15,
        color: secondary,
      ),
      labelSmall: _body(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.6,
        color: secondary,
      ),
    );
  }
}
