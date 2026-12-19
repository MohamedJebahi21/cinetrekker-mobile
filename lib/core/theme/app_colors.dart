import 'package:flutter/material.dart';

abstract final class AppColors {
  // Light Theme
  static const Color lightBg = Color(0xFFF9F7F6);
  static const Color lightFg = Color(0xFF1C1F27);
  static const Color lightCard = Color(0xFFFDFCFC);
  static const Color lightPrimary = Color(0xFFB3232D);
  static const Color lightMuted = Color(0xFFEFEDEB);
  static const Color lightBorder = Color(0xFFDDD9D5);

  // Dark Theme
  static const Color darkBg = Color(0xFF111217);
  static const Color darkFg = Color(0xFFF5F3F1);
  static const Color darkCard = Color(0xFF1C1E25);
  static const Color darkPrimary = Color(0xFFD83B37);
  static const Color darkMuted = Color(0xFF252730);
  static const Color darkBorder = Color(0xFF30323B);

  // OLED Theme
  static const Color oledBg = Color(0xFF000000);
  static const Color oledFg = Color(0xFFFFFFFF);
  static const Color oledCard = Color(0xFF0D0D0D);
  static const Color oledPrimary = Color(0xFFD62934);
  static const Color oledMuted = Color(0xFF141414);
  static const Color oledBorder = Color(0xFF242424);
}
