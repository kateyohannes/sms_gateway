import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';

class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({
    super.key,
    this.request,
  });

  final ApiRequestItem? request;

  @override
  Widget build(BuildContext context) {
    final req = request ??
        const ApiRequestItem(
          id: 'req_8f9b2c',
          method: 'POST',
          path: '/api/v1/sms',
          statusCode: 200,
          statusText: '200 OK',
          rawPayload: '{\n  "to": "+251911XXXXXX",\n  "message": "Your verification code is 482910.",\n  "callback_url": "https://api.client.com/webhook/sms",\n  "priority": "high"\n}',
          timestamp: '05:21:43.218',
          clientIp: '192.168.1.45',
          authType: 'Bearer Token',
          env: 'PROD',
          totalLatency: '124ms',
          breakdown: LatencyBreakdown(
            queueMs: 12,
            validationMs: 2,
            routingMs: 14,
            modemMs: 96,
          ),
        );

    return Scaffold(
      appBar: AppHeader(
        title: 'SMS_GATEWAY',
        showBack: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.wifi_tethering_rounded, size: 20),
            onPressed: () {},
            tooltip: 'Live connection',
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          // Screen Title & Subtitle
          Text(
            'Request Detail',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: context.gateway.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Detailed view of API transaction events.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: context.gateway.outline,
            ),
          ),
          const SizedBox(height: 16),

          // Card: Method, Endpoint & Status Code
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: context.gateway.surfaceContainerHighest,
                        borderRadius: AppShapes.radius2,
                      ),
                      child: Text(
                        req.method,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.gateway.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        req.path,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: context.gateway.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppBadge(
                  label: req.statusText,
                  variant: req.statusCode == 200
                      ? BadgeVariant.success
                      : BadgeVariant.failed,
                  showPip: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Card: Raw Payload
          AppCard(
            title: 'RAW PAYLOAD',
            trailing: IconButton(
              icon: const Icon(Icons.copy_rounded, size: 16),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'Copy payload',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: req.rawPayload));
                AppSnackbar.show(context, message: 'Payload copied to clipboard', isSuccess: true);
              },
            ),
            padding: const EdgeInsets.all(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.gateway.surfaceContainerLowest,
                borderRadius: AppShapes.radius2,
              ),
              child: Text(
                req.rawPayload,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  height: 1.5,
                  color: context.gateway.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Card: Metadata
          AppCard(
            title: 'METADATA',
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: [
                _buildMetadataRow(context, 'Request ID', req.id),
                const Divider(height: 18),
                _buildMetadataRow(context, 'Timestamp', req.timestamp),
                const Divider(height: 18),
                _buildMetadataRow(context, 'Client IP', req.clientIp),
                const Divider(height: 18),
                _buildMetadataRow(context, 'Auth', req.authType),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Card: Latency Breakdown
          AppCard(
            title: 'LATENCY BREAKDOWN',
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              children: [
                _buildLatencyItem(
                  context,
                  label: 'Queue',
                  durationMs: req.breakdown.queueMs,
                  totalMs: req.breakdown.totalMs,
                ),
                const SizedBox(height: 12),
                _buildLatencyItem(
                  context,
                  label: 'Validation',
                  durationMs: req.breakdown.validationMs,
                  totalMs: req.breakdown.totalMs,
                ),
                const SizedBox(height: 12),
                _buildLatencyItem(
                  context,
                  label: 'Routing',
                  durationMs: req.breakdown.routingMs,
                  totalMs: req.breakdown.totalMs,
                ),
                const SizedBox(height: 12),
                _buildLatencyItem(
                  context,
                  label: 'Modem AT Handshake',
                  durationMs: req.breakdown.modemMs,
                  totalMs: req.breakdown.totalMs,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataRow(BuildContext context, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            color: context.gateway.outline,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.gateway.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildLatencyItem(
    BuildContext context, {
    required String label,
    required int durationMs,
    required int totalMs,
  }) {
    final fraction = totalMs > 0 ? (durationMs / totalMs).clamp(0.05, 1.0) : 0.1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.gateway.onSurface,
              ),
            ),
            Text(
              '${durationMs}ms',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.gateway.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 4,
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.gateway.surfaceContainerHighest,
            borderRadius: AppShapes.radius2,
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: fraction,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF60A5FA),
                borderRadius: AppShapes.radius2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
