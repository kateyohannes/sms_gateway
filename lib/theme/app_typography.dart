import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

abstract final class AppTypography {
  // ─────────────────────────────────────────────
  // Font Family Names
  // ─────────────────────────────────────────────
  static const String uiFontFamily = 'Inter';
  static const String monoFontFamily = 'JetBrains Mono';

  // ─────────────────────────────────────────────
  // UI Typography (Inter)
  // ─────────────────────────────────────────────

  /// 24px / w600 - Screen titles, primary hero headings
  static TextStyle headlineLg(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 32 / 24,
        letterSpacing: -0.48,
        color: color ?? context.gateway.onSurface,
      );

  /// 18px / w600 - Section headers, card titles
  static TextStyle headlineMd(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 24 / 18,
        letterSpacing: -0.18,
        color: color ?? context.gateway.onSurface,
      );

  /// 16px / w600 - Sub-headings, dialog titles
  static TextStyle titleSm(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 22 / 16,
        color: color ?? context.gateway.onSurface,
      );

  /// 14px / w400 - Main body copy, explanations
  static TextStyle bodyMd(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: color ?? context.gateway.onSurfaceVariant,
      );

  /// 12px / w400 - Compact body text, muted explanations
  static TextStyle bodySm(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 18 / 12,
        color: color ?? context.gateway.outline,
      );

  /// 14px / w600 - Button labels, active chips
  static TextStyle button(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 18 / 14,
        letterSpacing: 0.2,
        color: color ?? context.gateway.onPrimary,
      );

  /// 11px / w600 - UI Badges, small status pill text
  static TextStyle badge(BuildContext context, {Color? color}) =>
      GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 14 / 11,
        letterSpacing: 0.3,
        color: color ?? context.gateway.onSurface,
      );

  // ─────────────────────────────────────────────
  // Technical / Data Typography (JetBrains Mono)
  // ─────────────────────────────────────────────

  /// 28px / w700 - Large numerical metric counter
  static TextStyle monoMetric(BuildContext context, {Color? color}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.5,
        color: color ?? context.gateway.primary,
      );

  /// 20px / w600 - Recipient phone number display
  static TextStyle monoHeader(BuildContext context, {Color? color}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        letterSpacing: 0.5,
        color: color ?? context.gateway.primary,
      );

  /// 13px / w400 - Terminal logs, raw JSON payloads, AT commands
  static TextStyle monoCode(BuildContext context, {Color? color}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 20 / 13,
        letterSpacing: -0.1,
        color: color ?? context.gateway.onSurface,
      );

  /// 11px / w500 - Technical labels, timestamps, parameter keys (uppercase)
  static TextStyle monoLabel(BuildContext context, {Color? color}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 16 / 11,
        letterSpacing: 0.55,
        color: color ?? context.gateway.outline,
      );

  /// 12px / w500 - Monospaced status tag/pill (e.g. DELIVERED, FAILED)
  static TextStyle monoStatus(BuildContext context, {Color? color}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.4,
        color: color ?? context.gateway.statusSuccess,
      );
}
