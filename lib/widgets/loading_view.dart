import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({
    super.key,
    this.message = 'INITIALIZING TELEMETRY STREAM...',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.gateway.surfaceContainerLow,
                borderRadius: AppShapes.radius4,
                border: Border.all(
                  color: context.gateway.border,
                  width: 1,
                ),
              ),
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(context.gateway.primary),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: context.gateway.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
