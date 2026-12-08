import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_state.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';

class SmsBloc extends Bloc<SmsEvent, SmsState> {
  SmsBloc({
    required this.smsRepository,
  }) : super(const SmsState()) {
    on<LoadSmsListEvent>(_onLoadList);
    on<FilterSmsByStatusEvent>(_onFilterByStatus);
    on<SearchSmsEvent>(_onSearch);
    on<SendSmsSubmittedEvent>(_onSendSms);
    on<ResendSmsRequestedEvent>(_onResendSms);
    on<DeleteSmsRequestedEvent>(_onDeleteSms);
    on<SelectSmsMessageEvent>(_onSelectMessage);
    on<SmsListUpdatedEvent>(_onListUpdated);

    _smsSubscription = smsRepository.watchMessages().listen((messages) {
      add(SmsListUpdatedEvent(messages));
    });
  }

  final SmsRepository smsRepository;
  StreamSubscription? _smsSubscription;

  Future<void> _onLoadList(
    LoadSmsListEvent event,
    Emitter<SmsState> emit,
  ) async {
    emit(state.copyWith(status: SmsStateStatus.loading));
    try {
      final list = await smsRepository.getMessages(
        status: state.activeFilter,
        searchQuery: state.searchQuery,
      );
      emit(state.copyWith(
        status: SmsStateStatus.success,
        messages: list,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: SmsStateStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onFilterByStatus(
    FilterSmsByStatusEvent event,
    Emitter<SmsState> emit,
  ) async {
    emit(state.copyWith(activeFilter: event.status));
    final list = await smsRepository.getMessages(
      status: event.status,
      searchQuery: state.searchQuery,
    );
    emit(state.copyWith(messages: list));
  }

  Future<void> _onSearch(
    SearchSmsEvent event,
    Emitter<SmsState> emit,
  ) async {
    emit(state.copyWith(searchQuery: event.query));
    final list = await smsRepository.getMessages(
      status: state.activeFilter,
      searchQuery: event.query,
    );
    emit(state.copyWith(messages: list));
  }

  Future<void> _onSendSms(
    SendSmsSubmittedEvent event,
    Emitter<SmsState> emit,
  ) async {
    // Duplicate submission protection
    if (state.isSending) return;

    emit(state.copyWith(isSending: true));
    try {
      final msg = await smsRepository.sendSms(
        recipient: event.recipient,
        body: event.body,
        simSlot: event.simSlot,
        priority: event.priority,
      );
      final list = await smsRepository.getMessages(
        status: state.activeFilter,
        searchQuery: state.searchQuery,
      );
      final isFailed = msg.status == SmsStatus.failed;
      emit(state.copyWith(
        isSending: false,
        messages: list,
        selectedMessage: msg,
        feedbackMessage: isFailed
            ? 'SMS transmission failed: ${msg.errorCode ?? "Cellular error"}'
            : 'SMS dispatched successfully via SIM ${event.simSlot}',
        errorMessage: isFailed
            ? (msg.timeline.isNotEmpty && msg.timeline.last.details != null
                ? msg.timeline.last.details
                : msg.errorCode ?? 'Telephony subsystem failure')
            : null,
      ));
    } catch (e) {
      emit(state.copyWith(
        isSending: false,
        errorMessage: 'Failed to send SMS: $e',
      ));
    }
  }

  Future<void> _onResendSms(
    ResendSmsRequestedEvent event,
    Emitter<SmsState> emit,
  ) async {
    try {
      final updated = await smsRepository.resendSms(event.id);
      final list = await smsRepository.getMessages(
        status: state.activeFilter,
        searchQuery: state.searchQuery,
      );
      emit(state.copyWith(
        messages: list,
        selectedMessage: updated,
        feedbackMessage: 'Message ${event.id} re-queued and sent.',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Retry failed: $e'));
    }
  }

  Future<void> _onDeleteSms(
    DeleteSmsRequestedEvent event,
    Emitter<SmsState> emit,
  ) async {
    try {
      await smsRepository.deleteMessage(event.id);
      final list = await smsRepository.getMessages(
        status: state.activeFilter,
        searchQuery: state.searchQuery,
      );
      emit(state.copyWith(
        messages: list,
        feedbackMessage: 'Message deleted from log.',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Delete failed: $e'));
    }
  }

  Future<void> _onSelectMessage(
    SelectSmsMessageEvent event,
    Emitter<SmsState> emit,
  ) async {
    final msg = await smsRepository.getMessageById(event.id);
    emit(state.copyWith(selectedMessage: msg));
  }

  void _onListUpdated(
    SmsListUpdatedEvent event,
    Emitter<SmsState> emit,
  ) {
    emit(state.copyWith(messages: event.messages));
  }

  @override
  Future<void> close() {
    _smsSubscription?.cancel();
    return super.close();
  }
}
