import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';

enum SettingsStatus { initial, loading, success, failure }

class SettingsState extends Equatable {
  const SettingsState({
    this.status = SettingsStatus.initial,
    this.settings,
    this.isSaving = false,
    this.feedbackMessage,
    this.errorMessage,
  });

  final SettingsStatus status;
  final SystemSettings? settings;
  final bool isSaving;
  final String? feedbackMessage;
  final String? errorMessage;

  SettingsState copyWith({
    SettingsStatus? status,
    SystemSettings? settings,
    bool? isSaving,
    String? feedbackMessage,
    String? errorMessage,
  }) {
    return SettingsState(
      status: status ?? this.status,
      settings: settings ?? this.settings,
      isSaving: isSaving ?? this.isSaving,
      feedbackMessage: feedbackMessage,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        settings,
        isSaving,
        feedbackMessage,
        errorMessage,
      ];
}
