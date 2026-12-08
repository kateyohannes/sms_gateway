import 'dart:async';
import 'dart:convert';
import 'package:sms_mobile_gateway/models/sim_slot.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';

class RealSettingsRepository implements SettingsRepository {
  RealSettingsRepository({
    required this.smsService,
  }) {
    _init();
  }

  final SmsService smsService;
  final _settingsController = StreamController<SystemSettings>.broadcast();

  SystemSettings _settings = const SystemSettings(
    gatewayEnabled: true,
    apiEndpoint: SystemSettings.defaultApiEndpoint,
    apiKey: SystemSettings.defaultApiKey,
    authMethod: 'API Key Header',
    simSlots: [],
    retentionDays: 30,
    maxLogEntries: 5000,
    verboseLogging: false,
    alertGatewayOffline: true,
    alertDeliveryFailed: true,
    alertApiFailed: false,
  );

  bool _isLoaded = false;

  Future<void> _init() async {
    // 1. Load permanently stored settings from SharedPreferences
    await _loadFromStorage();
    // 2. Sync active SIM slots from telephony subsystem
    await _syncSimSlots();
  }

  Future<void> _loadFromStorage() async {
    try {
      final jsonStr = await smsService.getPersistentConfig();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
        _settings = SystemSettings.fromJson(decoded);
        _isLoaded = true;
      }
    } catch (_) {}
  }

  Future<void> _persistToStorage() async {
    try {
      final jsonStr = jsonEncode(_settings.toJson());
      await smsService.savePersistentConfig(jsonStr);
    } catch (_) {}
  }

  Future<void> _syncSimSlots() async {
    try {
      final existingActiveBySlot = <int, bool>{
        for (final s in _settings.simSlots) s.slotNumber: s.isActive,
      };
      final subs = await smsService.getSubscriptions();
      final slots = <SimSlot>[];

      if (subs.isNotEmpty) {
        for (final sub in subs) {
          final slotNum = sub.slotIndex + 1;
          slots.add(
            SimSlot(
              slotNumber: slotNum,
              name: 'SIM Slot $slotNum',
              carrier: sub.carrierName.isNotEmpty ? sub.carrierName : 'Cellular Carrier',
              isActive: existingActiveBySlot[slotNum] ?? true,
              phoneNumber: sub.countryIso.isNotEmpty ? 'Country: ${sub.countryIso.toUpperCase()}' : 'Active SIM',
              signalDbm: -75,
              networkType: 'Cellular / LTE',
            ),
          );
        }
      } else {
        slots.add(
          SimSlot(
            slotNumber: 1,
            name: 'SIM Slot 1',
            carrier: 'Default Cellular SIM',
            isActive: existingActiveBySlot[1] ?? true,
            phoneNumber: 'Active SIM',
            signalDbm: -75,
            networkType: 'Cellular / LTE',
          ),
        );
      }

      _settings = _settings.copyWith(simSlots: slots);
      if (!_settingsController.isClosed) {
        _settingsController.add(_settings);
      }
      await _persistToStorage();
    } catch (_) {}
  }

  @override
  Stream<SystemSettings> watchSettings() => _settingsController.stream;

  @override
  Future<SystemSettings> getSettings() async {
    if (!_isLoaded) {
      await _loadFromStorage();
    }
    if (_settings.simSlots.isEmpty) {
      await _syncSimSlots();
    }
    return _settings;
  }

  @override
  Future<void> saveSettings(SystemSettings settings) async {
    _settings = settings;
    if (!_settingsController.isClosed) {
      _settingsController.add(_settings);
    }
    await _persistToStorage();
  }

  @override
  Future<void> toggleGateway(bool enabled) async {
    _settings = _settings.copyWith(gatewayEnabled: enabled);
    if (!_settingsController.isClosed) {
      _settingsController.add(_settings);
    }
    await _persistToStorage();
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
    if (!_settingsController.isClosed) {
      _settingsController.add(_settings);
    }
    await _persistToStorage();
  }

  void dispose() {
    _settingsController.close();
  }
}
