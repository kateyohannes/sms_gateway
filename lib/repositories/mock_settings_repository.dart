import 'dart:async';
import 'package:sms_mobile_gateway/models/sim_slot.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';

class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository() {
    _init();
  }

  final _settingsController = StreamController<SystemSettings>.broadcast();

  SystemSettings _settings = const SystemSettings(
    gatewayEnabled: true,
    apiEndpoint: 'https://api.gateway.internal/v1',
    apiKey: 'mock_api_key_for_ui_preview',
    authMethod: 'Bearer Token',
    simSlots: [
      SimSlot(
        slotNumber: 1,
        name: 'SIM Slot 1',
        carrier: 'MTN Network',
        isActive: true,
        phoneNumber: '+251911482421',
        signalDbm: -72,
        networkType: '4G LTE',
      ),
      SimSlot(
        slotNumber: 2,
        name: 'SIM Slot 2',
        carrier: 'Telebirr',
        isActive: false,
        phoneNumber: '+251922883812',
        signalDbm: -110,
        networkType: 'Out of Service',
        lastErrorCode: 'ERR_MODEM_04',
      ),
    ],
    retentionDays: 30,
    maxLogEntries: 5000,
    verboseLogging: false,
    alertGatewayOffline: true,
    alertDeliveryFailed: true,
    alertApiFailed: false,
  );

  void _init() {
    // Initialized with default settings
  }

  @override
  Stream<SystemSettings> watchSettings() => _settingsController.stream;

  @override
  Future<SystemSettings> getSettings() async {
    await Future.delayed(const Duration(milliseconds: 100));
    return _settings;
  }

  @override
  Future<void> saveSettings(SystemSettings settings) async {
    await Future.delayed(const Duration(milliseconds: 150));
    _settings = settings;
    _settingsController.add(_settings);
  }

  @override
  Future<void> toggleGateway(bool enabled) async {
    _settings = _settings.copyWith(gatewayEnabled: enabled);
    _settingsController.add(_settings);
  }

  @override
  Future<void> toggleSimSlot(int slotNumber, bool active) async {
    final updatedSlots = _settings.simSlots.map((slot) {
      if (slot.slotNumber == slotNumber) {
        return slot.copyWith(isActive: active);
      }
      return slot;
    }).toList();

    _settings = _settings.copyWith(simSlots: updatedSlots);
    _settingsController.add(_settings);
  }
}
