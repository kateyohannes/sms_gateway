import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/api_request.dart';

abstract class PipelineEvent extends Equatable {
  const PipelineEvent();

  @override
  List<Object?> get props => [];
}

class LoadPipelineRequestsEvent extends PipelineEvent {
  const LoadPipelineRequestsEvent();
}

class SelectRequestDetailEvent extends PipelineEvent {
  const SelectRequestDetailEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class TriggerTestPipelineRequestEvent extends PipelineEvent {
  const TriggerTestPipelineRequestEvent({
    required this.recipient,
    required this.message,
    required this.sim,
  });

  final String recipient;
  final String message;
  final String sim;

  @override
  List<Object?> get props => [recipient, message, sim];
}

class RequestsUpdatedEvent extends PipelineEvent {
  const RequestsUpdatedEvent(this.requests);
  final List<ApiRequestItem> requests;

  @override
  List<Object?> get props => [requests];
}
