import 'package:equatable/equatable.dart';

enum LogLevel {
  all,
  request,
  auth,
  sms,
  modem,
  sent,
  delivery,
  response,
  error,
  info,
  warning;

  String get label => switch (this) {
        LogLevel.all => 'ALL',
        LogLevel.request => 'REQUEST',
        LogLevel.auth => 'AUTH',
        LogLevel.sms => 'SMS',
        LogLevel.modem => 'MODEM',
        LogLevel.sent => 'SENT',
        LogLevel.delivery => 'DELIVERY',
        LogLevel.response => 'RESPONSE',
        LogLevel.error => 'ERROR',
        LogLevel.info => 'INFO',
        LogLevel.warning => 'WARN',
      };
}

class LogEntry extends Equatable {
  const LogEntry({
    required this.id,
    required this.timestamp,
    required this.level,
    required this.message,
    this.timeAgo,
    this.extraData,
    this.isError = false,
    this.rawTrace,
  });

  final String id;
  final String timestamp; // e.g. "05:21:43.218" or "10:42:05"
  final LogLevel level;
  final String message;
  final String? timeAgo; // e.g. "(2 sec ago)"
  final String? extraData;
  final bool isError;
  final String? rawTrace;

  @override
  List<Object?> get props => [
        id,
        timestamp,
        level,
        message,
        timeAgo,
        extraData,
        isError,
        rawTrace,
      ];

  LogEntry copyWith({
    String? id,
    String? timestamp,
    LogLevel? level,
    String? message,
    String? timeAgo,
    String? extraData,
    bool? isError,
    String? rawTrace,
  }) {
    return LogEntry(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      level: level ?? this.level,
      message: message ?? this.message,
      timeAgo: timeAgo ?? this.timeAgo,
      extraData: extraData ?? this.extraData,
      isError: isError ?? this.isError,
      rawTrace: rawTrace ?? this.rawTrace,
    );
  }
}
