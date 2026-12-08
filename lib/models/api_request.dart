import 'package:equatable/equatable.dart';

class LatencyBreakdown extends Equatable {
  const LatencyBreakdown({
    required this.queueMs,
    required this.validationMs,
    required this.routingMs,
    required this.modemMs,
  });

  final int queueMs;
  final int validationMs;
  final int routingMs;
  final int modemMs;

  int get totalMs => queueMs + validationMs + routingMs + modemMs;

  @override
  List<Object?> get props => [queueMs, validationMs, routingMs, modemMs];
}

class PipelineStepItem extends Equatable {
  const PipelineStepItem({
    required this.title,
    required this.timestamp,
    required this.isCompleted,
    this.isCurrent = false,
    this.isError = false,
    this.durationMs,
  });

  final String title;
  final String timestamp;
  final bool isCompleted;
  final bool isCurrent;
  final bool isError;
  final int? durationMs;

  @override
  List<Object?> get props => [
        title,
        timestamp,
        isCompleted,
        isCurrent,
        isError,
        durationMs,
      ];
}

class PipelineTraceItem extends Equatable {
  const PipelineTraceItem({
    required this.timestamp,
    required this.tag,
    required this.message,
    this.isSuccess = true,
    this.isWarning = false,
    this.isError = false,
  });

  final String timestamp;
  final String tag; // e.g. "[RECV]", "[VALD]", "[QUE]", "[RTE]", "[NET]"
  final String message;
  final bool isSuccess;
  final bool isWarning;
  final bool isError;

  @override
  List<Object?> get props => [timestamp, tag, message, isSuccess, isWarning, isError];
}

class ApiRequestItem extends Equatable {
  const ApiRequestItem({
    required this.id,
    required this.method,
    required this.path,
    required this.statusCode,
    required this.statusText,
    required this.rawPayload,
    required this.timestamp,
    required this.clientIp,
    required this.authType,
    required this.env,
    required this.totalLatency,
    required this.breakdown,
    this.pipelineSteps = const [],
    this.traceLogs = const [],
  });

  final String id;
  final String method; // e.g. "POST"
  final String path; // e.g. "/api/v1/sms"
  final int statusCode; // e.g. 200
  final String statusText; // e.g. "200 OK"
  final String rawPayload;
  final String timestamp;
  final String clientIp;
  final String authType;
  final String env;
  final String totalLatency;
  final LatencyBreakdown breakdown;
  final List<PipelineStepItem> pipelineSteps;
  final List<PipelineTraceItem> traceLogs;

  @override
  List<Object?> get props => [
        id,
        method,
        path,
        statusCode,
        statusText,
        rawPayload,
        timestamp,
        clientIp,
        authType,
        env,
        totalLatency,
        breakdown,
        pipelineSteps,
        traceLogs,
      ];
}
