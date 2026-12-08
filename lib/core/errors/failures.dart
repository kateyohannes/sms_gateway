import 'package:equatable/equatable.dart';

/// Base class for all domain and infrastructure failures.
abstract class Failure extends Equatable {
  const Failure({
    required this.message,
    this.code,
    this.technicalDetails,
  });

  final String message;
  final String? code;
  final String? technicalDetails;

  @override
  List<Object?> get props => [message, code, technicalDetails];

  @override
  String toString() => '$runtimeType(code: $code, message: $message)';
}

/// Telephony / SMS hardware or native bridge failure
class SmsFailure extends Failure {
  const SmsFailure({
    required super.message,
    super.code,
    super.technicalDetails,
  });
}

/// Missing or permanently denied runtime permission failure
class PermissionFailure extends Failure {
  const PermissionFailure({
    required super.message,
    super.code,
    super.technicalDetails,
  });
}

/// Network connectivity or API dispatch failure
class NetworkFailure extends Failure {
  const NetworkFailure({
    required super.message,
    super.code,
    super.technicalDetails,
  });
}

/// Request timeout failure
class TimeoutFailure extends Failure {
  const TimeoutFailure({
    super.message = 'The operation timed out. Please verify connectivity.',
    super.code = 'TIMEOUT',
    super.technicalDetails,
  });
}

/// Input validation failure (e.g. invalid phone number format or empty message)
class ValidationFailure extends Failure {
  const ValidationFailure({
    required super.message,
    super.code = 'VALIDATION_ERROR',
    super.technicalDetails,
  });
}

/// Local storage / preferences failure
class StorageFailure extends Failure {
  const StorageFailure({
    required super.message,
    super.code = 'STORAGE_ERROR',
    super.technicalDetails,
  });
}

/// Unhandled / unexpected exception wrapper
class UnknownFailure extends Failure {
  const UnknownFailure({
    super.message = 'An unexpected error occurred. Please try again.',
    super.code = 'UNKNOWN_ERROR',
    super.technicalDetails,
  });
}
