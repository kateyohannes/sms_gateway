import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

enum AppButtonVariant { primary, secondary, danger, ghost }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = true,
    this.padding,
    this.height = 44,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final Widget? icon;
  final bool isLoading;
  final bool isFullWidth;
  final EdgeInsetsGeometry? padding;
  final double height;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Border? border;

    switch (variant) {
      case AppButtonVariant.primary:
        bg = context.gateway.primary;
        fg = context.gateway.onPrimary;
        border = null;
        break;
      case AppButtonVariant.secondary:
        bg = context.gateway.surfaceContainerHigh;
        fg = context.gateway.primary;
        border = Border.all(color: context.gateway.border, width: 1.0);
        break;
      case AppButtonVariant.danger:
        bg = context.gateway.errorContainer;
        fg = context.gateway.statusError;
        border = Border.all(color: context.gateway.errorBorder, width: 1.0);
        break;
      case AppButtonVariant.ghost:
        bg = Colors.transparent;
        fg = context.gateway.onSurfaceVariant;
        border = null;
        break;
    }

    final isEnabled = onPressed != null && !isLoading;

    final buttonContent = Container(
      height: height,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isEnabled ? bg : bg.withValues(alpha: 0.5),
        borderRadius: AppShapes.radius4,
        border: border,
      ),
      child: Center(
        child: isLoading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(fg),
                ),
              )
            : Row(
                mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    icon!,
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      color: isEnabled ? fg : fg.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
      ),
    );

    if (isFullWidth) {
      return InkWell(
        onTap: isEnabled ? onPressed : null,
        borderRadius: AppShapes.radius4,
        child: buttonContent,
      );
    }

    return InkWell(
      onTap: isEnabled ? onPressed : null,
      borderRadius: AppShapes.radius4,
      child: buttonContent,
    );
  }
}
