import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/gateway_metrics.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';

abstract class DashboardEvent extends Equatable {
  const DashboardEvent();

  @override
  List<Object?> get props => [];
}

class LoadDashboardEvent extends DashboardEvent {
  const LoadDashboardEvent();
}

class RefreshDashboardEvent extends DashboardEvent {
  const RefreshDashboardEvent();
}

class DashboardMetricsUpdatedEvent extends DashboardEvent {
  const DashboardMetricsUpdatedEvent(this.metrics);
  final GatewayMetrics metrics;

  @override
  List<Object?> get props => [metrics];
}

class DashboardLogsUpdatedEvent extends DashboardEvent {
  const DashboardLogsUpdatedEvent(this.logs);
  final List<LogEntry> logs;

  @override
  List<Object?> get props => [logs];
}
