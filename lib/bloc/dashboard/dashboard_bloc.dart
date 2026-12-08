import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_event.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_state.dart';
import 'package:sms_mobile_gateway/models/gateway_metrics.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  DashboardBloc({
    required this.gatewayRepository,
  }) : super(const DashboardState()) {
    on<LoadDashboardEvent>(_onLoadDashboard);
    on<RefreshDashboardEvent>(_onRefreshDashboard);
    on<DashboardMetricsUpdatedEvent>(_onMetricsUpdated);
    on<DashboardLogsUpdatedEvent>(_onLogsUpdated);

    _metricsSubscription = gatewayRepository.watchMetrics().listen((metrics) {
      add(DashboardMetricsUpdatedEvent(metrics));
    });

    _logsSubscription = gatewayRepository.watchLogs().listen((logs) {
      add(DashboardLogsUpdatedEvent(logs));
    });
  }

  final GatewayRepository gatewayRepository;
  StreamSubscription? _metricsSubscription;
  StreamSubscription? _logsSubscription;

  Future<void> _onLoadDashboard(
    LoadDashboardEvent event,
    Emitter<DashboardState> emit,
  ) async {
    if (state.status == DashboardStatus.loading) return;
    emit(state.copyWith(status: DashboardStatus.loading));
    try {
      final results = await Future.wait([
        gatewayRepository.getMetrics(),
        gatewayRepository.getLogs(),
      ]);
      final metrics = results[0] as GatewayMetrics;
      final logs = results[1] as List<LogEntry>;

      emit(state.copyWith(
        status: DashboardStatus.success,
        metrics: metrics,
        recentLogs: logs.take(6).toList(),
      ));
    } catch (e) {
      emit(state.copyWith(
        status: DashboardStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onRefreshDashboard(
    RefreshDashboardEvent event,
    Emitter<DashboardState> emit,
  ) async {
    try {
      final results = await Future.wait([
        gatewayRepository.getMetrics(),
        gatewayRepository.getLogs(),
      ]);
      final metrics = results[0] as GatewayMetrics;
      final logs = results[1] as List<LogEntry>;

      emit(state.copyWith(
        status: DashboardStatus.success,
        metrics: metrics,
        recentLogs: logs.take(6).toList(),
      ));
    } catch (e) {
      emit(state.copyWith(
        status: DashboardStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  void _onMetricsUpdated(
    DashboardMetricsUpdatedEvent event,
    Emitter<DashboardState> emit,
  ) {
    emit(state.copyWith(metrics: event.metrics));
  }

  void _onLogsUpdated(
    DashboardLogsUpdatedEvent event,
    Emitter<DashboardState> emit,
  ) {
    emit(state.copyWith(recentLogs: event.logs.take(6).toList()));
  }

  @override
  Future<void> close() {
    _metricsSubscription?.cancel();
    _logsSubscription?.cancel();
    return super.close();
  }
}
