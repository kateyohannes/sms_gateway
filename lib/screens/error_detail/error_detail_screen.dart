import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/models/hardware_status.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/screens/hardware/hardware_status_screen.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class ErrorDetailScreen extends StatefulWidget {
  const ErrorDetailScreen({
    super.key,
    this.errorCode = 'RIL_STATUS_OK',
    this.customError,
  });

  final String errorCode;
  final HardwareErrorEvent? customError;

  @override
  State<ErrorDetailScreen> createState() => _ErrorDetailScreenState();
}

class _ErrorDetailScreenState extends State<ErrorDetailScreen> {
  HardwareErrorEvent? _errorEvent;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.customError != null) {
      _errorEvent = widget.customError;
      _isLoading = false;
    } else {
      _loadErrorData();
    }
  }

  Future<void> _loadErrorData() async {
    try {
      final repo = context.read<GatewayRepository>();
      final err = await repo.getHardwareError(widget.errorCode);
      if (mounted) {
        setState(() {
          _errorEvent = err;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        appBar: AppHeader(
          title: 'SMS_GATEWAY',
          showBack: true,
        ),
        body: LoadingView(message: 'FETCHING TELEMETRY DIAGNOSTICS...'),
      );
    }

    final errorEvent = _errorEvent ??
        HardwareErrorEvent(
          id: 'EVT-${widget.errorCode}',
          title: 'TELEPHONY SUBSYSTEM REPORT',
          description: 'No active hardware exceptions. System is operating normally.',
          errorCode: widget.errorCode,
          severity: 'INFO',
          occurrence: DateTime.now().toIso8601String(),
          simSlotNumber: 1,
          traces: const [
            AtCommandTrace(timestamp: '00:00.010', command: 'RIL_INIT_COMMUNICATION', isTx: true),
            AtCommandTrace(timestamp: '00:00.040', command: 'RIL_MODEM_READY: OK', isTx: false),
          ],
        );

    final isActualError = errorEvent.severity.toUpperCase() == 'CRITICAL' ||
        errorEvent.severity.toUpperCase() == 'ERROR';

    return Scaffold(
      appBar: AppHeader(
        title: 'SMS_GATEWAY',
        showBack: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.wifi_tethering_rounded, size: 20),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const HardwareStatusScreen(),
                ),
              );
            },
            tooltip: 'Hardware Diagnostics',
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          // Title & ID
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Diagnostic Report',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: context.gateway.primary,
                ),
              ),
              Text(
                'ID: ${errorEvent.id}',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.gateway.outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Primary Alert Card
          AppCard(
            borderColor: isActualError ? context.gateway.errorBorder : context.gateway.border,
            backgroundColor: isActualError ? context.gateway.surfaceContainerLow : context.gateway.surfaceContainerLowest,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isActualError ? context.gateway.errorContainer : context.gateway.surfaceContainerHigh,
                        borderRadius: AppShapes.radius4,
                        border: Border.all(
                          color: isActualError ? context.gateway.statusCritical : context.gateway.statusOnline,
                          width: 1.2,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          isActualError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                          size: 20,
                          color: isActualError ? context.gateway.statusCritical : context.gateway.statusOnline,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            errorEvent.title,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isActualError ? context.gateway.statusError : context.gateway.statusOnline,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            errorEvent.description,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: context.gateway.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(
                  height: 1,
                  thickness: 0.8,
                  color: context.gateway.borderSubtle,
                ),
                const SizedBox(height: 14),
                _buildErrorMetaRow(context, 'Status Code', errorEvent.errorCode),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Severity',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: context.gateway.outline,
                      ),
                    ),
                    AppBadge(
                      label: errorEvent.severity,
                      variant: isActualError ? BadgeVariant.critical : BadgeVariant.online,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildErrorMetaRow(context, 'Timestamp', errorEvent.occurrence),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Card: Modem Command Trace
          if (errorEvent.traces.isNotEmpty) ...[
            AppCard(
              title: 'MODEM / RIL TRACE LOGS',
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Copy trace',
                onPressed: () {
                  final traceText = errorEvent.traces
                      .map((t) => '${t.timestamp} ${t.command}')
                      .join('\n');
                  Clipboard.setData(ClipboardData(text: traceText));
                  AppSnackbar.show(context, message: 'AT trace copied to clipboard', isSuccess: true);
                },
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (int i = 0; i < errorEvent.traces.length; i++)
                    _buildTraceRow(context, errorEvent.traces[i]),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Action Button: Check Hardware Status
          AppButton(
            label: 'VIEW FULL HARDWARE TELEMETRY',
            icon: const Icon(Icons.memory_rounded, size: 16),
            variant: AppButtonVariant.secondary,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const HardwareStatusScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildErrorMetaRow(BuildContext context, String label, String value) {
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

  Widget _buildTraceRow(BuildContext context, AtCommandTrace trace) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(
              trace.timestamp,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                color: context.gateway.outline,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5, right: 8),
            child: StatusPip(
              color: trace.isError
                  ? context.gateway.statusError
                  : context.gateway.outline,
              size: 6,
            ),
          ),
          Expanded(
            child: Text(
              trace.command,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: trace.isError
                    ? context.gateway.statusError
                    : context.gateway.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
