import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_event.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_state.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';

class TerminalBloc extends Bloc<TerminalEvent, TerminalState> {
  TerminalBloc({
    required this.gatewayRepository,
  }) : super(const TerminalState()) {
    on<LoadTerminalLogsEvent>(_onLoadLogs);
    on<FilterTerminalLogsEvent>(_onFilterLogs);
    on<SubmitTerminalCommandEvent>(_onSubmitCommand);
    on<ClearTerminalLogsEvent>(_onClearLogs);
    on<ToggleTerminalPauseEvent>(_onTogglePause);
    on<TerminalLogsReceivedEvent>(_onLogsReceived);

    _logsSubscription = gatewayRepository.watchLogs().listen((logs) {
      if (!state.isPaused) {
        add(TerminalLogsReceivedEvent(logs));
      }
    });
  }

  final GatewayRepository gatewayRepository;
  StreamSubscription? _logsSubscription;

  Future<void> _onLoadLogs(
    LoadTerminalLogsEvent event,
    Emitter<TerminalState> emit,
  ) async {
    emit(state.copyWith(status: TerminalStatus.loading));
    try {
      final logs = await gatewayRepository.getLogs();
      final filtered = _filterLogsList(logs, state.activeFilter);
      emit(state.copyWith(
        status: TerminalStatus.success,
        allLogs: logs,
        filteredLogs: filtered,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: TerminalStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  void _onFilterLogs(
    FilterTerminalLogsEvent event,
    Emitter<TerminalState> emit,
  ) {
    final filtered = _filterLogsList(state.allLogs, event.filter);
    emit(state.copyWith(
      activeFilter: event.filter,
      filteredLogs: filtered,
    ));
  }

  Future<void> _onSubmitCommand(
    SubmitTerminalCommandEvent event,
    Emitter<TerminalState> emit,
  ) async {
    final cmd = event.command.trim();
    if (cmd.isEmpty) return;

    try {
      final output = await gatewayRepository.executeTerminalCommand(cmd);
      final logs = await gatewayRepository.getLogs();
      final filtered = _filterLogsList(logs, state.activeFilter);
      emit(state.copyWith(
        allLogs: logs,
        filteredLogs: filtered,
        lastCommandOutput: output,
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Command failed: $e'));
    }
  }

  Future<void> _onClearLogs(
    ClearTerminalLogsEvent event,
    Emitter<TerminalState> emit,
  ) async {
    await gatewayRepository.clearLogs();
    emit(state.copyWith(
      allLogs: const [],
      filteredLogs: const [],
      lastCommandOutput: 'Terminal buffer cleared.',
    ));
  }

  void _onTogglePause(
    ToggleTerminalPauseEvent event,
    Emitter<TerminalState> emit,
  ) {
    emit(state.copyWith(isPaused: !state.isPaused));
  }

  void _onLogsReceived(
    TerminalLogsReceivedEvent event,
    Emitter<TerminalState> emit,
  ) {
    final filtered = _filterLogsList(event.logs, state.activeFilter);
    emit(state.copyWith(
      allLogs: event.logs,
      filteredLogs: filtered,
    ));
  }

  List<LogEntry> _filterLogsList(List<LogEntry> logs, LogLevel filter) {
    if (filter == LogLevel.all) return logs;
    return logs.where((l) => l.level == filter).toList();
  }

  @override
  Future<void> close() {
    _logsSubscription?.cancel();
    return super.close();
  }
}
