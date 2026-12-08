import 'dart:async';
import 'dart:collection';
import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/models/sms_send_result.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';

class WebhookForwarderService {
  WebhookForwarderService({
    required this.smsService,
    required this.settingsRepository,
    required this.gatewayRepository,
    BackendApiClient? apiClient,
  })  : _apiClient = apiClient ?? BackendApiClient(),
        _ownsApiClient = apiClient == null {
    _startListening();
  }

  final SmsService smsService;
  final SettingsRepository settingsRepository;
  final GatewayRepository gatewayRepository;
  final BackendApiClient _apiClient;
  final bool _ownsApiClient;

  StreamSubscription? _incomingSub;
  StreamSubscription? _statusSub;

  // Bounded map: messageId -> custom callback_url provided in the HTTP request payload
  final LinkedHashMap<String, String> _customCallbackUrls = LinkedHashMap<String, String>();
  static const int _maxCallbackEntries = 500;

  void _startListening() {
    // 1. Forward incoming SMS to configured webhook endpoint
    _incomingSub = smsService.incomingSmsStream.listen((event) {
      _forwardIncomingSms(event);
    });

    // 2. Forward outbound SMS delivery/status updates back to per-message callback URL or global webhook
    _statusSub = smsService.smsStatusStream.listen((result) {
      _forwardStatusCallback(result);
    });
  }

  /// Register a specific webhook callback URL for an outbound SMS message.
  void registerCallbackUrl(String messageId, String callbackUrl) {
    final trimmed = callbackUrl.trim();
    final uri = Uri.tryParse(trimmed);
    final valid = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
    if (valid) {
      if (_customCallbackUrls.length >= _maxCallbackEntries) {
        _customCallbackUrls.remove(_customCallbackUrls.keys.first);
      }
      _customCallbackUrls[messageId] = trimmed;
    }
  }

  Future<void> _forwardIncomingSms(IncomingSmsEvent event) async {
    final settings = await settingsRepository.getSettings();
    final endpoint = settings.apiEndpoint.trim();

    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      return;
    }

    try {
      final uri = _apiClient.resolveWebhookUrl(endpoint, '/webhooks/mobile/incoming');
      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
        body: {
          'event': 'sms.received',
          'id': event.id,
          'sender': event.sender,
          'body': event.body,
          'timestamp': event.timestampMillis,
          'subscriptionId': event.subscriptionId,
        },
      );

      if (res.isSuccess) {
        await gatewayRepository.recordLog(
          level: LogLevel.sms,
          message: 'Forwarded incoming SMS from ${event.sender} -> ${uri.path}',
        );
      } else {
        await gatewayRepository.recordLog(
          level: LogLevel.error,
          message: 'Incoming webhook failed (${res.statusCode}): ${res.error ?? res.body}',
          isError: true,
        );
      }
    } catch (_) {}
  }

  String _formatDeliveryStatus(SmsDeliveryStatus status) {
    return switch (status) {
      SmsDeliveryStatus.queued => 'QUEUED',
      SmsDeliveryStatus.sending => 'SENDING',
      SmsDeliveryStatus.sent => 'SENT',
      SmsDeliveryStatus.delivered => 'DELIVERED',
      SmsDeliveryStatus.failed => 'FAILED',
      SmsDeliveryStatus.deliveryFailed => 'DELIVERY_FAILED',
    };
  }

  Future<void> _forwardStatusCallback(SmsSendResult result) async {
    final settings = await settingsRepository.getSettings();
    final globalEndpoint = settings.apiEndpoint.trim();

    final isTerminal = result.status == SmsDeliveryStatus.delivered ||
        result.status == SmsDeliveryStatus.failed ||
        result.status == SmsDeliveryStatus.deliveryFailed;
    final customUrl = isTerminal
        ? _customCallbackUrls.remove(result.messageId)
        : _customCallbackUrls[result.messageId];

    final targets = <({Uri uri, bool isCustom})>[];
    if (customUrl != null && customUrl.startsWith('http')) {
      targets.add((uri: Uri.parse(customUrl), isCustom: true));
    }
    if (globalEndpoint.isNotEmpty && globalEndpoint.startsWith('http') && settings.gatewayEnabled) {
      final globalUri = _apiClient.resolveWebhookUrl(globalEndpoint, '/webhooks/mobile/status');
      if (targets.every((t) => t.uri.toString() != globalUri.toString())) {
        targets.add((uri: globalUri, isCustom: false));
      }
    }

    if (targets.isEmpty) return;

    final statusStr = _formatDeliveryStatus(result.status);
    final payload = {
      'event': 'sms.status_update',
      'id': result.messageId,
      'recipient': result.recipient,
      'status': statusStr,
      'errorCode': result.errorCode,
      'errorMessage': result.errorMessage,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    for (final target in targets) {
      try {
        // Caller-supplied URLs never receive the API key; they get an HMAC signature instead.
        final res = await _apiClient.postJson(
          target.uri,
          apiKey: target.isCustom ? '' : settings.outgoingKey,
          authMethod: settings.outgoingAuthMethod,
          signingSecret: target.isCustom ? settings.apiKey : null,
          body: payload,
        );

        if (res.isSuccess) {
          await gatewayRepository.recordLog(
            level: statusStr == 'FAILED' || statusStr == 'DELIVERY_FAILED'
                ? LogLevel.error
                : LogLevel.delivery,
            message: 'Status webhook ($statusStr) -> ${result.recipient} [${target.uri.path}]',
            isError: statusStr == 'FAILED' || statusStr == 'DELIVERY_FAILED',
          );
        } else if (settings.alertApiFailed) {
          await gatewayRepository.recordLog(
            level: LogLevel.error,
            message: 'Status callback error (${res.statusCode}) for ${result.messageId}',
            isError: true,
          );
        }
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>> testWebhookEndpoint({
    required String url,
    required String apiKey,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final settings = await settingsRepository.getSettings();
      final uri = Uri.parse(url.trim());
      final res = await _apiClient.postJson(
        uri,
        apiKey: apiKey,
        authMethod: settings.authMethod,
        body: {
          'event': 'gateway.ping',
          'timestamp': DateTime.now().toIso8601String(),
          'message': 'SMS Mobile Gateway Webhook Probe Test',
        },
      );
      stopwatch.stop();

      if (res.error != null) {
        return {
          'success': false,
          'statusCode': 0,
          'latencyMs': stopwatch.elapsedMilliseconds,
          'error': res.error,
        };
      }

      return {
        'success': res.isSuccess,
        'statusCode': res.statusCode,
        'latencyMs': stopwatch.elapsedMilliseconds,
        'responseBody': res.body.length > 500 ? '${res.body.substring(0, 500)}...' : res.body,
      };
    } catch (e) {
      stopwatch.stop();
      return {
        'success': false,
        'statusCode': 0,
        'latencyMs': stopwatch.elapsedMilliseconds,
        'error': e.toString(),
      };
    }
  }

  void dispose() {
    _incomingSub?.cancel();
    _statusSub?.cancel();
    if (_ownsApiClient) {
      _apiClient.close();
    }
  }
}
