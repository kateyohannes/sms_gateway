import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';

class BackendSyncService {
  BackendSyncService({
    required this.smsService,
    required this.settingsRepository,
    required this.gatewayRepository,
    required this.httpGatewayServer,
    this.smsRepository,
    BackendApiClient? apiClient,
  })  : _apiClient = apiClient ?? BackendApiClient(),
        _ownsApiClient = apiClient == null;

  final SmsService smsService;
  final SettingsRepository settingsRepository;
  final GatewayRepository gatewayRepository;
  final HttpGatewayServer httpGatewayServer;
  final SmsRepository? smsRepository;
  final BackendApiClient _apiClient;
  final bool _ownsApiClient;

  Timer? _heartbeatTimer;
  Timer? _initialRegisterTimer;
  StreamSubscription<SystemSettings>? _settingsSub;
  SystemSettings? _lastSettings;
  bool _isRegistered = false;
  bool _isPulling = false;
  bool _disposed = false;
  DateTime? _lastSyncAt;
  final ListQueue<String> _claimedIds = ListQueue<String>();

  final String _deviceId = 'android_gw_${Platform.localHostname.hashCode.abs()}';
  final DateTime _startedAt = DateTime.now();

  String get deviceId => _deviceId;
  bool get isRegistered => _isRegistered;
  DateTime? get lastSyncAt => _lastSyncAt;

  void start() {
    if (_disposed) return;
    _heartbeatTimer?.cancel();
    _initialRegisterTimer?.cancel();
    _settingsSub?.cancel();

    _settingsSub = settingsRepository.watchSettings().listen(_onSettingsChanged);

    // 1. Initial registration after brief startup delay so HTTP server resolves LAN IP
    _initialRegisterTimer = Timer(const Duration(seconds: 2), () {
      if (!_disposed) {
        registerDevice();
      }
    });

    // 2. Periodic heartbeat + queue pull every 30 seconds
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_disposed) {
        sendHeartbeat();
      }
    });
  }

  void stop() {
    _initialRegisterTimer?.cancel();
    _initialRegisterTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _settingsSub?.cancel();
    _settingsSub = null;
  }

  Future<void> _onSettingsChanged(SystemSettings next) async {
    if (_disposed) return;
    final prev = _lastSettings;
    _lastSettings = next;
    if (prev == null) return;

    if (prev.gatewayEnabled && !next.gatewayEnabled) {
      await markOffline();
      return;
    }

    final connectionChanged = prev.apiEndpoint != next.apiEndpoint ||
        prev.apiKey != next.apiKey ||
        prev.authMethod != next.authMethod ||
        prev.serverPort != next.serverPort ||
        prev.gatewayEnabled != next.gatewayEnabled ||
        prev.simSlots != next.simSlots;

    if (connectionChanged && next.gatewayEnabled) {
      await registerDevice();
    }
  }

  Future<Map<String, dynamic>> _readTelemetry() async {
    try {
      return await smsService.getHardwareDiagnostics();
    } catch (_) {
      return {};
    }
  }

  List<Map<String, dynamic>> _buildSimSlotsPayload(
    List<dynamic> subscriptions,
    SystemSettings settings,
  ) {
    final slotEnabledMap = <int, bool>{
      for (final slot in settings.simSlots) slot.slotNumber: slot.isActive,
    };

    return subscriptions.map((s) {
      final slotNumber = (s.slotIndex as int) + 1;
      return {
        'slot_index': slotNumber,
        'carrier_name': s.carrierName,
        'phone_number': s.displayName,
        'is_default': s.slotIndex == 0,
        'is_active': slotEnabledMap[slotNumber] ?? true,
      };
    }).toList();
  }

  Future<bool> registerDevice() async {
    if (_disposed) return false;
    final settings = await settingsRepository.getSettings();
    _lastSettings ??= settings;
    final endpoint = settings.apiEndpoint.trim();

    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      return false;
    }

    try {
      final subscriptions = await smsService.getSubscriptions();
      final diag = await _readTelemetry();
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/register');

      final simSlots = _buildSimSlotsPayload(subscriptions, settings);
      final batteryLevel = (diag['batteryLevel'] as num?)?.toInt() ?? 100;
      final networkType = (diag['networkType'] as String?) ?? '';
      final networkOperator = (diag['networkOperator'] as String?) ?? '';
      final signalDesc = [networkOperator, networkType]
          .where((e) => e.trim().isNotEmpty)
          .join(' • ');
      final deviceModel = (diag['deviceModel'] as String?) ?? '';
      final deviceName = deviceModel.isNotEmpty
          ? '$deviceModel (${Platform.operatingSystem})'
          : 'Mobile Gateway (${Platform.operatingSystem})';

      final ipAddress = httpGatewayServer.localIp.isNotEmpty
          ? httpGatewayServer.localIp
          : '127.0.0.1';

      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.apiKey,
        authMethod: settings.authMethod,
        body: {
          'id': _deviceId,
          'name': deviceName,
          'ip_address': ipAddress,
          'port': httpGatewayServer.port,
          'battery_level': batteryLevel,
          'signal_strength': signalDesc.isNotEmpty ? signalDesc : 'Cellular Active',
          'sim_slots': simSlots,
        },
      );

      if (res.isSuccess) {
        _isRegistered = true;
        _lastSyncAt = DateTime.now();
        await gatewayRepository.recordLog(
          level: LogLevel.auth,
          message: 'Backend registered device $_deviceId ($ipAddress:${httpGatewayServer.port})',
        );
        await pullPendingMessages();
        return true;
      } else {
        await gatewayRepository.recordLog(
          level: LogLevel.error,
          message: 'Backend registration failed (${res.statusCode}): ${res.error ?? res.body}',
          isError: true,
        );
      }
    } catch (e) {
      await gatewayRepository.recordLog(
        level: LogLevel.error,
        message: 'Backend registration error: $e',
        isError: true,
      );
    }
    return false;
  }

  Future<bool> sendHeartbeat() async {
    if (_disposed) return false;
    final settings = await settingsRepository.getSettings();
    final endpoint = settings.apiEndpoint.trim();

    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      return false;
    }

    try {
      final diag = await _readTelemetry();
      final subscriptions = await smsService.getSubscriptions();
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/heartbeat');
      final uptimeSec = DateTime.now().difference(_startedAt).inSeconds;
      final batteryLevel = (diag['batteryLevel'] as num?)?.toInt() ?? 100;
      final networkType = (diag['networkType'] as String?) ?? '';
      final networkOperator = (diag['networkOperator'] as String?) ?? '';
      final signalDesc = [networkOperator, networkType]
          .where((e) => e.trim().isNotEmpty)
          .join(' • ');

      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.apiKey,
        authMethod: settings.authMethod,
        body: {
          'device_id': _deviceId,
          'battery_level': batteryLevel,
          'signal_strength': signalDesc.isNotEmpty ? signalDesc : 'Cellular Active',
          'uptime_sec': uptimeSec,
          'status': 'ONLINE',
          'sim_slots': _buildSimSlotsPayload(subscriptions, settings),
        },
      );

      if (res.statusCode == HttpStatus.notFound) {
        _isRegistered = false;
        return await registerDevice();
      }

      if (res.isSuccess) {
        _isRegistered = true;
        _lastSyncAt = DateTime.now();
        await pullPendingMessages();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> markOffline() async {
    final settings = await settingsRepository.getSettings();
    final endpoint = settings.apiEndpoint.trim();
    if (endpoint.isEmpty || !endpoint.startsWith('http')) {
      return false;
    }

    try {
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/offline');
      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.apiKey,
        authMethod: settings.authMethod,
        body: {'device_id': _deviceId},
      );
      _isRegistered = false;
      if (res.isSuccess) {
        await gatewayRepository.recordLog(
          level: LogLevel.auth,
          message: 'Device $_deviceId marked OFFLINE on backend',
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Claims and executes queued SMS messages from the Go backend (enables NAT/emulator setups).
  Future<int> pullPendingMessages() async {
    final repo = smsRepository;
    if (_disposed || _isPulling || repo == null) return 0;

    final settings = await settingsRepository.getSettings();
    final endpoint = settings.apiEndpoint.trim();
    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      return 0;
    }

    _isPulling = true;
    int processed = 0;

    try {
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/$_deviceId/pull?limit=10');
      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.apiKey,
        authMethod: settings.authMethod,
        body: const {},
      );

      if (!res.isSuccess || res.json == null) return 0;

      final data = res.json!['data'];
      if (data is! Map<String, dynamic>) return 0;
      final rawMessages = data['messages'];
      if (rawMessages is! List) return 0;

      for (final item in rawMessages) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final msgId = (map['id'] as String?) ?? '';
        final to = (map['recipient'] as String?) ?? '';
        final body = (map['body'] as String?) ?? '';
        final simSlot = (map['sim_slot'] as num?)?.toInt() ?? 1;
        final priority = (map['priority'] as String?) ?? 'high';

        if (msgId.isEmpty || to.isEmpty || body.isEmpty) continue;
        if (_claimedIds.contains(msgId)) continue;
        _rememberClaimed(msgId);

        final sw = Stopwatch()..start();
        final SmsMessage sentMsg;
        if (repo is HybridSmsRepository) {
          sentMsg = await repo.sendSms(
            recipient: to,
            body: body,
            simSlot: simSlot,
            priority: priority,
            customId: msgId,
            syncOutbound: false,
          );
        } else {
          sentMsg = await repo.sendSms(
            recipient: to,
            body: body,
            simSlot: simSlot,
            priority: priority,
          );
        }
        sw.stop();

        final now = DateTime.now();
        final ts =
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
        final isOk = sentMsg.status != SmsStatus.failed;
        await gatewayRepository.recordApiRequest(
          ApiRequestItem(
            id: msgId,
            method: 'PULL',
            path: '/v1/devices/$_deviceId/pull',
            statusCode: isOk ? 200 : 502,
            statusText: isOk ? '200 OK' : '502 DISPATCH_FAILED',
            rawPayload: jsonEncode({
              'id': msgId,
              'to': to,
              'message': body,
              'sim': simSlot,
              'priority': priority,
            }),
            timestamp: ts,
            clientIp: uri.host,
            authType: settings.authMethod,
            env: 'PROD',
            totalLatency: '${sw.elapsedMilliseconds}ms',
            breakdown: LatencyBreakdown(
              queueMs: 5,
              validationMs: 1,
              routingMs: 4,
              modemMs: sw.elapsedMilliseconds.clamp(1, 60000),
            ),
            pipelineSteps: [
              PipelineStepItem(title: 'Backend Pull', timestamp: ts, isCompleted: true, durationMs: 5),
              PipelineStepItem(title: 'Validate', timestamp: ts, isCompleted: true, durationMs: 1),
              PipelineStepItem(title: 'Route', timestamp: ts, isCompleted: true, durationMs: 4),
              PipelineStepItem(
                title: isOk ? 'Dispatched' : 'Failed',
                timestamp: ts,
                isCompleted: isOk,
                isError: !isOk,
                durationMs: sw.elapsedMilliseconds,
              ),
            ],
            traceLogs: [
              PipelineTraceItem(timestamp: ts, tag: '[PULL]', message: 'Claimed queued SMS $msgId from backend'),
              PipelineTraceItem(timestamp: ts, tag: '[RTE]', message: 'Routed to ${sentMsg.simUsed}'),
              PipelineTraceItem(
                timestamp: ts,
                tag: '[NET]',
                message: isOk ? 'Dispatched to cellular modem' : 'Dispatch failed: ${sentMsg.errorCode ?? "Modem error"}',
                isError: !isOk,
              ),
            ],
          ),
        );

        if (!isOk) {
          await _apiClient.postJson(
            _apiClient.resolveApiUrl(endpoint, '/webhooks/mobile/status'),
            apiKey: settings.apiKey,
            authMethod: settings.authMethod,
            body: {
              'event': 'sms.status_update',
              'id': msgId,
              'recipient': to,
              'status': 'FAILED',
              'errorCode': sentMsg.errorCode ?? 'DISPATCH_FAILED',
              'errorMessage': sentMsg.timeline.isNotEmpty ? (sentMsg.timeline.last.details ?? '') : '',
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            },
          );
        }

        processed++;
      }
    } catch (_) {
    } finally {
      _isPulling = false;
    }

    return processed;
  }

  /// Syncs an outbound SMS originated on the mobile device to the backend.
  Future<bool> syncOutboundSms(SmsMessage msg, {int simSlot = 1, int latencyMs = 0}) async {
    if (_disposed) return false;
    final settings = await settingsRepository.getSettings();
    final endpoint = settings.apiEndpoint.trim();
    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      return false;
    }

    try {
      final uri = _apiClient.resolveApiUrl(endpoint, '/webhooks/mobile/outbound');
      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.apiKey,
        authMethod: settings.authMethod,
        body: {
          'id': msg.id,
          'to': msg.fullRecipient ?? msg.recipient,
          'message': msg.body,
          'sim': simSlot,
          'sim_used': msg.simUsed,
          'priority': msg.priority,
          'device_id': _deviceId,
          'status': msg.status == SmsStatus.processing ? 'SENDING' : msg.status.label.toUpperCase(),
          'latency_ms': latencyMs,
          'error_code': msg.errorCode ?? '',
        },
      );
      return res.isSuccess;
    } catch (_) {
      return false;
    }
  }

  void _rememberClaimed(String id) {
    _claimedIds.addLast(id);
    while (_claimedIds.length > 200) {
      _claimedIds.removeFirst();
    }
  }

  void dispose() {
    _disposed = true;
    stop();
    if (_ownsApiClient) {
      _apiClient.close();
    }
  }
}
