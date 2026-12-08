import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_bloc.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_event.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_state.dart';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/screens/pipeline/request_detail_screen.dart';
import 'package:sms_mobile_gateway/screens/sms/send_test_sms_sheet.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/empty_state.dart';
import 'package:sms_mobile_gateway/widgets/error_state.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';
import 'package:sms_mobile_gateway/widgets/pipeline_step_node.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class PipelineScreen extends StatelessWidget {
  const PipelineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(
        title: 'SMS_GATEWAY',
        statusText: 'ONLINE',
        isLive: true,
        showBack: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.gateway.primary,
        foregroundColor: context.gateway.onPrimary,
        shape: const RoundedRectangleBorder(borderRadius: AppShapes.radius4),
        icon: const Icon(Icons.send_rounded, size: 16),
        label: Text(
          'SEND TEST SMS',
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        onPressed: () => SendTestSmsSheet.show(context),
      ),
      body: BlocConsumer<PipelineBloc, PipelineState>(
        listener: (context, state) {
          if (state.feedbackMessage != null) {
            AppSnackbar.show(context, message: state.feedbackMessage!, isSuccess: true);
          }
          if (state.errorMessage != null) {
            AppSnackbar.show(context, message: state.errorMessage!, isError: true);
          }
        },
        builder: (context, state) {
          if (state.status == PipelineStateStatus.loading && state.requests.isEmpty) {
            return const LoadingView(message: 'FETCHING PIPELINE TRANSACTIONS...');
          }

          if (state.status == PipelineStateStatus.failure && state.requests.isEmpty) {
            return ErrorState(
              message: state.errorMessage ?? 'Pipeline failure',
              onRetry: () => context.read<PipelineBloc>().add(const LoadPipelineRequestsEvent()),
            );
          }

          final activeReq = state.selectedRequest ?? (state.requests.isNotEmpty ? state.requests.first : null);

          if (activeReq == null) {
            return const EmptyState(
              title: 'NO ACTIVE TRANSACTIONS',
              description: 'Send a test SMS to start tracing the real-time pipeline.',
              icon: Icons.hub_outlined,
            );
          }

          return ListView(
            padding: AppSpacing.screenPadding,
            children: [
              // Title & Request ID
              Text(
                'Real-time Request Pipeline',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: context.gateway.primary,
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RequestDetailScreen(request: activeReq),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Text(
                      'req_id: ${activeReq.id}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 13,
                        color: context.gateway.outline,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: context.gateway.outline,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Badges: ENV & LATENCY
              Row(
                children: [
                  AppBadge(
                    label: 'ENV: ${activeReq.env}',
                    variant: BadgeVariant.tag,
                  ),
                  const SizedBox(width: 8),
                  AppBadge(
                    label: 'LATENCY: ${activeReq.totalLatency}',
                    variant: BadgeVariant.tag,
                  ),
                  const Spacer(),
                  // View full detail button
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => RequestDetailScreen(request: activeReq),
                        ),
                      );
                    },
                    icon: const Icon(Icons.receipt_long_outlined, size: 14),
                    label: Text(
                      'Full Detail',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Pipeline Visualizer Stepper Card
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                child: PipelineStepNode(steps: activeReq.pipelineSteps),
              ),
              const SizedBox(height: 18),

              // Card: Live Payload Trace
              AppCard(
                title: 'LIVE PAYLOAD TRACE',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.filter_list_rounded, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Filter trace',
                      onPressed: () {},
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: 'Copy trace',
                      onPressed: () {
                        final traceText = activeReq.traceLogs
                            .map((t) => '${t.timestamp} ${t.tag} ${t.message}')
                            .join('\n');
                        Clipboard.setData(ClipboardData(text: traceText));
                        AppSnackbar.show(context, message: 'Payload trace copied', isSuccess: true);
                      },
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  children: [
                    for (int i = 0; i < activeReq.traceLogs.length; i++)
                      _buildTraceRow(context, activeReq.traceLogs[i]),
                  ],
                ),
              ),
              const SizedBox(height: 80), // Extra space for FAB
            ],
          );
        },
      ),
    );
  }

  Widget _buildTraceRow(BuildContext context, PipelineTraceItem item) {
    Color pipColor = const Color(0xFF4ADE80);
    if (item.isError) {
      pipColor = context.gateway.statusError;
    } else if (item.tag == '[RTE]' || item.tag == '[NET]') {
      pipColor = const Color(0xFF60A5FA);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(
              item.timestamp,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                color: context.gateway.outline,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 8),
            child: StatusPip(color: pipColor, size: 6),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: '${item.tag} ',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: (item.tag == '[RTE]' || item.tag == '[NET]')
                          ? const Color(0xFF60A5FA)
                          : context.gateway.primary,
                    ),
                  ),
                  TextSpan(
                    text: item.message,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      color: (item.tag == '[RTE]' || item.tag == '[NET]')
                          ? const Color(0xFF60A5FA)
                          : context.gateway.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
