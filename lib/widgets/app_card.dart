import 'package:flutter/material.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/app_typography.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.title,
    this.titleWidget,
    this.trailing,
    this.showTerminalDots = false,
    this.padding,
    this.headerPadding,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
  });

  final Widget child;
  final String? title;
  final Widget? titleWidget;
  final Widget? trailing;
  final bool showTerminalDots;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? headerPadding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final cardBg = backgroundColor ?? context.gateway.surfaceContainerLow;
    final borderC = borderColor ?? context.gateway.border;

    final hasHeader = title != null || titleWidget != null || showTerminalDots || trailing != null;

    final cardContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasHeader)
          Container(
            padding: headerPadding ??
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.gateway.surfaceContainer,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppShapes.r4),
                topRight: Radius.circular(AppShapes.r4),
              ),
              border: Border(
                bottom: BorderSide(color: borderC, width: 0.8),
              ),
            ),
            child: Row(
              children: [
                if (titleWidget != null)
                  Expanded(child: titleWidget!)
                else if (title != null)
                  Expanded(
                    child: Text(
                      title!,
                      style: AppTypography.monoLabel(context).copyWith(
                        color: context.gateway.onSurfaceVariant,
                        letterSpacing: 0.6,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (showTerminalDots) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE06C75).withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFF98C379).withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFF61AFEF).withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ],
                if (trailing != null) ...[
                  if (showTerminalDots) const SizedBox(width: 10),
                  trailing!,
                ],
              ],
            ),
          ),
        Padding(
          padding: padding ?? AppSpacing.cardPadding,
          child: child,
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: AppShapes.radius4,
        border: Border.all(color: borderC, width: 1.0),
      ),
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: AppShapes.radius4,
                child: cardContent,
              ),
            )
          : cardContent,
    );
  }
}
