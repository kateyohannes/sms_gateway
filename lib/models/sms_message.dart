import 'package:equatable/equatable.dart';

enum SmsStatus {
  all,
  sent,
  delivered,
  processing,
  failed,
  queued;

  String get label => switch (this) {
        SmsStatus.all => 'All',
        SmsStatus.sent => 'Sent',
        SmsStatus.delivered => 'Delivered',
        SmsStatus.processing => 'Processing',
        SmsStatus.failed => 'Failed',
        SmsStatus.queued => 'Queued',
      };
}

class TimelineStep extends Equatable {
  const TimelineStep({
    required this.title,
    required this.timestamp,
    required this.isCompleted,
    this.isError = false,
    this.details,
  });

  final String title;
  final String timestamp;
  final bool isCompleted;
  final bool isError;
  final String? details;

  @override
  List<Object?> get props => [title, timestamp, isCompleted, isError, details];
}

class SmsMessage extends Equatable {
  const SmsMessage({
    required this.id,
    required this.recipient,
    required this.body,
    required this.timestamp,
    required this.status,
    required this.simUsed,
    required this.modemLatency,
    this.fullRecipient,
    this.timeline = const [],
    this.errorCode,
    this.priority = 'normal',
    this.callbackUrl,
  });

  final String id;
  final String recipient; // Display masked e.g. "+251 911 ••• 421"
  final String? fullRecipient; // Full unmasked e.g. "+251911482421"
  final String body;
  final String timestamp;
  final SmsStatus status;
  final String simUsed;
  final String modemLatency;
  final List<TimelineStep> timeline;
  final String? errorCode;
  final String priority;
  final String? callbackUrl;

  @override
  List<Object?> get props => [
        id,
        recipient,
        fullRecipient,
        body,
        timestamp,
        status,
        simUsed,
        modemLatency,
        timeline,
        errorCode,
        priority,
        callbackUrl,
      ];

  SmsMessage copyWith({
    String? id,
    String? recipient,
    String? fullRecipient,
    String? body,
    String? timestamp,
    SmsStatus? status,
    String? simUsed,
    String? modemLatency,
    List<TimelineStep>? timeline,
    String? errorCode,
    String? priority,
    String? callbackUrl,
  }) {
    return SmsMessage(
      id: id ?? this.id,
      recipient: recipient ?? this.recipient,
      fullRecipient: fullRecipient ?? this.fullRecipient,
      body: body ?? this.body,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      simUsed: simUsed ?? this.simUsed,
      modemLatency: modemLatency ?? this.modemLatency,
      timeline: timeline ?? this.timeline,
      errorCode: errorCode ?? this.errorCode,
      priority: priority ?? this.priority,
      callbackUrl: callbackUrl ?? this.callbackUrl,
    );
  }
}
