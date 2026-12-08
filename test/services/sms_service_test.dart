import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';

void main() {
  group('SmsService & HybridSmsRepository Tests', () {
    late MockSmsService smsService;
    late HybridSmsRepository repository;

    setUp(() {
      smsService = MockSmsService();
      repository = HybridSmsRepository(smsService: smsService);
    });

    tearDown(() {
      repository.dispose();
    });

    test('Checks permissions and reports all granted by default', () async {
      final report = await smsService.checkPermissions();
      expect(report.allGranted, isTrue);
      expect(report.sendSms.isGranted, isTrue);
      expect(report.receiveSms.isGranted, isTrue);
    });

    test('Queries device capability and dual-SIM subscriptions', () async {
      final cap = await smsService.getDeviceCapability();
      expect(cap.isSupported, isTrue);
      expect(cap.hasSimCard, isTrue);
      expect(cap.isDualSimSupported, isTrue);
      expect(cap.activeSubscriptionCount, 2);

      final subs = await smsService.getSubscriptions();
      expect(subs.length, 2);
      expect(subs.first.displayName, 'SIM 1 - MTN');
      expect(subs[1].displayName, 'SIM 2 - Telebirr');
    });

    test('Sends SMS successfully via native bridge and receives delivery updates', () async {
      final msg = await repository.sendSms(
        recipient: '+251911482421',
        body: 'Automated gateway dispatch test',
        simSlot: 1,
      );

      expect(msg.body, 'Automated gateway dispatch test');
      expect(msg.status, SmsStatus.processing);

      // Wait for status events (Sent -> Delivered)
      await Future.delayed(const Duration(milliseconds: 350));

      final updated = await repository.getMessageById(msg.id);
      expect(updated?.status, SmsStatus.delivered);
    });

    test('Handles permission denial gracefully during SMS send', () async {
      smsService.setPermissions(SmsPermissionReport.allDenied());

      final msg = await repository.sendSms(
        recipient: '+251911482421',
        body: 'Should fail with permission denied',
        simSlot: 1,
      );

      expect(msg.status, SmsStatus.failed);
      expect(msg.errorCode, 'SMS_PERMISSION_DENIED');
    });

    test('Receives incoming SMS broadcast event and inserts into repository', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final incoming = IncomingSmsEvent(
        id: 'inc_test_101',
        sender: '+251933091102',
        body: 'Inbound customer SMS response',
        timestampMillis: now,
        subscriptionId: 0,
      );

      smsService.emitIncomingMessage(incoming);
      await Future.delayed(const Duration(milliseconds: 50));

      final messages = await repository.getMessages();
      expect(messages.any((m) => m.id == 'inc_test_101'), isTrue);

      final found = messages.firstWhere((m) => m.id == 'inc_test_101');
      expect(found.body, 'Inbound customer SMS response');
      expect(found.fullRecipient, '+251933091102');
    });

    test('Detects active SIM cards dynamically and binds them to SMS dispatch', () async {
      final detectedSims = await repository.getActiveSubscriptions();
      expect(detectedSims.isNotEmpty, isTrue);
      expect(detectedSims.first.slotIndex, 0);

      final msg = await repository.sendSms(
        recipient: '+251922883812',
        body: 'Dynamic SIM detection test',
        simSlot: 2,
      );

      expect(msg.simUsed, contains('SIM 2'));
    });
  });
}
