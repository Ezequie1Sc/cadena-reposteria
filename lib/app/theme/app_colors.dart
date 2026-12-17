import 'package:flutter/material.dart';

/// Paleta oficial de DulceGestión Mobile V3.0 Editorial Premium:
/// Borgoña (#6D0D1A), Cereza (#8B1E2D), Crema (#F4E6D8),
/// Blanco (#FFFFFF) y Caramelo (#F8C79A).
abstract final class AppColors {
  // Identidad oficial de marca
  static const Color burgundy = Color(0xFF6D0D1A);
  static const Color burgundyDeep = Color(0xFF520813);
  static const Color cherry = Color(0xFF8B1E2D);
  static const Color cream = Color(0xFFF4E6D8);
  static const Color white = Color(0xFFFFFFFF);
  static const Color caramel = Color(0xFFF8C79A);

  // Alias de compatibilidad hacia versiones previas
  static const Color chocolate = burgundy;
  static const Color cocoaSecondary = cherry;

  // Tema claro — Editorial Borgoña & Porcelana Cálida
  static const Color lightBackground = Color(0xFFFCF8F4);
  static const Color lightSurfacePrimary = white;
  static const Color lightSurfaceSecondary = Color(0xFFF6EDE4);
  static const Color lightSearchFill = Color(0xFFF4EAE0);
  static const Color lightActivePill = Color(0xFFF3DDE1);
  static const Color lightTextPrimary = Color(0xFF241013);
  static const Color lightTextSecondary = Color(0xFF725A5D);
  static const Color lightBorder = Color(0xFFEDE0D4);
  static const Color lightSuccess = Color(0xFF15803D);
  static const Color lightError = Color(0xFFC62828);
  static const Color lightWarning = Color(0xFFB45309);
  static const Color lightInfo = Color(0xFF1D4ED8);

  // Tema oscuro — Borgoña Nocturno (alto contraste)
  static const Color darkBackground = Color(0xFF140A0C);
  static const Color darkSurfacePrimary = Color(0xFF211114);
  static const Color darkSurfaceSecondary = Color(0xFF2E181C);
  static const Color darkSearchFill = Color(0xFF2A161A);
  static const Color darkActivePill = Color(0xFF4B1922);
  static const Color darkTextPrimary = Color(0xFFFAF3EC);
  static const Color darkTextSecondary = Color(0xFFD5BFC2);
  static const Color darkBorder = Color(0xFF45252B);
  static const Color darkAccent = caramel;
  static const Color darkActionText = Color(0xFF241013);
  static const Color darkSuccess = Color(0xFF4ADE80);
  static const Color darkError = Color(0xFFF87171);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkInfo = Color(0xFF60A5FA);
}
