import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';

abstract class SmsRepository {
  Stream<List<SmsMessage>> watchMessages({
    SmsStatus? status,
    String? searchQuery,
  });

  Future<List<SmsMessage>> getMessages({
    SmsStatus? status,
    String? searchQuery,
  });

  Future<SmsMessage?> getMessageById(String id);

  Future<List<SmsSubscriptionInfo>> getActiveSubscriptions();

  Future<SmsMessage> sendSms({
    required String recipient,
    required String body,
    required int simSlot,
    String priority = 'high',
  });

  Future<SmsMessage> resendSms(String id);

  Future<void> deleteMessage(String id);
}
