import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_event.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_state.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  SettingsBloc({
    required this.settingsRepository,
  }) : super(const SettingsState()) {
    on<LoadSettingsEvent>(_onLoadSettings);
    on<SaveSettingsEvent>(_onSaveSettings);
    on<ToggleGatewayMasterEvent>(_onToggleGatewayMaster);
    on<ToggleSimSlotEvent>(_onToggleSimSlot);
    on<UpdateApiConfigurationEvent>(_onUpdateApiConfiguration);
    on<UpdateDataManagementEvent>(_onUpdateDataManagement);
    on<UpdateAlertsEvent>(_onUpdateAlerts);
    on<SettingsUpdatedEvent>(_onSettingsUpdated);

    _settingsSubscription = settingsRepository.watchSettings().listen((settings) {
      add(SettingsUpdatedEvent(settings));
    });
  }

  final SettingsRepository settingsRepository;
  StreamSubscription? _settingsSubscription;

  Future<void> _onLoadSettings(
    LoadSettingsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(status: SettingsStatus.loading));
    try {
      final settings = await settingsRepository.getSettings();
      emit(state.copyWith(
        status: SettingsStatus.success,
        settings: settings,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: SettingsStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onSaveSettings(
    SaveSettingsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(isSaving: true));
    try {
      await settingsRepository.saveSettings(event.settings);
      emit(state.copyWith(
        isSaving: false,
        settings: event.settings,
        feedbackMessage: 'System configuration updated.',
      ));
    } catch (e) {
      emit(state.copyWith(
        isSaving: false,
        errorMessage: 'Failed to save settings: $e',
      ));
    }
  }

  Future<void> _onToggleGatewayMaster(
    ToggleGatewayMasterEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await settingsRepository.toggleGateway(event.enabled);
    if (state.settings != null) {
      emit(state.copyWith(
        settings: state.settings!.copyWith(gatewayEnabled: event.enabled),
        feedbackMessage: event.enabled
            ? 'Gateway online and processing.'
            : 'Gateway paused / offline.',
      ));
    }
  }

  Future<void> _onToggleSimSlot(
    ToggleSimSlotEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await settingsRepository.toggleSimSlot(event.slotNumber, event.isActive);
    if (state.settings != null) {
      final updatedSlots = state.settings!.simSlots.map((slot) {
        if (slot.slotNumber == event.slotNumber) {
          return slot.copyWith(isActive: event.isActive);
        }
        return slot;
      }).toList();
      emit(state.copyWith(
        settings: state.settings!.copyWith(simSlots: updatedSlots),
        feedbackMessage: 'SIM Slot ${event.slotNumber} set to ${event.isActive ? "ACTIVE" : "INACTIVE"}',
      ));
    }
  }

  Future<void> _onUpdateApiConfiguration(
    UpdateApiConfigurationEvent event,
    Emitter<SettingsState> emit,
  ) async {
    if (state.settings != null) {
      final updated = state.settings!.copyWith(
        apiEndpoint: event.endpoint,
        apiKey: event.apiKey,
        authMethod: event.authMethod,
      );
      await settingsRepository.saveSettings(updated);
      emit(state.copyWith(
        settings: updated,
        feedbackMessage: 'API Configuration saved.',
      ));
    }
  }

  Future<void> _onUpdateDataManagement(
    UpdateDataManagementEvent event,
    Emitter<SettingsState> emit,
  ) async {
    if (state.settings != null) {
      final updated = state.settings!.copyWith(
        retentionDays: event.retentionDays,
        maxLogEntries: event.maxLogEntries,
        verboseLogging: event.verboseLogging,
      );
      await settingsRepository.saveSettings(updated);
      emit(state.copyWith(
        settings: updated,
        feedbackMessage: 'Data retention settings applied.',
      ));
    }
  }

  Future<void> _onUpdateAlerts(
    UpdateAlertsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    if (state.settings != null) {
      final updated = state.settings!.copyWith(
        alertGatewayOffline: event.alertGatewayOffline,
        alertDeliveryFailed: event.alertDeliveryFailed,
        alertApiFailed: event.alertApiFailed,
      );
      await settingsRepository.saveSettings(updated);
      emit(state.copyWith(
        settings: updated,
        feedbackMessage: 'System alert triggers updated.',
      ));
    }
  }

  void _onSettingsUpdated(
    SettingsUpdatedEvent event,
    Emitter<SettingsState> emit,
  ) {
    emit(state.copyWith(settings: event.settings));
  }

  @override
  Future<void> close() {
    _settingsSubscription?.cancel();
    return super.close();
  }
}
