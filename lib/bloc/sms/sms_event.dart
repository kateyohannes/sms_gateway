import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';

abstract class SmsEvent extends Equatable {
  const SmsEvent();

  @override
  List<Object?> get props => [];
}

class LoadSmsListEvent extends SmsEvent {
  const LoadSmsListEvent();
}

class FilterSmsByStatusEvent extends SmsEvent {
  const FilterSmsByStatusEvent(this.status);
  final SmsStatus status;

  @override
  List<Object?> get props => [status];
}

class SearchSmsEvent extends SmsEvent {
  const SearchSmsEvent(this.query);
  final String query;

  @override
  List<Object?> get props => [query];
}

class SendSmsSubmittedEvent extends SmsEvent {
  const SendSmsSubmittedEvent({
    required this.recipient,
    required this.body,
    required this.simSlot,
    this.priority = 'high',
  });

  final String recipient;
  final String body;
  final int simSlot;
  final String priority;

  @override
  List<Object?> get props => [recipient, body, simSlot, priority];
}

class ResendSmsRequestedEvent extends SmsEvent {
  const ResendSmsRequestedEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class DeleteSmsRequestedEvent extends SmsEvent {
  const DeleteSmsRequestedEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class SelectSmsMessageEvent extends SmsEvent {
  const SelectSmsMessageEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class SmsListUpdatedEvent extends SmsEvent {
  const SmsListUpdatedEvent(this.messages);
  final List<SmsMessage> messages;

  @override
  List<Object?> get props => [messages];
}
