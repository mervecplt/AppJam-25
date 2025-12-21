import 'package:flutter/material.dart';

class AppColors {
  // Primary Blue Gradient (from Figma)
  static const Color primaryStart = Color(0xFF163CB8); // Light blue
  static const Color primaryEnd = Color(0xFF0A1B53); // Dark blue

  // Accent/Button color
  static const Color accent = Color(0xFF6880D2); // Purple button
  static const Color accentLight = Color(0xFF8A9DE0); // Lighter purple

  // Alert colors
  static const Color alertRed = Color(0xFFE53935); // Emergency Red
  static const Color alertOrange = Color(0xFFFF6D00); // Warning Orange

  // Background colors
  static const Color background = Color(0xFF0A1B53); // Deep dark blue
  static const Color surface = Color(0xFF1A2B63); // Card Surface
  static const Color surfaceLight = Color(0xFF2A3B73); // Lighter surface

  // Text colors
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB0B8D4);
  static const Color textMuted = Color(0xFF8892B0);

  // Status colors
  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFFB300);
  static const Color error = Color(0xFFE53935);

  // Legacy colors (for compatibility)
  static const Color primary = primaryStart;
  static const Color common = success;
  static const Color alertOverlay = Color(0xCCB71C1C);

  // Gradient presets
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryStart, primaryEnd],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentLight, accent],
  );
}
