import 'package:equatable/equatable.dart';

enum SmsDeliveryStatus {
  queued,
  sending,
  sent,
  delivered,
  failed,
  deliveryFailed;

  static SmsDeliveryStatus fromString(String? val) {
    return switch (val?.toLowerCase()) {
      'queued' => SmsDeliveryStatus.queued,
      'sending' => SmsDeliveryStatus.sending,
      'sent' => SmsDeliveryStatus.sent,
      'delivered' => SmsDeliveryStatus.delivered,
      'delivery_failed' => SmsDeliveryStatus.deliveryFailed,
      'failed' => SmsDeliveryStatus.failed,
      _ => SmsDeliveryStatus.failed,
    };
  }
}

class SmsSendResult extends Equatable {
  const SmsSendResult({
    required this.success,
    required this.messageId,
    required this.recipient,
    required this.status,
    this.partsCount = 1,
    this.errorCode,
    this.errorMessage,
    this.timestamp,
  });

  final bool success;
  final String messageId;
  final String recipient;
  final SmsDeliveryStatus status;
  final int partsCount;
  final String? errorCode;
  final String? errorMessage;
  final int? timestamp;

  factory SmsSendResult.fromMap(Map<dynamic, dynamic> map) {
    return SmsSendResult(
      success: (map['success'] as bool?) ?? false,
      messageId: (map['messageId'] as String?) ?? '',
      recipient: (map['recipient'] as String?) ?? '',
      status: SmsDeliveryStatus.fromString(map['status'] as String?),
      partsCount: (map['partsCount'] as num?)?.toInt() ?? 1,
      errorCode: map['errorCode'] as String?,
      errorMessage: map['errorMessage'] as String?,
      timestamp: (map['timestamp'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
        success,
        messageId,
        recipient,
        status,
        partsCount,
        errorCode,
        errorMessage,
        timestamp,
      ];
}
