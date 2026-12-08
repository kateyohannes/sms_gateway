import 'package:sms_mobile_gateway/models/system_settings.dart';

abstract class SettingsRepository {
  Stream<SystemSettings> watchSettings();
  Future<SystemSettings> getSettings();
  Future<void> saveSettings(SystemSettings settings);
  Future<void> toggleGateway(bool enabled);
  Future<void> toggleSimSlot(int slotNumber, bool active);
}
