import 'package:flutter/material.dart';

abstract final class AppShapes {
  // ─────────────────────────────────────────────
  // Border Radius Constants (4px Soft Technical System)
  // ─────────────────────────────────────────────

  /// 2px radius
  static const double r2 = 2.0;

  /// 4px radius - Default for buttons, inputs, cards, chips
  static const double r4 = 4.0;

  /// 6px radius
  static const double r6 = 6.0;

  /// 8px radius - Modals, dialogs, bottom sheets
  static const double r8 = 8.0;

  /// Fully circular
  static const double circular = 9999.0;

  // ─────────────────────────────────────────────
  // BorderRadius Shapes
  // ─────────────────────────────────────────────

  static const BorderRadius radius2 = BorderRadius.all(Radius.circular(r2));
  static const BorderRadius radius4 = BorderRadius.all(Radius.circular(r4));
  static const BorderRadius radius6 = BorderRadius.all(Radius.circular(r6));
  static const BorderRadius radius8 = BorderRadius.all(Radius.circular(r8));
  static const BorderRadius radiusCircular = BorderRadius.all(Radius.circular(circular));

  // ─────────────────────────────────────────────
  // RoundedRectangleBorder Presets
  // ─────────────────────────────────────────────

  static const RoundedRectangleBorder shape2 = RoundedRectangleBorder(
    borderRadius: radius2,
  );

  static const RoundedRectangleBorder shape4 = RoundedRectangleBorder(
    borderRadius: radius4,
  );

  static const RoundedRectangleBorder shape8 = RoundedRectangleBorder(
    borderRadius: radius8,
  );
}
