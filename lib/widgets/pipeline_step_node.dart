import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class PipelineStepNode extends StatelessWidget {
  const PipelineStepNode({
    super.key,
    required this.steps,
  });

  final List<PipelineStepItem> steps;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < steps.length; i++) ...[
              _buildStepItem(context, steps[i], i == steps.length - 1),
              if (i < steps.length - 1)
                _buildConnector(context, steps[i].isCompleted && steps[i + 1].isCompleted),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStepItem(
    BuildContext context,
    PipelineStepItem step,
    bool isLast,
  ) {
    Color iconBg;
    Color iconBorder;
    Color iconColor;

    if (step.isError) {
      iconBg = context.gateway.errorContainer;
      iconBorder = context.gateway.statusCritical;
      iconColor = context.gateway.statusCritical;
    } else if (step.isCompleted) {
      iconBg = const Color(0x1A60A5FA);
      iconBorder = const Color(0xFF60A5FA);
      iconColor = const Color(0xFF60A5FA);
    } else if (step.isCurrent) {
      iconBg = context.gateway.surfaceContainerHighest;
      iconBorder = context.gateway.primary;
      iconColor = context.gateway.primary;
    } else {
      iconBg = context.gateway.surfaceContainerLowest;
      iconBorder = context.gateway.outlineVariant;
      iconColor = context.gateway.outline;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: AppShapes.radius4,
            border: Border.all(color: iconBorder, width: 1.2),
          ),
          child: Center(
            child: step.isError
                ? Icon(Icons.close, size: 18, color: iconColor)
                : step.isCompleted
                    ? Icon(Icons.check, size: 18, color: iconColor)
                    : step.isCurrent
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(iconColor),
                            ),
                          )
                        : Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: iconColor,
                              shape: BoxShape.circle,
                            ),
                          ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          step.title,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: step.isCompleted || step.isCurrent
                ? context.gateway.primary
                : context.gateway.outline,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          step.timestamp,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 10,
            color: context.gateway.outline,
          ),
        ),
      ],
    );
  }

  Widget _buildConnector(BuildContext context, bool isCompleted) {
    return Container(
      width: 42,
      height: 2,
      margin: const EdgeInsets.fromLTRB(6, 18, 6, 0),
      color: isCompleted
          ? const Color(0xFF60A5FA)
          : context.gateway.outlineVariant,
    );
  }
}
