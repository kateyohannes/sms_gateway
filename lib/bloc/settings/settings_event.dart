import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';

abstract class SettingsEvent extends Equatable {
  const SettingsEvent();

  @override
  List<Object?> get props => [];
}

class LoadSettingsEvent extends SettingsEvent {
  const LoadSettingsEvent();
}

class SaveSettingsEvent extends SettingsEvent {
  const SaveSettingsEvent(this.settings);
  final SystemSettings settings;

  @override
  List<Object?> get props => [settings];
}

class ToggleGatewayMasterEvent extends SettingsEvent {
  const ToggleGatewayMasterEvent(this.enabled);
  final bool enabled;

  @override
  List<Object?> get props => [enabled];
}

class ToggleSimSlotEvent extends SettingsEvent {
  const ToggleSimSlotEvent({
    required this.slotNumber,
    required this.isActive,
  });

  final int slotNumber;
  final bool isActive;

  @override
  List<Object?> get props => [slotNumber, isActive];
}

class UpdateApiConfigurationEvent extends SettingsEvent {
  const UpdateApiConfigurationEvent({
    required this.endpoint,
    required this.apiKey,
    required this.authMethod,
  });

  final String endpoint;
  final String apiKey;
  final String authMethod;

  @override
  List<Object?> get props => [endpoint, apiKey, authMethod];
}

class UpdateDataManagementEvent extends SettingsEvent {
  const UpdateDataManagementEvent({
    required this.retentionDays,
    required this.maxLogEntries,
    required this.verboseLogging,
  });

  final int retentionDays;
  final int maxLogEntries;
  final bool verboseLogging;

  @override
  List<Object?> get props => [retentionDays, maxLogEntries, verboseLogging];
}

class UpdateAlertsEvent extends SettingsEvent {
  const UpdateAlertsEvent({
    required this.alertGatewayOffline,
    required this.alertDeliveryFailed,
    required this.alertApiFailed,
  });

  final bool alertGatewayOffline;
  final bool alertDeliveryFailed;
  final bool alertApiFailed;

  @override
  List<Object?> get props => [
        alertGatewayOffline,
        alertDeliveryFailed,
        alertApiFailed,
      ];
}

class SettingsUpdatedEvent extends SettingsEvent {
  const SettingsUpdatedEvent(this.settings);
  final SystemSettings settings;

  @override
  List<Object?> get props => [settings];
}
