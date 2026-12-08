import 'package:flutter/material.dart';

abstract final class AppColors {
  // ─────────────────────────────────────────────
  // Terminal / Minimalist-Corporate Dark Palette
  // ─────────────────────────────────────────────

  static const Color background = Color(0xFF141313);
  static const Color surface = Color(0xFF141313);
  static const Color surfaceDim = Color(0xFF141313);
  static const Color surfaceBright = Color(0xFF3A3939);
  
  static const Color surfaceContainerLowest = Color(0xFF0E0E0E);
  static const Color surfaceContainerLow = Color(0xFF1C1B1B);
  static const Color surfaceContainer = Color(0xFF201F1F);
  static const Color surfaceContainerHigh = Color(0xFF2A2A2A);
  static const Color surfaceContainerHighest = Color(0xFF353434);

  static const Color onSurface = Color(0xFFE5E2E1);
  static const Color onSurfaceVariant = Color(0xFFC4C7C8);
  static const Color outline = Color(0xFF8E9192);
  static const Color outlineVariant = Color(0xFF444748);
  static const Color border = Color(0xFF242A31);
  static const Color borderSubtle = Color(0xFF353434);

  static const Color primary = Color(0xFFFFFFFF);
  static const Color onPrimary = Color(0xFF2F3131);
  static const Color primaryContainer = Color(0xFFE2E2E2);
  static const Color onPrimaryContainer = Color(0xFF636565);

  static const Color secondary = Color(0xFFBEC7D2);
  static const Color onSecondary = Color(0xFF29313A);
  static const Color secondaryContainer = Color(0xFF414A53);
  static const Color onSecondaryContainer = Color(0xFFB0B9C4);

  // Status & Telemetry Indicators
  static const Color statusOnline = Color(0xFF4ADE80);
  static const Color statusLive = Color(0xFF4ADE80);
  static const Color statusSuccess = Color(0xFF4ADE80);
  static const Color statusInfo = Color(0xFF60A5FA);
  static const Color statusProcessing = Color(0xFF60A5FA);
  static const Color statusWarning = Color(0xFFFBBF24);
  static const Color statusLilac = Color(0xFFC084FC);
  static const Color statusError = Color(0xFFFFB4AB);
  static const Color statusCritical = Color(0xFFEF4444);
  static const Color errorContainer = Color(0xFF3B1214);
  static const Color errorBorder = Color(0xFF8B252C);

  // Terminal Highlights
  static const Color terminalBackground = Color(0xFF0E0E0E);
  static const Color terminalCard = Color(0xFF1C1B1B);
  static const Color terminalPrompt = Color(0xFF4ADE80);
  static const Color terminalCursor = Color(0xFFE5E2E1);
}
