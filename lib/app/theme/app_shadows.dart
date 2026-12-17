import 'package:flutter/material.dart';

abstract final class AppShadows {
  static const List<BoxShadow> cardLight = [
    BoxShadow(
      color: Color(0x0D6D0D1A),
      blurRadius: 18,
      spreadRadius: -2,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x06241013),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> cardDark = [
    BoxShadow(
      color: Color(0x47000000),
      blurRadius: 18,
      spreadRadius: -2,
      offset: Offset(0, 8),
    ),
  ];

  static const List<BoxShadow> heroBanner = [
    BoxShadow(
      color: Color(0x246D0D1A),
      blurRadius: 24,
      spreadRadius: -4,
      offset: Offset(0, 12),
    ),
  ];

  static const List<BoxShadow> floatingNavLight = [
    BoxShadow(
      color: Color(0x166D0D1A),
      blurRadius: 24,
      spreadRadius: -4,
      offset: Offset(0, 10),
    ),
    BoxShadow(
      color: Color(0x0A241013),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> floatingNavDark = [
    BoxShadow(
      color: Color(0x66000000),
      blurRadius: 24,
      spreadRadius: -4,
      offset: Offset(0, 10),
    ),
  ];

  static const List<BoxShadow> primaryButton = [
    BoxShadow(
      color: Color(0x2E6D0D1A),
      blurRadius: 16,
      spreadRadius: -3,
      offset: Offset(0, 8),
    ),
  ];

  static const List<BoxShadow> stickyBar = [
    BoxShadow(
      color: Color(0x146D0D1A),
      blurRadius: 22,
      offset: Offset(0, -6),
    ),
  ];
}
