import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';

enum TerminalStatus { initial, loading, success, failure }

class TerminalState extends Equatable {
  const TerminalState({
    this.status = TerminalStatus.initial,
    this.allLogs = const [],
    this.filteredLogs = const [],
    this.activeFilter = LogLevel.all,
    this.isPaused = false,
    this.lastCommandOutput,
    this.errorMessage,
  });

  final TerminalStatus status;
  final List<LogEntry> allLogs;
  final List<LogEntry> filteredLogs;
  final LogLevel activeFilter;
  final bool isPaused;
  final String? lastCommandOutput;
  final String? errorMessage;

  TerminalState copyWith({
    TerminalStatus? status,
    List<LogEntry>? allLogs,
    List<LogEntry>? filteredLogs,
    LogLevel? activeFilter,
    bool? isPaused,
    String? lastCommandOutput,
    String? errorMessage,
  }) {
    return TerminalState(
      status: status ?? this.status,
      allLogs: allLogs ?? this.allLogs,
      filteredLogs: filteredLogs ?? this.filteredLogs,
      activeFilter: activeFilter ?? this.activeFilter,
      isPaused: isPaused ?? this.isPaused,
      lastCommandOutput: lastCommandOutput ?? this.lastCommandOutput,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        allLogs,
        filteredLogs,
        activeFilter,
        isPaused,
        lastCommandOutput,
        errorMessage,
      ];
}
