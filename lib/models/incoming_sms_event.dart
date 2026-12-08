import 'package:equatable/equatable.dart';

class IncomingSmsEvent extends Equatable {
  const IncomingSmsEvent({
    required this.id,
    required this.sender,
    required this.body,
    required this.timestampMillis,
    this.subscriptionId = -1,
    this.isRead = false,
  });

  final String id;
  final String sender;
  final String body;
  final int timestampMillis;
  final int subscriptionId;
  final bool isRead;

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(timestampMillis);

  factory IncomingSmsEvent.fromMap(Map<dynamic, dynamic> map) {
    return IncomingSmsEvent(
      id: (map['id'] as String?) ?? 'inc_${DateTime.now().millisecondsSinceEpoch}',
      sender: (map['sender'] as String?) ?? 'Unknown',
      body: (map['body'] as String?) ?? '',
      timestampMillis: (map['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      subscriptionId: (map['subscriptionId'] as num?)?.toInt() ?? -1,
      isRead: (map['isRead'] as bool?) ?? false,
    );
  }

  @override
  List<Object?> get props => [
        id,
        sender,
        body,
        timestampMillis,
        subscriptionId,
        isRead,
      ];
}
