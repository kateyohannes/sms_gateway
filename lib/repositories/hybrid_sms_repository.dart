import 'dart:async';
import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/sms_send_result.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';

typedef OutboundSmsSyncCallback = Future<void> Function(
  SmsMessage msg, {
  int simSlot,
  int latencyMs,
});

class HybridSmsRepository implements SmsRepository {
  HybridSmsRepository({
    required this.smsService,
    this.onOutboundSms,
    this.apiClient,
    this.settingsRepository,
  }) {
    _attachStreams();
    _initNativeListeners();
  }

  final SmsService smsService;
  OutboundSmsSyncCallback? onOutboundSms;
  BackendApiClient? apiClient;
  SettingsRepository? settingsRepository;

  void setOnOutboundSms(OutboundSmsSyncCallback? callback) {
    onOutboundSms = callback;
  }

  void attachBackend({
    required BackendApiClient apiClient,
    required SettingsRepository settingsRepository,
    Stream<Map<String, dynamic>>? sseStream,
  }) {
    this.apiClient = apiClient;
    this.settingsRepository = settingsRepository;
    _sseSub?.cancel();
    if (sseStream != null) {
      _sseSub = sseStream.listen(_handleBackendSseEvent);
    }
    unawaited(refreshFromBackend());
  }

  final _messagesController = StreamController<List<SmsMessage>>.broadcast();
  final List<SmsMessage> _messages = [];
  List<SmsSubscriptionInfo> _cachedSubscriptions = [];
  DateTime? _lastBackendSyncAt;
  Future<void>? _refreshInFlight;

  StreamSubscription? _incomingSubscription;
  StreamSubscription? _statusSubscription;
  StreamSubscription<Map<String, dynamic>>? _sseSub;

  void _attachStreams() {
    // 1. Listen immediately to live incoming SMS stream from native EventChannel
    _incomingSubscription = smsService.incomingSmsStream.listen(
      _handleIncomingEvent,
      onError: (_) {},
    );

    // 2. Listen immediately to native status updates (Sent / Delivered)
    _statusSubscription = smsService.smsStatusStream.listen(
      _handleStatusEvent,
      onError: (_) {},
    );
  }

  void _notifyListeners() {
    if (!_messagesController.isClosed) {
      _messagesController.add(List.unmodifiable(_messages));
    }
  }

  Future<void> _initNativeListeners() async {
    // 1. Detect active SIM card subscriptions
    await getActiveSubscriptions();

    // 2. Load real SMS from device content provider (if READ_SMS permission is granted)
    await _loadDeviceMessages();

    // 3. Fetch any buffered incoming messages received while app was backgrounded
    try {
      final buffered = await smsService.getBufferedIncomingMessages();
      for (final event in buffered) {
        _handleIncomingEvent(event);
      }
      if (buffered.isNotEmpty) {
        await smsService.clearMessageBuffer();
      }
    } catch (_) {}
  }

  Future<void> _loadDeviceMessages() async {
    try {
      final rawList = await smsService.getDeviceSmsMessages(limit: 100);
      for (final raw in rawList) {
        final id = (raw['id'] as String?) ?? 'sms_${DateTime.now().millisecondsSinceEpoch}';
        if (_messages.any((m) => m.id == id)) continue;

        final address = (raw['address'] as String?) ?? 'Unknown';
        final body = (raw['body'] as String?) ?? '';
        final dateMillis = (raw['dateMillis'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
        final date = DateTime.fromMillisecondsSinceEpoch(dateMillis);
        final ts = '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        final statusStr = (raw['status'] as String?) ?? 'DELIVERED';
        final isIncoming = (raw['isIncoming'] as bool?) ?? false;
        final subId = (raw['subscriptionId'] as num?)?.toInt();

        final simLabel = _resolveSimLabel(subscriptionId: subId);
        final masked = _maskRecipient(address);

        SmsStatus status = SmsStatus.delivered;
        if (statusStr == 'FAILED') {
          status = SmsStatus.failed;
        } else if (statusStr == 'SENT') {
          status = SmsStatus.sent;
        }

        final msg = SmsMessage(
          id: id,
          recipient: masked,
          fullRecipient: address,
          body: body,
          timestamp: ts,
          status: status,
          simUsed: simLabel,
          modemLatency: '280ms',
          priority: 'normal',
          timeline: [
            TimelineStep(
              title: isIncoming ? 'Received via Cellular Modem' : 'Dispatched via Cellular Modem',
              timestamp: '$ts:00 Z',
              isCompleted: true,
            ),
            TimelineStep(
              title: 'Processed into Gateway ($simLabel)',
              timestamp: '$ts:00.150 Z',
              isCompleted: true,
            ),
          ],
        );
        _messages.add(msg);
      }
      _notifyListeners();
    } catch (_) {}
  }

  String _maskRecipient(String address) {
    if (address.length > 7) {
      return '${address.substring(0, 4)} ••• ${address.substring(address.length - 3)}';
    }
    return address;
  }

  SmsStatus _parseBackendStatus(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'DELIVERED':
        return SmsStatus.delivered;
      case 'SENT':
        return SmsStatus.sent;
      case 'FAILED':
      case 'DELIVERYFAILED':
      case 'DELIVERY_FAILED':
        return SmsStatus.failed;
      case 'QUEUED':
        return SmsStatus.queued;
      case 'SENDING':
      case 'PROCESSING':
      default:
        return SmsStatus.processing;
    }
  }

  String _formatShortTime(String? isoStr) {
    final dt = isoStr != null ? DateTime.tryParse(isoStr)?.toLocal() : null;
    final t = dt ?? DateTime.now();
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  void _upsertFromBackendMap(Map<String, dynamic> map, {bool insertAtTop = false}) {
    final id = (map['id'] as String?) ?? '';
    if (id.isEmpty) return;

    final status = _parseBackendStatus(map['status'] as String?);
    final errorCode = map['error_code'] as String? ?? map['errorCode'] as String?;
    final simUsedRaw = map['sim_used'] as String?;
    final simSlot = (map['sim_slot'] as num?)?.toInt() ?? 1;
    final latencyMs = (map['latency_ms'] as num?)?.toInt() ?? 0;

    final existingIdx = _messages.indexWhere((m) => m.id == id);
    if (existingIdx >= 0) {
      final existing = _messages[existingIdx];
      if (existing.status != status ||
          (errorCode != null && errorCode.isNotEmpty && existing.errorCode != errorCode)) {
        _messages[existingIdx] = existing.copyWith(
          status: status,
          errorCode: errorCode ?? existing.errorCode,
          simUsed: (simUsedRaw != null && simUsedRaw.isNotEmpty) ? simUsedRaw : existing.simUsed,
        );
        _notifyListeners();
      }
      return;
    }

    final recipient = (map['recipient'] as String?) ?? '';
    final body = (map['body'] as String?) ?? '';
    if (recipient.isEmpty) return;

    final ts = _formatShortTime(map['created_at'] as String?);
    final simLabel = (simUsedRaw != null && simUsedRaw.isNotEmpty)
        ? simUsedRaw
        : _resolveSimLabel(slotIndex: (simSlot - 1).clamp(0, 10));

    final msg = SmsMessage(
      id: id,
      recipient: _maskRecipient(recipient),
      fullRecipient: recipient,
      body: body,
      timestamp: ts,
      status: status,
      simUsed: simLabel,
      modemLatency: latencyMs > 0 ? '${latencyMs}ms' : '—',
      errorCode: (errorCode != null && errorCode.isNotEmpty) ? errorCode : null,
      priority: (map['priority'] as String?) ?? 'normal',
      callbackUrl: map['callback_url'] as String?,
      timeline: [
        TimelineStep(
          title: 'Synced from Backend Gateway',
          timestamp: '$ts:00 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Status: ${status.label.toUpperCase()}',
          timestamp: '$ts:00.100 Z',
          isCompleted: status != SmsStatus.failed,
          isError: status == SmsStatus.failed,
          details: map['error_message'] as String?,
        ),
      ],
    );

    if (insertAtTop) {
      _messages.insert(0, msg);
    } else {
      _messages.add(msg);
    }
  }

  void _handleBackendSseEvent(Map<String, dynamic> event) {
    final name = event['event'] as String? ?? '';
    final data = event['data'];
    if (data is! Map<String, dynamic>) return;

    if (name == 'sms.created' ||
        name == 'sms.queued' ||
        name == 'sms.dispatched' ||
        name == 'sms.failed' ||
        name == 'sms.status_update') {
      _upsertFromBackendMap(data, insertAtTop: name == 'sms.created' || name == 'sms.queued');
      _notifyListeners();
    } else if (name == 'sms.incoming') {
      final sender = (data['sender'] as String?) ?? '';
      final id = (data['id'] as String?) ?? '';
      if (id.isEmpty || sender.isEmpty || _messages.any((m) => m.id == id)) return;
      _handleIncomingEvent(IncomingSmsEvent.fromMap(data));
    }
  }

  /// Hydrates outbound & inbound messages from the Go backend without blocking offline UX.
  Future<void> refreshFromBackend({bool force = false}) async {
    if (_refreshInFlight != null) {
      return _refreshInFlight!;
    }
    final client = apiClient;
    final settingsRepo = settingsRepository;
    if (client == null || settingsRepo == null) return;

    final now = DateTime.now();
    if (!force &&
        _lastBackendSyncAt != null &&
        now.difference(_lastBackendSyncAt!) < const Duration(seconds: 3)) {
      return;
    }

    final future = _performBackendRefresh(client, settingsRepo);
    _refreshInFlight = future;
    try {
      await future;
    } finally {
      _refreshInFlight = null;
      _lastBackendSyncAt = DateTime.now();
    }
  }

  Future<void> _performBackendRefresh(
    BackendApiClient client,
    SettingsRepository settingsRepo,
  ) async {
    try {
      final settings = await settingsRepo.getSettings();
      final endpoint = settings.apiEndpoint.trim();
      if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
        return;
      }

      final smsRes = await client
          .getJson(
            client.resolveApiUrl(endpoint, '/sms?per_page=50'),
            apiKey: settings.outgoingKey,
            authMethod: settings.outgoingAuthMethod,
            cacheFor: const Duration(seconds: 3),
          )
          .timeout(const Duration(milliseconds: 1500));

      if (smsRes.isSuccess && smsRes.json != null) {
        final list = smsRes.json!['data'];
        if (list is List) {
          for (final raw in list) {
            if (raw is Map) {
              _upsertFromBackendMap(Map<String, dynamic>.from(raw));
            }
          }
          _notifyListeners();
        }
      }
    } catch (_) {}
  }

  @override
  Future<List<SmsSubscriptionInfo>> getActiveSubscriptions() async {
    try {
      final subs = await smsService.getSubscriptions();
      if (subs.isNotEmpty) {
        _cachedSubscriptions = subs;
        return subs;
      }
    } catch (_) {}

    if (_cachedSubscriptions.isEmpty) {
      _cachedSubscriptions = [
        const SmsSubscriptionInfo(
          subscriptionId: -1,
          slotIndex: 0,
          displayName: 'SIM 1',
          carrierName: 'Cellular SIM',
          countryIso: '',
          isEmbedded: false,
        ),
      ];
    }
    return _cachedSubscriptions;
  }

  String _resolveSimLabel({int? subscriptionId, int? slotIndex}) {
    if (_cachedSubscriptions.isNotEmpty) {
      if (subscriptionId != null && subscriptionId >= 0) {
        final match = _cachedSubscriptions.firstWhere(
          (s) => s.subscriptionId == subscriptionId,
          orElse: () => _cachedSubscriptions.first,
        );
        return 'SIM ${match.slotIndex + 1} - ${match.carrierName}';
      }
      if (slotIndex != null && slotIndex >= 0 && slotIndex < _cachedSubscriptions.length) {
        final match = _cachedSubscriptions[slotIndex];
        return 'SIM ${match.slotIndex + 1} - ${match.carrierName}';
      }
      final first = _cachedSubscriptions.first;
      return 'SIM ${first.slotIndex + 1} - ${first.carrierName}';
    }

    final slotNum = (slotIndex != null && slotIndex >= 0) ? slotIndex + 1 : 1;
    return 'SIM $slotNum - Cellular';
  }

  void _handleIncomingEvent(IncomingSmsEvent event) {
    final now = DateTime.fromMillisecondsSinceEpoch(event.timestampMillis);
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final masked = _maskRecipient(event.sender);

    final simLabel = _resolveSimLabel(
      subscriptionId: event.subscriptionId,
      slotIndex: event.subscriptionId >= 0 ? event.subscriptionId : 0,
    );

    final newMsg = SmsMessage(
      id: event.id,
      recipient: masked,
      fullRecipient: event.sender,
      body: event.body,
      timestamp: ts,
      status: SmsStatus.delivered,
      simUsed: simLabel,
      modemLatency: '340ms',
      timeline: [
        TimelineStep(
          title: 'Incoming SMS Received by Android Modem',
          timestamp: '$ts:00 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Assembled PDU Body',
          timestamp: '$ts:00.120 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Processed into Gateway Pipeline ($simLabel)',
          timestamp: '$ts:00.250 Z',
          isCompleted: true,
        ),
      ],
    );

    _messages.removeWhere((m) => m.id == newMsg.id);
    _messages.insert(0, newMsg);
    _notifyListeners();
  }

  void _handleStatusEvent(SmsSendResult event) {
    final idx = _messages.indexWhere((m) => m.id == event.messageId);
    if (idx >= 0) {
      final existing = _messages[idx];
      final now = DateTime.now();
      final ts =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')} Z';
      SmsStatus newStatus = existing.status;
      TimelineStep? step;

      if (event.status == SmsDeliveryStatus.delivered) {
        newStatus = SmsStatus.delivered;
        step = TimelineStep(
          title: 'Delivered to Recipient Handset',
          timestamp: ts,
          isCompleted: true,
        );
      } else if (event.status == SmsDeliveryStatus.sent) {
        newStatus = SmsStatus.sent;
        step = TimelineStep(
          title: 'Sent via Carrier SMSC',
          timestamp: ts,
          isCompleted: true,
        );
      } else if (event.status == SmsDeliveryStatus.failed ||
          event.status == SmsDeliveryStatus.deliveryFailed) {
        newStatus = SmsStatus.failed;
        step = TimelineStep(
          title: 'Delivery Failed',
          timestamp: ts,
          isCompleted: false,
          isError: true,
          details: event.errorMessage ?? event.errorCode,
        );
      }

      final updatedTimeline = step != null ? [...existing.timeline, step] : existing.timeline;
      final updated = existing.copyWith(
        status: newStatus,
        errorCode: event.errorCode ?? existing.errorCode,
        timeline: updatedTimeline,
      );
      _messages[idx] = updated;
      _notifyListeners();
    }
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
    unawaited(refreshFromBackend());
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
    try {
      return _messages.firstWhere((m) => m.id == id);
    } catch (_) {
      return _messages.isNotEmpty ? _messages.first : null;
    }
  }

  @override
  Future<SmsMessage> sendSms({
    required String recipient,
    required String body,
    required int simSlot,
    String priority = 'high',
    String? customId,
    bool syncOutbound = true,
  }) async {
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final id = (customId != null && customId.trim().isNotEmpty)
        ? customId.trim()
        : 'sms_${now.millisecondsSinceEpoch.toRadixString(16)}';

    final masked = _maskRecipient(recipient);

    if (_cachedSubscriptions.isEmpty) {
      await getActiveSubscriptions();
    }

    int? targetSubscriptionId;
    if (simSlot > 0 && _cachedSubscriptions.isNotEmpty) {
      final matchingSub = _cachedSubscriptions.firstWhere(
        (s) => s.slotIndex == (simSlot - 1),
        orElse: () => _cachedSubscriptions.first,
      );
      targetSubscriptionId = matchingSub.subscriptionId >= 0 ? matchingSub.subscriptionId : null;
    }

    final simLabel = _resolveSimLabel(
      subscriptionId: targetSubscriptionId,
      slotIndex: simSlot > 0 ? simSlot - 1 : 0,
    );

    final sw = Stopwatch()..start();

    SmsSendResult sendResult;
    try {
      sendResult = await smsService.sendSms(
        phoneNumber: recipient,
        message: body,
        subscriptionId: targetSubscriptionId,
        messageId: id,
      );
    } catch (e) {
      sendResult = SmsSendResult(
        success: false,
        messageId: id,
        recipient: recipient,
        status: SmsDeliveryStatus.failed,
        errorMessage: e.toString(),
      );
    }
    sw.stop();

    final newMsg = SmsMessage(
      id: id,
      recipient: masked,
      fullRecipient: recipient,
      body: body,
      timestamp: ts,
      status: sendResult.success ? SmsStatus.processing : SmsStatus.failed,
      simUsed: simLabel,
      modemLatency: '${sw.elapsedMilliseconds}ms',
      errorCode: sendResult.errorCode,
      priority: priority,
      timeline: [
        TimelineStep(
          title: 'Request Received from Flutter Gateway',
          timestamp: '$ts:00.100 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: 'Dispatched to Android SmsManager ($simLabel)',
          timestamp: '$ts:00.220 Z',
          isCompleted: true,
        ),
        TimelineStep(
          title: sendResult.success ? 'Modem Transmission In-Progress' : 'Transmission Failed',
          timestamp: '$ts:00.420 Z',
          isCompleted: sendResult.success,
          isError: !sendResult.success,
          details: sendResult.errorMessage,
        ),
      ],
    );

    _messages.removeWhere((m) => m.id == newMsg.id);
    _messages.insert(0, newMsg);
    _notifyListeners();

    if (syncOutbound && onOutboundSms != null) {
      unawaited(onOutboundSms!(newMsg, simSlot: simSlot, latencyMs: sw.elapsedMilliseconds));
    }

    return newMsg;
  }

  @override
  Future<SmsMessage> resendSms(String id) async {
    final existing = await getMessageById(id);
    if (existing == null) throw Exception('Message not found');

    int simSlot = 1;
    if (existing.simUsed.contains('SIM 2') || existing.simUsed.contains('Slot 2')) {
      simSlot = 2;
    }

    return sendSms(
      recipient: existing.fullRecipient ?? existing.recipient,
      body: existing.body,
      simSlot: simSlot,
      priority: existing.priority,
    );
  }

  @override
  Future<void> deleteMessage(String id) async {
    _messages.removeWhere((m) => m.id == id);
    _notifyListeners();
  }

  void dispose() {
    _incomingSubscription?.cancel();
    _statusSubscription?.cancel();
    _sseSub?.cancel();
    _messagesController.close();
  }
}
