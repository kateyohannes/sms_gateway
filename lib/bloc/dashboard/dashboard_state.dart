import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/gateway_metrics.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';

enum DashboardStatus { initial, loading, success, failure }

class DashboardState extends Equatable {
  const DashboardState({
    this.status = DashboardStatus.initial,
    this.metrics,
    this.recentLogs = const [],
    this.errorMessage,
  });

  final DashboardStatus status;
  final GatewayMetrics? metrics;
  final List<LogEntry> recentLogs;
  final String? errorMessage;

  DashboardState copyWith({
    DashboardStatus? status,
    GatewayMetrics? metrics,
    List<LogEntry>? recentLogs,
    String? errorMessage,
  }) {
    return DashboardState(
      status: status ?? this.status,
      metrics: metrics ?? this.metrics,
      recentLogs: recentLogs ?? this.recentLogs,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, metrics, recentLogs, errorMessage];
}
