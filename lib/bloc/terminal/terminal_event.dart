import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';

abstract class TerminalEvent extends Equatable {
  const TerminalEvent();

  @override
  List<Object?> get props => [];
}

class LoadTerminalLogsEvent extends TerminalEvent {
  const LoadTerminalLogsEvent();
}

class FilterTerminalLogsEvent extends TerminalEvent {
  const FilterTerminalLogsEvent(this.filter);
  final LogLevel filter;

  @override
  List<Object?> get props => [filter];
}

class SubmitTerminalCommandEvent extends TerminalEvent {
  const SubmitTerminalCommandEvent(this.command);
  final String command;

  @override
  List<Object?> get props => [command];
}

class ClearTerminalLogsEvent extends TerminalEvent {
  const ClearTerminalLogsEvent();
}

class ToggleTerminalPauseEvent extends TerminalEvent {
  const ToggleTerminalPauseEvent();
}

class TerminalLogsReceivedEvent extends TerminalEvent {
  const TerminalLogsReceivedEvent(this.logs);
  final List<LogEntry> logs;

  @override
  List<Object?> get props => [logs];
}
