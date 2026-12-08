import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/sms_device_capability.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/models/sms_send_result.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';

abstract class SmsService {
  Future<SmsPermissionReport> checkPermissions();

  Future<SmsPermissionReport> requestPermissions();

  Future<bool> openAppSettings();

  Future<SmsDeviceCapability> getDeviceCapability();

  Future<List<SmsSubscriptionInfo>> getSubscriptions();

  Future<SmsSendResult> sendSms({
    required String phoneNumber,
    required String message,
    int? subscriptionId,
    String? messageId,
  });

  Future<List<IncomingSmsEvent>> getBufferedIncomingMessages();

  Future<void> clearMessageBuffer();

  Future<Map<String, dynamic>> getHardwareDiagnostics();

  Future<List<Map<String, dynamic>>> getDeviceSmsMessages({int limit = 100});

  Future<bool> savePersistentConfig(String configJson);

  Future<String?> getPersistentConfig();

  Stream<IncomingSmsEvent> get incomingSmsStream;

  Stream<SmsSendResult> get smsStatusStream;
}
