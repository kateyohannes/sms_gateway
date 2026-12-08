import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_event.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_state.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';

class PipelineBloc extends Bloc<PipelineEvent, PipelineState> {
  PipelineBloc({
    required this.gatewayRepository,
  }) : super(const PipelineState()) {
    on<LoadPipelineRequestsEvent>(_onLoadRequests);
    on<SelectRequestDetailEvent>(_onSelectRequest);
    on<TriggerTestPipelineRequestEvent>(_onTriggerTest);
    on<RequestsUpdatedEvent>(_onRequestsUpdated);

    _requestsSubscription = gatewayRepository.watchRequests().listen((requests) {
      add(RequestsUpdatedEvent(requests));
    });
  }

  final GatewayRepository gatewayRepository;
  StreamSubscription? _requestsSubscription;

  Future<void> _onLoadRequests(
    LoadPipelineRequestsEvent event,
    Emitter<PipelineState> emit,
  ) async {
    emit(state.copyWith(status: PipelineStateStatus.loading));
    try {
      final list = await gatewayRepository.getRequests();
      emit(state.copyWith(
        status: PipelineStateStatus.success,
        requests: list,
        selectedRequest: ApiRequestItemNullable(list.isNotEmpty ? list.first : null),
      ));
    } catch (e) {
      emit(state.copyWith(
        status: PipelineStateStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onSelectRequest(
    SelectRequestDetailEvent event,
    Emitter<PipelineState> emit,
  ) async {
    try {
      final req = await gatewayRepository.getRequestById(event.id);
      emit(state.copyWith(selectedRequest: ApiRequestItemNullable(req)));
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
  }

  Future<void> _onTriggerTest(
    TriggerTestPipelineRequestEvent event,
    Emitter<PipelineState> emit,
  ) async {
    if (state.isTriggering) return;
    emit(state.copyWith(isTriggering: true));
    try {
      final req = await gatewayRepository.triggerTestRequest(
        recipient: event.recipient,
        message: event.message,
        sim: event.sim,
      );
      final list = await gatewayRepository.getRequests();
      emit(state.copyWith(
        isTriggering: false,
        requests: list,
        selectedRequest: ApiRequestItemNullable(req),
        feedbackMessage: 'Test pipeline trace generated: ${req.id}',
      ));
    } catch (e) {
      emit(state.copyWith(
        isTriggering: false,
        errorMessage: 'Trigger failed: $e',
      ));
    }
  }

  void _onRequestsUpdated(
    RequestsUpdatedEvent event,
    Emitter<PipelineState> emit,
  ) {
    emit(state.copyWith(
      requests: event.requests,
      selectedRequest: ApiRequestItemNullable(
        state.selectedRequest ?? (event.requests.isNotEmpty ? event.requests.first : null),
      ),
    ));
  }

  @override
  Future<void> close() {
    _requestsSubscription?.cancel();
    return super.close();
  }
}
