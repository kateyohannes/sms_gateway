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
        prev.outgoingKey != next.outgoingKey ||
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

  /// The id this phone uses on the backend: the enrolled id, else the local default.
  String _idFor(SystemSettings settings) =>
      settings.enrolledDeviceId.isNotEmpty ? settings.enrolledDeviceId : _deviceId;

  /// Device details sent on registration and enrollment.
  Future<Map<String, dynamic>> _deviceDetails(SystemSettings settings) async {
    final subscriptions = await smsService.getSubscriptions();
    final diag = await _readTelemetry();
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
    return {
      'name': deviceName,
      'ip_address': ipAddress,
      'port': httpGatewayServer.port,
      'battery_level': batteryLevel,
      'signal_strength': signalDesc.isNotEmpty ? signalDesc : 'Cellular Active',
      'sim_slots': _buildSimSlotsPayload(subscriptions, settings),
    };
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
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/register');
      final details = await _deviceDetails(settings);
      final id = _idFor(settings);

      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
        body: {'id': id, ...details},
      );

      if (res.isSuccess) {
        _isRegistered = true;
        _lastSyncAt = DateTime.now();
        await gatewayRepository.recordLog(
          level: LogLevel.auth,
          message: 'Backend registered device $id (${details['ip_address']}:${httpGatewayServer.port})',
        );
        await pullPendingMessages();
        return true;
      } else if (res.statusCode == HttpStatus.unauthorized) {
        await _onUnauthorized(settings);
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

  /// A 401 from the backend means this phone has no valid device token: it was
  /// never enrolled, or an admin revoked it. Drop stale credentials and say so.
  Future<void> _onUnauthorized(SystemSettings settings) async {
    _isRegistered = false;
    await _apiClient.cache?.markNotTokenized();
    if (settings.isEnrolled) {
      await settingsRepository.saveSettings(settings.withoutEnrollment());
      await gatewayRepository.recordLog(
        level: LogLevel.error,
        message: 'Backend rejected this device token (revoked). Enroll again in Settings → Device enrollment.',
        isError: true,
      );
    } else {
      await gatewayRepository.recordLog(
        level: LogLevel.error,
        message: 'Backend requires enrollment: open Settings → Device enrollment and enter a code from the dashboard.',
        isError: true,
      );
    }
  }

  /// Redeems a one-time enrollment code from the dashboard. On success the phone
  /// stores its device token and gateway secret, switches to [endpoint], and registers.
  Future<EnrollmentResult> enroll({required String endpoint, required String code}) async {
    final url = endpoint.trim();
    if (!url.startsWith('http')) {
      return const EnrollmentResult.failure('Backend URL must start with http:// or https://');
    }
    if (code.replaceAll(RegExp(r'[\s-]'), '').length != 12) {
      return const EnrollmentResult.failure('Enter the 12-character code, e.g. K7QM-2XRD-9PWA');
    }
    final settings = await settingsRepository.getSettings();
    try {
      final details = await _deviceDetails(settings);
      final res = await _apiClient.postJson(
        _apiClient.resolveApiUrl(url, '/devices/enroll'),
        apiKey: '',
        authMethod: settings.authMethod,
        body: {'code': code.trim(), 'id': _deviceId, ...details},
      );
      final data = res.json?['data'];
      if (!res.isSuccess || data is! Map) {
        final msg = (res.json?['error_message'] as String?) ?? res.error ?? 'HTTP ${res.statusCode}';
        await gatewayRepository.recordLog(level: LogLevel.error, message: 'Enrollment failed: $msg', isError: true);
        return EnrollmentResult.failure(res.statusCode == 0 ? 'Cannot reach $url — same Wi-Fi? correct port?' : msg);
      }
      final device = (data['device'] as Map?) ?? const {};
      final enrolledId = (device['id'] as String?) ?? _deviceId;
      // Mark verified before saving: saving wakes the enrollment gate, which
      // would otherwise re-check the brand-new token against the backend.
      await _apiClient.cache?.markTokenized(verified: true);
      await settingsRepository.saveSettings(settings.copyWith(
        apiEndpoint: url,
        deviceToken: data['device_token'] as String? ?? '',
        gatewaySecret: data['gateway_secret'] as String? ?? '',
        enrolledDeviceId: enrolledId,
        enrolledAt: DateTime.now().toUtc().toIso8601String(),
        gatewayEnabled: true,
      ));
      await gatewayRepository.recordLog(level: LogLevel.auth, message: 'Enrolled with backend as $enrolledId');
      await registerDevice();
      return EnrollmentResult.success(enrolledId);
    } catch (e) {
      return EnrollmentResult.failure('Enrollment error: $e');
    }
  }

  /// Forgets this phone's enrollment locally (an admin can also revoke it on the backend).
  Future<void> forgetEnrollment() async {
    final settings = await settingsRepository.getSettings();
    await markOffline();
    await settingsRepository.saveSettings(settings.withoutEnrollment());
    await _apiClient.cache?.markNotTokenized();
    await gatewayRepository.recordLog(level: LogLevel.auth, message: 'Enrollment removed from this phone');
  }

  /// Asks the backend whether this phone's device token is still valid
  /// (GET /v1/devices/verify). A confirmation younger than [maxAge] is reused
  /// from Hive instead of calling the backend. Returns false only when the
  /// phone is definitely not tokenized: no token, or the backend rejected it
  /// (which also clears the stale credentials). If the backend is unreachable
  /// the stored token is trusted, so an outage never locks the phone out.
  Future<bool> verifyEnrollment({Duration maxAge = const Duration(hours: 1)}) async {
    final settings = await settingsRepository.getSettings();
    final cache = _apiClient.cache;
    if (!settings.isEnrolled) {
      await cache?.markNotTokenized();
      return false;
    }
    final verifiedAt = cache?.verifiedAt;
    if (verifiedAt != null && DateTime.now().difference(verifiedAt) < maxAge) {
      return true;
    }
    final res = await _apiClient.getJson(
      _apiClient.resolveApiUrl(settings.apiEndpoint, '/devices/verify'),
      apiKey: settings.outgoingKey,
      authMethod: settings.outgoingAuthMethod,
    );
    if (res.isSuccess && res.json?['data']?['tokenized'] == true) {
      await cache?.markTokenized(verified: true);
      return true;
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      // Backends built before /devices/verify answer it with 401 too (their
      // router treats it as the admin-only /devices/{id}). Confirm with a
      // heartbeat, which every backend version authenticates with the device
      // token; a heartbeat 401 clears the credentials itself.
      if (await sendHeartbeat()) {
        await cache?.markTokenized(verified: true);
        return true;
      }
      return (await settingsRepository.getSettings()).isEnrolled;
    }
    await cache?.markTokenized(verified: false);
    return true;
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
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
        body: {
          'device_id': _idFor(settings),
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
      if (res.statusCode == HttpStatus.unauthorized) {
        await _onUnauthorized(settings);
        return false;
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
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
        body: {'device_id': _idFor(settings)},
      );
      _isRegistered = false;
      if (res.isSuccess) {
        await gatewayRepository.recordLog(
          level: LogLevel.auth,
          message: 'Device ${_idFor(settings)} marked OFFLINE on backend',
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
      final uri = _apiClient.resolveApiUrl(endpoint, '/devices/${_idFor(settings)}/pull?limit=10');
      final res = await _apiClient.postJson(
        uri,
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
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
            path: '/v1/devices/${_idFor(settings)}/pull',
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
            apiKey: settings.outgoingKey,
            authMethod: settings.outgoingAuthMethod,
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
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
        body: {
          'id': msg.id,
          'to': msg.fullRecipient ?? msg.recipient,
          'message': msg.body,
          'sim': simSlot,
          'sim_used': msg.simUsed,
          'priority': msg.priority,
          'device_id': _idFor(settings),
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

/// Outcome of [BackendSyncService.enroll].
class EnrollmentResult {
  const EnrollmentResult.success(this.deviceId)
      : ok = true,
        error = null;
  const EnrollmentResult.failure(this.error)
      : ok = false,
        deviceId = null;

  final bool ok;
  final String? deviceId;
  final String? error;
}
