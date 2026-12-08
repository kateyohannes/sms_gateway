import 'dart:async';
import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/sms_device_capability.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/models/sms_send_result.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';

class MockSmsService implements SmsService {
  MockSmsService({
    SmsPermissionReport? initialReport,
    SmsDeviceCapability? initialCapability,
  })  : _report = initialReport ?? SmsPermissionReport.allGranted(),
        _capability = initialCapability ??
            const SmsDeviceCapability(
              isSupported: true,
              hasSimCard: true,
              simState: 'SIM_READY',
              isDualSimSupported: true,
              activeSubscriptionCount: 2,
              subscriptions: [
                SmsSubscriptionInfo(
                  subscriptionId: 1,
                  slotIndex: 0,
                  displayName: 'SIM 1 - MTN',
                  carrierName: 'MTN Network',
                  countryIso: 'ET',
                ),
                SmsSubscriptionInfo(
                  subscriptionId: 2,
                  slotIndex: 1,
                  displayName: 'SIM 2 - Telebirr',
                  carrierName: 'Telebirr',
                  countryIso: 'ET',
                ),
              ],
            );

  SmsPermissionReport _report;
  final SmsDeviceCapability _capability;

  final _incomingController = StreamController<IncomingSmsEvent>.broadcast();
  final _statusController = StreamController<SmsSendResult>.broadcast();
  final List<IncomingSmsEvent> _bufferedMessages = [];

  void setPermissions(SmsPermissionReport report) {
    _report = report;
  }

  void emitIncomingMessage(IncomingSmsEvent message) {
    _incomingController.add(message);
  }

  void emitStatusEvent(SmsSendResult status) {
    _statusController.add(status);
  }

  @override
  Future<SmsPermissionReport> checkPermissions() async {
    return _report;
  }

  @override
  Future<SmsPermissionReport> requestPermissions() async {
    _report = SmsPermissionReport.allGranted();
    return _report;
  }

  @override
  Future<bool> openAppSettings() async {
    return true;
  }

  @override
  Future<SmsDeviceCapability> getDeviceCapability() async {
    return _capability;
  }

  @override
  Future<List<SmsSubscriptionInfo>> getSubscriptions() async {
    return _capability.subscriptions;
  }

  @override
  Future<SmsSendResult> sendSms({
    required String phoneNumber,
    required String message,
    int? subscriptionId,
    String? messageId,
  }) async {
    if (!_report.allGranted) {
      return SmsSendResult(
        success: false,
        messageId: messageId ?? 'err',
        recipient: phoneNumber,
        status: SmsDeliveryStatus.failed,
        errorCode: 'SMS_PERMISSION_DENIED',
        errorMessage: 'SEND_SMS permission not granted',
      );
    }

    final id = messageId ?? 'sms_${DateTime.now().millisecondsSinceEpoch}';
    final result = SmsSendResult(
      success: true,
      messageId: id,
      recipient: phoneNumber,
      status: SmsDeliveryStatus.sending,
      partsCount: (message.length / 160).ceil().clamp(1, 10),
    );

    // Schedule delayed mock status events (Sent -> Delivered)
    Future.delayed(const Duration(milliseconds: 100), () {
      _statusController.add(
        SmsSendResult(
          success: true,
          messageId: id,
          recipient: phoneNumber,
          status: SmsDeliveryStatus.sent,
        ),
      );
    });

    Future.delayed(const Duration(milliseconds: 300), () {
      _statusController.add(
        SmsSendResult(
          success: true,
          messageId: id,
          recipient: phoneNumber,
          status: SmsDeliveryStatus.delivered,
        ),
      );
    });

    return result;
  }

  @override
  Future<List<IncomingSmsEvent>> getBufferedIncomingMessages() async {
    return List.unmodifiable(_bufferedMessages);
  }

  @override
  Future<void> clearMessageBuffer() async {
    _bufferedMessages.clear();
  }

  @override
  Future<Map<String, dynamic>> getHardwareDiagnostics() async {
    return {
      'deviceModel': 'Android Test Device',
      'androidVersion': 'Android 14 (API 34)',
      'batteryLevel': 90,
      'isPowerConnected': true,
      'batteryTemperature': 32.0,
      'networkOperator': 'Cellular Test',
      'activeSimCount': 1,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getDeviceSmsMessages({int limit = 100}) async {
    return [];
  }

  String? _mockSavedConfig;

  @override
  Future<bool> savePersistentConfig(String configJson) async {
    _mockSavedConfig = configJson;
    return true;
  }

  @override
  Future<String?> getPersistentConfig() async {
    return _mockSavedConfig;
  }

  @override
  Stream<IncomingSmsEvent> get incomingSmsStream => _incomingController.stream;

  @override
  Stream<SmsSendResult> get smsStatusStream => _statusController.stream;
}
