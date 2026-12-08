import 'package:flutter/material.dart';

abstract final class AppSpacing {
  // ─────────────────────────────────────────────
  // 4px Base Spacing Scale
  // ─────────────────────────────────────────────

  /// 2px - Ultra micro spacing
  static const double xxs = 2;

  /// 4px - 1 unit: micro spacing
  static const double xs = 4;

  /// 6px - Small inline spacing
  static const double sm = 6;

  /// 8px - 2 units: compact element spacing
  static const double s = 8;

  /// 10px - Moderate item spacing
  static const double m10 = 10;

  /// 12px - 3 units: medium element spacing
  static const double md = 12;

  /// 16px - 4 units: standard spacing & default margin
  static const double lg = 16;

  /// 20px - 5 units: section sub-gaps
  static const double xl = 20;

  /// 24px - 6 units: section separation
  static const double xxl = 24;

  /// 32px - 8 units: major screen sections
  static const double xxxl = 32;

  /// 40px - Hero bottom margins
  static const double heroBottom = 40;

  /// 96px - Bottom nav scroll offset
  static const double bottomNavOffset = 96;

  // ─────────────────────────────────────────────
  // Standard Insets Presets
  // ─────────────────────────────────────────────

  /// Standard screen content padding
  static const EdgeInsets screenPadding =
      EdgeInsets.fromLTRB(16, 12, 16, bottomNavOffset);

  /// Standard screen horizontal gutter
  static const EdgeInsets screenHorizontal =
      EdgeInsets.symmetric(horizontal: 16);

  /// Standard card internal padding (16px)
  static const EdgeInsets cardPadding = EdgeInsets.all(16);

  /// Compact card internal padding (12px)
  static const EdgeInsets compactCardPadding = EdgeInsets.all(12);

  /// Pill / Chip internal padding
  static const EdgeInsets chipPadding =
      EdgeInsets.symmetric(horizontal: 10, vertical: 6);

  /// Button standard padding
  static const EdgeInsets buttonPadding =
      EdgeInsets.symmetric(horizontal: 16, vertical: 12);
}
