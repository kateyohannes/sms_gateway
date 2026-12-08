import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class TimelineItemWidget extends StatelessWidget {
  const TimelineItemWidget({
    super.key,
    required this.step,
    required this.isLast,
  });

  final TimelineStep step;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    Color iconColor;
    Color circleBorder;

    if (step.isError) {
      iconColor = context.gateway.statusCritical;
      circleBorder = context.gateway.statusCritical;
    } else if (step.isCompleted) {
      iconColor = const Color(0xFF60A5FA);
      circleBorder = const Color(0xFF60A5FA);
    } else {
      iconColor = context.gateway.outline;
      circleBorder = context.gateway.outlineVariant;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: circleBorder, width: 1.5),
                color: step.isError
                    ? context.gateway.errorContainer
                    : Colors.transparent,
              ),
              child: Center(
                child: step.isError
                    ? Icon(Icons.close, size: 12, color: iconColor)
                    : step.isCompleted
                        ? Icon(Icons.check, size: 13, color: iconColor)
                        : Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: iconColor,
                            ),
                          ),
              ),
            ),
            if (!isLast)
              Container(
                width: 1.5,
                height: 38,
                color: context.gateway.outlineVariant.withValues(alpha: 0.6),
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: step.isError
                        ? context.gateway.statusError
                        : context.gateway.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  step.timestamp,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    color: context.gateway.outline,
                  ),
                ),
                if (step.details != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    step.details!,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: context.gateway.statusError,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
