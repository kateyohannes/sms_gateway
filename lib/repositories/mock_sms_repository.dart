import 'dart:async';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';

class MockSmsRepository implements SmsRepository {
  MockSmsRepository() {
    _initData();
  }

  final _messagesController = StreamController<List<SmsMessage>>.broadcast();
  final List<SmsMessage> _messages = [];
  final List<SmsSubscriptionInfo> _subscriptions = const [
    SmsSubscriptionInfo(
      subscriptionId: 0,
      slotIndex: 0,
      displayName: 'SIM 1 - MTN',
      carrierName: 'MTN Network',
      countryIso: 'et',
    ),
    SmsSubscriptionInfo(
      subscriptionId: 1,
      slotIndex: 1,
      displayName: 'SIM 2 - Telebirr',
      carrierName: 'Telebirr Cellular',
      countryIso: 'et',
    ),
  ];

  void _initData() {
    _messages.addAll([
      const SmsMessage(
        id: 'sms_01JZ8F3A9',
        recipient: '+251 911 ••• 421',
        fullRecipient: '+251911482421',
        body: 'Your verification code is 482910.',
        timestamp: '05:23',
        status: SmsStatus.delivered,
        simUsed: 'SIM 1 - MTN',
        modemLatency: '842ms',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '10:42:01.123 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Queued',
            timestamp: '10:42:01.150 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Sent to Modem',
            timestamp: '10:42:01.890 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Carrier Accepted',
            timestamp: '10:42:02.301 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Delivered',
            timestamp: '10:42:03.112 Z',
            isCompleted: true,
          ),
        ],
      ),
      const SmsMessage(
        id: 'sms_02KA9B1C2',
        recipient: '+251 922 ••• 812',
        fullRecipient: '+251922883812',
        body: 'Your order #78291 has been confirmed and is being packaged for delivery.',
        timestamp: '05:20',
        status: SmsStatus.processing,
        simUsed: 'SIM 1 - MTN',
        modemLatency: '1,200ms',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '05:20:00.100 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Queued',
            timestamp: '05:20:00.120 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Sent to Modem',
            timestamp: '05:20:01.050 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Carrier In-Transit',
            timestamp: '05:20:01.320 Z',
            isCompleted: false,
          ),
        ],
      ),
      const SmsMessage(
        id: 'sms_03LB4D5E6',
        recipient: '+251 933 ••• 102',
        fullRecipient: '+251933091102',
        body: 'Verification code: 182931',
        timestamp: '05:18',
        status: SmsStatus.failed,
        simUsed: 'SIM 2 - Telebirr',
        modemLatency: '3,400ms',
        errorCode: 'ERR_MODEM_04',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '05:18:00.110 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Queued',
            timestamp: '05:18:00.140 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Modem AT Handshake Failed',
            timestamp: '05:18:03.540 Z',
            isCompleted: false,
            isError: true,
            details: 'SIM 2 reported OOS (Out of Service) after 3 retries.',
          ),
        ],
      ),
      const SmsMessage(
        id: 'sms_04MC7F8G9',
        recipient: '+251 944 ••• 993',
        fullRecipient: '+251944882993',
        body: 'Security alert: login from new device (Safari on macOS).',
        timestamp: '05:02',
        status: SmsStatus.delivered,
        simUsed: 'SIM 1 - MTN',
        modemLatency: '680ms',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '05:02:00.100 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Delivered',
            timestamp: '05:02:01.200 Z',
            isCompleted: true,
          ),
        ],
      ),
      const SmsMessage(
        id: 'sms_05ND8H9J0',
        recipient: '+1 555 ••• 0192',
        fullRecipient: '+15550192482',
        body: 'Your password reset token is 994-102. Valid for 10 minutes.',
        timestamp: '04:45',
        status: SmsStatus.sent,
        simUsed: 'SIM 1 - MTN',
        modemLatency: '910ms',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '04:45:00.100 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Sent to Carrier',
            timestamp: '04:45:01.010 Z',
            isCompleted: true,
          ),
        ],
      ),
      const SmsMessage(
        id: 'sms_06PE9K0L1',
        recipient: '+44 791 ••• 882',
        fullRecipient: '+447918882910',
        body: 'Payment received: 45.00 USD from John Doe. Invoice #INV-9281.',
        timestamp: '04:30',
        status: SmsStatus.delivered,
        simUsed: 'SIM 1 - MTN',
        modemLatency: '720ms',
        timeline: [
          TimelineStep(
            title: 'Request Received',
            timestamp: '04:30:00.080 Z',
            isCompleted: true,
          ),
          TimelineStep(
            title: 'Delivered',
            timestamp: '04:30:01.100 Z',
            isCompleted: true,
          ),
        ],
      ),
    ]);
  }

  @override
  Stream<List<SmsMessage>> watchMessages({
    SmsStatus? status,
    String? searchQuery,
  }) {
    return _messagesController.stream.map((list) => _filterList(list, status, searchQuery));
  }

  @override
  Future<List<SmsMessage>> getMessages({
    SmsStatus? status,
    String? searchQuery,
  }) async {
    await Future.delayed(const Duration(milliseconds: 100));
    return _filterList(_messages, status, searchQuery);
  }

  List<SmsMessage> _filterList(
    List<SmsMessage> list,
    SmsStatus? status,
    String? searchQuery,
  ) {
    var result = list;
    if (status != null && status != SmsStatus.all) {
      result = result.where((m) => m.status == status).toList();
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      result = result.where((m) {
        return m.recipient.toLowerCase().contains(q) ||
            (m.fullRecipient != null && m.fullRecipient!.toLowerCase().contains(q)) ||
            m.body.toLowerCase().contains(q) ||
            m.id.toLowerCase().contains(q);
      }).toList();
    }
    return List.unmodifiable(result);
  }

  @override
  Future<SmsMessage?> getMessageById(String id) async {
    await Future.delayed(const Duration(milliseconds: 80));
    try {
      return _messages.firstWhere((m) => m.id == id);
    } catch (_) {
      return _messages.isNotEmpty ? _messages.first : null;
    }
  }

  @override
  Future<List<SmsSubscriptionInfo>> getActiveSubscriptions() async {
    await Future.delayed(const Duration(milliseconds: 50));
    return List.unmodifiable(_subscriptions);
  }

  @override
  Future<SmsMessage> sendSms({
    required String recipient,
    required String body,
    required int simSlot,
    String priority = 'high',
  }) async {
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final id = 'sms_${now.millisecondsSinceEpoch.toRadixString(16)}';

    String masked = recipient;
    if (recipient.length > 7) {
      masked = '${recipient.substring(0, 4)} ••• ${recipient.substring(recipient.length - 3)}';
    }

    final newMsg = SmsMessage(
      id: id,
      recipient: masked,
      fullRecipient: recipient,
      body: body,
      timestamp: ts,
      status: SmsStatus.delivered,
      simUsed: simSlot == 1 ? 'SIM 1 - MTN' : 'SIM 2 - Telebirr',
      modemLatency: '820ms',
      priority: priority,
      timeline: [
        TimelineStep(
          title: 'Request Received',
          timestamp: '$ts:00.100 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Queued',
          timestamp: '$ts:00.120 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Sent to Modem',
          timestamp: '$ts:00.540 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Carrier Accepted',
          timestamp: '$ts:00.780 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Delivered',
          timestamp: '$ts:01.020 Z',
          isCompleted: true,
        ),
      ],
    );

    _messages.insert(0, newMsg);
    _messagesController.add(List.unmodifiable(_messages));
    return newMsg;
  }

  @override
  Future<SmsMessage> resendSms(String id) async {
    final existing = await getMessageById(id);
    if (existing == null) {
      throw Exception('Message not found');
    }

    final updated = existing.copyWith(
      status: SmsStatus.delivered,
      modemLatency: '780ms',
      simUsed: 'SIM 1 - MTN',
      timeline: [
        const TimelineStep(
          title: 'Retry Request Enqueued',
          timestamp: 'Just now',
          isCompleted: true,
        ),
        const TimelineStep(
          title: 'Rerouted to SIM 1 - MTN',
          timestamp: 'Just now',
          isCompleted: true,
        ),
        const TimelineStep(
          title: 'Delivered',
          timestamp: 'Just now',
          isCompleted: true,
        ),
      ],
    );

    final idx = _messages.indexWhere((m) => m.id == id);
    if (idx >= 0) {
      _messages[idx] = updated;
      _messagesController.add(List.unmodifiable(_messages));
    }
    return updated;
  }

  @override
  Future<void> deleteMessage(String id) async {
    _messages.removeWhere((m) => m.id == id);
    _messagesController.add(List.unmodifiable(_messages));
  }
}
