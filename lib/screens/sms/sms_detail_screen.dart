import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_state.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/screens/error_detail/error_detail_screen.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/timeline_item_widget.dart';

class SmsDetailScreen extends StatelessWidget {
  const SmsDetailScreen({
    super.key,
    required this.message,
  });

  final SmsMessage message;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SmsBloc, SmsState>(
      builder: (context, state) {
        final currentMsg = state.selectedMessage ?? message;

        return Scaffold(
          appBar: AppHeader(
            title: 'SMS_GATEWAY',
            showBack: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.wifi_tethering_rounded, size: 20),
                onPressed: () {},
                tooltip: 'Live Telemetry',
              ),
            ],
          ),
          body: ListView(
            padding: AppSpacing.screenPadding,
            children: [
              // Screen Title & Status Pill
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'SMS Detail',
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: context.gateway.primary,
                    ),
                  ),
                  AppBadge(
                    label: 'Status: ${currentMsg.status.label.toUpperCase()}',
                    variant: currentMsg.status == SmsStatus.delivered
                        ? BadgeVariant.delivered
                        : currentMsg.status == SmsStatus.failed
                            ? BadgeVariant.failed
                            : BadgeVariant.info,
                    showCheck: currentMsg.status == SmsStatus.delivered,
                    showCross: currentMsg.status == SmsStatus.failed,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Card: Recipient
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RECIPIENT',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: context.gateway.outline,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      currentMsg.recipient,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: context.gateway.primary,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: context.gateway.surfaceContainerLowest,
                        borderRadius: AppShapes.radius2,
                      ),
                      child: Text(
                        '"${currentMsg.body}"',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: context.gateway.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card: Technical Specs
              AppCard(
                title: 'Technical Specs',
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSpecField(
                      context,
                      label: 'MESSAGE ID',
                      value: currentMsg.id,
                      copyable: true,
                    ),
                    const SizedBox(height: 12),
                    _buildSpecField(
                      context,
                      label: 'SIM USED',
                      value: currentMsg.simUsed,
                    ),
                    const SizedBox(height: 12),
                    _buildSpecField(
                      context,
                      label: 'MODEM LATENCY',
                      value: currentMsg.modemLatency,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card: Delivery Timeline
              AppCard(
                title: 'Delivery Timeline',
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: Column(
                  children: [
                    for (int i = 0; i < currentMsg.timeline.length; i++)
                      TimelineItemWidget(
                        step: currentMsg.timeline[i],
                        isLast: i == currentMsg.timeline.length - 1,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Actions: Retry / Error Diagnostic
              if (currentMsg.status == SmsStatus.failed) ...[
                AppButton(
                  label: 'RETRY SMS VIA SIM 1',
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  variant: AppButtonVariant.primary,
                  onPressed: () {
                    context.read<SmsBloc>().add(ResendSmsRequestedEvent(currentMsg.id));
                  },
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: 'VIEW ERROR DETAIL & TRACE',
                  icon: const Icon(Icons.warning_amber_rounded, size: 16),
                  variant: AppButtonVariant.danger,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ErrorDetailScreen(
                          errorCode: currentMsg.errorCode ?? 'ERR_MODEM_04',
                        ),
                      ),
                    );
                  },
                ),
              ] else ...[
                AppButton(
                  label: 'COPY MESSAGE DETAILS',
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  variant: AppButtonVariant.secondary,
                  onPressed: () {
                    final data = 'ID: ${currentMsg.id}\nTo: ${currentMsg.recipient}\nStatus: ${currentMsg.status.label}\nSIM: ${currentMsg.simUsed}\nLatency: ${currentMsg.modemLatency}\nBody: ${currentMsg.body}';
                    Clipboard.setData(ClipboardData(text: data));
                    AppSnackbar.show(context, message: 'Message metadata copied', isSuccess: true);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSpecField(
    BuildContext context, {
    required String label,
    required String value,
    bool copyable = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: context.gateway.outline,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.gateway.surfaceContainerLowest,
            borderRadius: AppShapes.radius2,
            border: Border.all(
              color: context.gateway.border,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                value,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.gateway.primary,
                ),
              ),
              if (copyable)
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: value));
                    AppSnackbar.show(context, message: 'Copied $value', isSuccess: true);
                  },
                  child: Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: context.gateway.outline,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
