import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';

enum SmsStateStatus { initial, loading, success, failure }

class SmsState extends Equatable {
  const SmsState({
    this.status = SmsStateStatus.initial,
    this.messages = const [],
    this.selectedMessage,
    this.activeFilter = SmsStatus.all,
    this.searchQuery = '',
    this.isSending = false,
    this.feedbackMessage,
    this.errorMessage,
  });

  final SmsStateStatus status;
  final List<SmsMessage> messages;
  final SmsMessage? selectedMessage;
  final SmsStatus activeFilter;
  final String searchQuery;
  final bool isSending;
  final String? feedbackMessage;
  final String? errorMessage;

  SmsState copyWith({
    SmsStateStatus? status,
    List<SmsMessage>? messages,
    SmsMessage? selectedMessage,
    SmsStatus? activeFilter,
    String? searchQuery,
    bool? isSending,
    String? feedbackMessage,
    String? errorMessage,
  }) {
    return SmsState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      selectedMessage: selectedMessage ?? this.selectedMessage,
      activeFilter: activeFilter ?? this.activeFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      isSending: isSending ?? this.isSending,
      feedbackMessage: feedbackMessage,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        messages,
        selectedMessage,
        activeFilter,
        searchQuery,
        isSending,
        feedbackMessage,
        errorMessage,
      ];
}
