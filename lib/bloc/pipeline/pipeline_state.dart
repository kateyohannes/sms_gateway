import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/api_request.dart';

enum PipelineStateStatus { initial, loading, success, failure }

class PipelineState extends Equatable {
  const PipelineState({
    this.status = PipelineStateStatus.initial,
    this.requests = const [],
    this.selectedRequest,
    this.isTriggering = false,
    this.feedbackMessage,
    this.errorMessage,
  });

  final PipelineStateStatus status;
  final List<ApiRequestItem> requests;
  final ApiRequestItem? selectedRequest;
  final bool isTriggering;
  final String? feedbackMessage;
  final String? errorMessage;

  PipelineState copyWith({
    PipelineStateStatus? status,
    List<ApiRequestItem>? requests,
    ApiRequestItemNullable? selectedRequest,
    bool? isTriggering,
    String? feedbackMessage,
    String? errorMessage,
  }) {
    return PipelineState(
      status: status ?? this.status,
      requests: requests ?? this.requests,
      selectedRequest: selectedRequest != null
          ? selectedRequest.value
          : this.selectedRequest,
      isTriggering: isTriggering ?? this.isTriggering,
      feedbackMessage: feedbackMessage,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        requests,
        selectedRequest,
        isTriggering,
        feedbackMessage,
        errorMessage,
      ];
}

class ApiRequestItemNullable {
  const ApiRequestItemNullable(this.value);
  final ApiRequestItem? value;
}
