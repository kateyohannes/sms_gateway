import 'package:flutter/material.dart';

import 'package:sms_mobile_gateway/theme/app_colors.dart';

@immutable
class GatewayColors extends ThemeExtension<GatewayColors> {
  const GatewayColors({
    required this.background,
    required this.surface,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
    required this.border,
    required this.borderSubtle,
    required this.primary,
    required this.onPrimary,
    required this.statusOnline,
    required this.statusSuccess,
    required this.statusInfo,
    required this.statusWarning,
    required this.statusError,
    required this.statusCritical,
    required this.statusLilac,
    required this.errorContainer,
    required this.errorBorder,
    required this.terminalBackground,
    required this.terminalCard,
    required this.terminalPrompt,
    required this.terminalCursor,
  });

  final Color background;
  final Color surface;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color outlineVariant;
  final Color border;
  final Color borderSubtle;
  final Color primary;
  final Color onPrimary;
  final Color statusOnline;
  final Color statusSuccess;
  final Color statusInfo;
  final Color statusWarning;
  final Color statusError;
  final Color statusCritical;
  final Color statusLilac;
  final Color errorContainer;
  final Color errorBorder;
  final Color terminalBackground;
  final Color terminalCard;
  final Color terminalPrompt;
  final Color terminalCursor;

  static const dark = GatewayColors(
    background: AppColors.background,
    surface: AppColors.surface,
    surfaceContainerLowest: AppColors.surfaceContainerLowest,
    surfaceContainerLow: AppColors.surfaceContainerLow,
    surfaceContainer: AppColors.surfaceContainer,
    surfaceContainerHigh: AppColors.surfaceContainerHigh,
    surfaceContainerHighest: AppColors.surfaceContainerHighest,
    onSurface: AppColors.onSurface,
    onSurfaceVariant: AppColors.onSurfaceVariant,
    outline: AppColors.outline,
    outlineVariant: AppColors.outlineVariant,
    border: AppColors.border,
    borderSubtle: AppColors.borderSubtle,
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    statusOnline: AppColors.statusOnline,
    statusSuccess: AppColors.statusSuccess,
    statusInfo: AppColors.statusInfo,
    statusWarning: AppColors.statusWarning,
    statusError: AppColors.statusError,
    statusCritical: AppColors.statusCritical,
    statusLilac: AppColors.statusLilac,
    errorContainer: AppColors.errorContainer,
    errorBorder: AppColors.errorBorder,
    terminalBackground: AppColors.terminalBackground,
    terminalCard: AppColors.terminalCard,
    terminalPrompt: AppColors.terminalPrompt,
    terminalCursor: AppColors.terminalCursor,
  );

  @override
  GatewayColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceContainerLowest,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerHigh,
    Color? surfaceContainerHighest,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? outline,
    Color? outlineVariant,
    Color? border,
    Color? borderSubtle,
    Color? primary,
    Color? onPrimary,
    Color? statusOnline,
    Color? statusSuccess,
    Color? statusInfo,
    Color? statusWarning,
    Color? statusError,
    Color? statusCritical,
    Color? statusLilac,
    Color? errorContainer,
    Color? errorBorder,
    Color? terminalBackground,
    Color? terminalCard,
    Color? terminalPrompt,
    Color? terminalCursor,
  }) {
    return GatewayColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceContainerLowest:
          surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerHigh:
          surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceContainerHighest:
          surfaceContainerHighest ?? this.surfaceContainerHighest,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      outline: outline ?? this.outline,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      statusOnline: statusOnline ?? this.statusOnline,
      statusSuccess: statusSuccess ?? this.statusSuccess,
      statusInfo: statusInfo ?? this.statusInfo,
      statusWarning: statusWarning ?? this.statusWarning,
      statusError: statusError ?? this.statusError,
      statusCritical: statusCritical ?? this.statusCritical,
      statusLilac: statusLilac ?? this.statusLilac,
      errorContainer: errorContainer ?? this.errorContainer,
      errorBorder: errorBorder ?? this.errorBorder,
      terminalBackground: terminalBackground ?? this.terminalBackground,
      terminalCard: terminalCard ?? this.terminalCard,
      terminalPrompt: terminalPrompt ?? this.terminalPrompt,
      terminalCursor: terminalCursor ?? this.terminalCursor,
    );
  }

  @override
  GatewayColors lerp(covariant ThemeExtension<GatewayColors>? other, double t) {
    if (other is! GatewayColors) return this;
    return GatewayColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceContainerLowest:
          Color.lerp(surfaceContainerLowest, other.surfaceContainerLowest, t)!,
      surfaceContainerLow:
          Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainer:
          Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceContainerHigh:
          Color.lerp(surfaceContainerHigh, other.surfaceContainerHigh, t)!,
      surfaceContainerHighest:
          Color.lerp(surfaceContainerHighest, other.surfaceContainerHighest, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant:
          Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineVariant: Color.lerp(outlineVariant, other.outlineVariant, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      statusOnline: Color.lerp(statusOnline, other.statusOnline, t)!,
      statusSuccess: Color.lerp(statusSuccess, other.statusSuccess, t)!,
      statusInfo: Color.lerp(statusInfo, other.statusInfo, t)!,
      statusWarning: Color.lerp(statusWarning, other.statusWarning, t)!,
      statusError: Color.lerp(statusError, other.statusError, t)!,
      statusCritical: Color.lerp(statusCritical, other.statusCritical, t)!,
      statusLilac: Color.lerp(statusLilac, other.statusLilac, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      errorBorder: Color.lerp(errorBorder, other.errorBorder, t)!,
      terminalBackground:
          Color.lerp(terminalBackground, other.terminalBackground, t)!,
      terminalCard: Color.lerp(terminalCard, other.terminalCard, t)!,
      terminalPrompt: Color.lerp(terminalPrompt, other.terminalPrompt, t)!,
      terminalCursor: Color.lerp(terminalCursor, other.terminalCursor, t)!,
    );
  }
}

extension GatewayThemeContext on BuildContext {
  GatewayColors get gateway => Theme.of(this).extension<GatewayColors>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
}
