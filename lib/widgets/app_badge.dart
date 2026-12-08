import 'package:flutter/material.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_typography.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

enum BadgeVariant {
  online,
  live,
  success,
  delivered,
  processing,
  failed,
  critical,
  warning,
  info,
  tag,
  inactive,
}

class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.variant = BadgeVariant.tag,
    this.showPip = false,
    this.showCheck = false,
    this.showCross = false,
    this.isAnimated = false,
    this.customBgColor,
    this.customTextColor,
  });

  final String label;
  final BadgeVariant variant;
  final bool showPip;
  final bool showCheck;
  final bool showCross;
  final bool isAnimated;
  final Color? customBgColor;
  final Color? customTextColor;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color text;
    Color pipColor;

    switch (variant) {
      case BadgeVariant.online:
      case BadgeVariant.live:
      case BadgeVariant.success:
      case BadgeVariant.delivered:
        bg = const Color(0x1A4ADE80);
        text = const Color(0xFF4ADE80);
        pipColor = const Color(0xFF4ADE80);
        break;
      case BadgeVariant.processing:
        bg = const Color(0x1A60A5FA);
        text = const Color(0xFF60A5FA);
        pipColor = const Color(0xFF60A5FA);
        break;
      case BadgeVariant.warning:
        bg = const Color(0x26FBBF24);
        text = const Color(0xFFFBBF24);
        pipColor = const Color(0xFFFBBF24);
        break;
      case BadgeVariant.failed:
      case BadgeVariant.critical:
        bg = const Color(0x29FFB4AB);
        text = const Color(0xFFFFB4AB);
        pipColor = const Color(0xFFFFB4AB);
        break;
      case BadgeVariant.info:
        bg = const Color(0x1A60A5FA);
        text = const Color(0xFF60A5FA);
        pipColor = const Color(0xFF60A5FA);
        break;
      case BadgeVariant.inactive:
        bg = const Color(0x1A8E9192);
        text = const Color(0xFF8E9192);
        pipColor = const Color(0xFF8E9192);
        break;
      case BadgeVariant.tag:
        bg = context.gateway.surfaceContainerHighest;
        text = context.gateway.onSurfaceVariant;
        pipColor = context.gateway.outline;
        break;
    }

    if (customBgColor != null) bg = customBgColor!;
    if (customTextColor != null) text = customTextColor!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppShapes.radius4,
        border: Border.all(
          color: text.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showPip) ...[
            StatusPip(
              color: pipColor,
              size: 6,
              isAnimated: isAnimated,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: AppTypography.monoStatus(context, color: text).copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (showCheck) ...[
            const SizedBox(width: 4),
            Icon(Icons.check, size: 12, color: text),
          ],
          if (showCross) ...[
            const SizedBox(width: 4),
            Icon(Icons.close, size: 12, color: text),
          ],
        ],
      ),
    );
  }
}
