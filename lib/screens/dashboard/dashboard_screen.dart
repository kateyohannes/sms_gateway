import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_event.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_state.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/screens/error_detail/error_detail_screen.dart';
import 'package:sms_mobile_gateway/screens/pipeline/pipeline_screen.dart';
import 'package:sms_mobile_gateway/screens/sms/send_test_sms_sheet.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/blip_cursor.dart';
import 'package:sms_mobile_gateway/widgets/error_state.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';
import 'package:sms_mobile_gateway/widgets/metric_card.dart';
import 'package:sms_mobile_gateway/widgets/sms_permission_banner.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    this.onNavigateTab,
  });

  final ValueChanged<int>? onNavigateTab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(
        title: 'SMS_GATEWAY',
        statusText: 'ONLINE',
        isLive: true,
      ),
      body: BlocBuilder<DashboardBloc, DashboardState>(
        builder: (context, state) {
          if (state.status == DashboardStatus.loading && state.metrics == null) {
            return const LoadingView(message: 'INITIALIZING GATEWAY TELEMETRY...');
          }

          if (state.status == DashboardStatus.failure && state.metrics == null) {
            return ErrorState(
              message: state.errorMessage ?? 'Failed to connect to gateway',
              onRetry: () => context.read<DashboardBloc>().add(const LoadDashboardEvent()),
            );
          }

          final metrics = state.metrics;
          if (metrics == null) {
            return const LoadingView();
          }

          return RefreshIndicator(
            color: context.gateway.primary,
            backgroundColor: context.gateway.surfaceContainerHigh,
            onRefresh: () async {
              context.read<DashboardBloc>().add(const RefreshDashboardEvent());
            },
            child: ListView(
              padding: AppSpacing.screenPadding,
              children: [
                // Native SMS Permission Status Banner
                const SmsPermissionBanner(compact: false),

                // Metric 1: SMS Sent Today
                MetricCard(
                  label: 'SMS Sent Today',
                  value: '${metrics.smsSentToday}',
                  badgeText: metrics.smsSentGrowth,
                  badgeColor: context.gateway.statusOnline,
                  onTap: () => onNavigateTab?.call(2), // Jump to SMS tab
                ),
                const SizedBox(height: 12),

                // Metric 2: Delivery Rate
                MetricCard(
                  label: 'Delivery Rate',
                  value: '${metrics.deliveryRate}%',
                  onTap: () => onNavigateTab?.call(2), // Jump to SMS tab
                ),
                const SizedBox(height: 12),

                // Metric 3: Throughput
                MetricCard(
                  label: 'Throughput',
                  value: metrics.throughputUnit,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PipelineScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),

                // Card: Recent Activity Log
                AppCard(
                  title: 'RECENT ACTIVITY_LOG',
                  showTerminalDots: true,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.recentLogs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24.0),
                          child: Center(
                            child: Text(
                              'NO RECENT ACTIVITY RECORDED',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: context.gateway.outline,
                              ),
                            ),
                          ),
                        )
                      else ...[
                        for (int i = 0; i < state.recentLogs.length; i++)
                          _buildActivityItem(
                            context,
                            state.recentLogs[i],
                            isLast: i == state.recentLogs.length - 1,
                          ),
                      ],
                      const SizedBox(height: 8),
                      // Terminal Blinking Cursor
                      const Row(
                        children: [
                          BlipCursor(width: 8, height: 14),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Fast Action: Pipeline Tracing & Send Test SMS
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
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.hub_outlined, size: 16),
                          label: const Text('View Pipeline'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const PipelineScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.send_rounded, size: 15),
                          label: const Text('Send Test SMS'),
                          onPressed: () {
                            SendTestSmsSheet.show(context);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildActivityItem(
    BuildContext context,
    LogEntry log, {
    required bool isLast,
  }) {
    Color pipColor;
    if (log.isError) {
      pipColor = context.gateway.statusError;
    } else if (log.level == LogLevel.delivery || log.level == LogLevel.sent) {
      pipColor = context.gateway.statusOnline;
    } else {
      pipColor = context.gateway.statusInfo;
    }

    return InkWell(
      onTap: () {
        if (log.isError) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const ErrorDetailScreen(),
            ),
          );
        } else {
          onNavigateTab?.call(1); // Jump to Terminal
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '[${log.timestamp}]',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                color: context.gateway.outline,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: StatusPip(
                color: pipColor,
                size: 6,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: '${log.message} ',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        color: log.isError
                            ? context.gateway.statusError
                            : context.gateway.onSurface,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (log.timeAgo != null)
                      TextSpan(
                        text: log.timeAgo,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          color: context.gateway.outline,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
