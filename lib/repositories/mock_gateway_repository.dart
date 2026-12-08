import 'dart:async';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/models/gateway_metrics.dart';
import 'package:sms_mobile_gateway/models/hardware_status.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';

class MockGatewayRepository implements GatewayRepository {
  MockGatewayRepository() {
    _initData();
  }

  final _metricsController = StreamController<GatewayMetrics>.broadcast();
  final _logsController = StreamController<List<LogEntry>>.broadcast();
  final _requestsController = StreamController<List<ApiRequestItem>>.broadcast();

  GatewayMetrics _metrics = const GatewayMetrics(
    smsSentToday: 1248,
    smsSentGrowth: '+12.4%',
    deliveryRate: 98.7,
    throughput: 1.8,
    throughputUnit: '1.8/sec Requests',
    isOnline: true,
    statusText: 'ONLINE',
    activeSimCount: 1,
    totalSimCount: 2,
    queuedCount: 2,
    failedCount: 14,
    uptime: '99.98%',
    averageLatency: '742ms',
  );

  final List<LogEntry> _logs = [];
  final List<ApiRequestItem> _requests = [];

  void _initData() {
    _logs.addAll([
      const LogEntry(
        id: 'log-1',
        timestamp: '05:21:43.218',
        level: LogLevel.request,
        message: 'POST /api/v1/sms',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-2',
        timestamp: '05:21:43.221',
        level: LogLevel.auth,
        message: 'API key validated',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-3',
        timestamp: '05:21:43.224',
        level: LogLevel.sms,
        message: '+251 9••••••42',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-4',
        timestamp: '05:21:43.228',
        level: LogLevel.modem,
        message: 'Sending message... ●',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-5',
        timestamp: '05:21:44.031',
        level: LogLevel.sent,
        message: 'Message ID: sms_8f31a2',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-6',
        timestamp: '05:21:45.812',
        level: LogLevel.delivery,
        message: 'Delivered ✓',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-7',
        timestamp: '05:21:45.813',
        level: LogLevel.response,
        message: 'HTTP 200',
        timeAgo: '2 sec ago',
      ),
      const LogEntry(
        id: 'log-8',
        timestamp: '05:22:01.120',
        level: LogLevel.request,
        message: 'POST /api/v1/sms',
        timeAgo: '1m 55s ago',
      ),
      const LogEntry(
        id: 'log-9',
        timestamp: '05:22:01.124',
        level: LogLevel.error,
        message: 'SIM unavailable',
        isError: true,
        timeAgo: '1m 55s ago',
      ),
      const LogEntry(
        id: 'log-10',
        timestamp: '10:41:45',
        level: LogLevel.delivery,
        message: 'SMS delivered to +44 7••••••91',
        timeAgo: '22 sec ago',
      ),
      const LogEntry(
        id: 'log-11',
        timestamp: '10:41:43',
        level: LogLevel.request,
        message: 'Request received POST /api/v1/sms',
        timeAgo: '24 sec ago',
      ),
      const LogEntry(
        id: 'log-12',
        timestamp: '10:40:12',
        level: LogLevel.error,
        message: 'Failed to route SMS to carrier: timeout',
        isError: true,
        timeAgo: '1m 55s ago',
      ),
    ]);

    _requests.add(
      const ApiRequestItem(
        id: 'req_8f9b2c-4d1a-9e3f',
        method: 'POST',
        path: '/api/v1/sms',
        statusCode: 200,
        statusText: '200 OK',
        rawPayload: '{\n  "to": "+251911XXXXXX",\n  "message": "Your verification code is 482910.",\n  "callback_url": "https://api.client.com/webhook/sms",\n  "priority": "high"\n}',
        timestamp: '05:21:43.218',
        clientIp: '192.168.1.45',
        authType: 'Bearer Token',
        env: 'PROD',
        totalLatency: '124ms',
        breakdown: LatencyBreakdown(
          queueMs: 12,
          validationMs: 2,
          routingMs: 14,
          modemMs: 96,
        ),
        pipelineSteps: [
          PipelineStepItem(
            title: 'API Request',
            timestamp: '10:42:01.100',
            isCompleted: true,
            durationMs: 25,
          ),
          PipelineStepItem(
            title: 'Validate',
            timestamp: '10:42:01.125',
            isCompleted: true,
            durationMs: 2,
          ),
          PipelineStepItem(
            title: 'Queue',
            timestamp: '10:42:01.150',
            isCompleted: true,
            durationMs: 12,
          ),
          PipelineStepItem(
            title: 'Route',
            timestamp: '10:42:01.172',
            isCompleted: true,
            durationMs: 14,
          ),
          PipelineStepItem(
            title: 'Network',
            timestamp: '10:42:01.190',
            isCompleted: true,
            durationMs: 71,
          ),
          PipelineStepItem(
            title: 'Delivered',
            timestamp: '10:42:02.301',
            isCompleted: true,
          ),
        ],
        traceLogs: [
          PipelineTraceItem(
            timestamp: '10:42:01.100',
            tag: '[RECV]',
            message: 'POST /v1/messages {"to": "+15550192", "body": "Auth code: 9482"}',
          ),
          PipelineTraceItem(
            timestamp: '10:42:01.125',
            tag: '[VALD]',
            message: 'Schema valid. Rate limit OK (45/1000).',
          ),
          PipelineTraceItem(
            timestamp: '10:42:01.150',
            tag: '[QUE]',
            message: 'Assigned to priority_queue_high (pos: 1)',
          ),
          PipelineTraceItem(
            timestamp: '10:42:01.172',
            tag: '[RTE]',
            message: 'Routing to SIM_POOL_A (Node: sim_1_us_east)',
          ),
          PipelineTraceItem(
            timestamp: '10:42:01.190',
            tag: '[NET]',
            message: 'Network payload dispatched to cellular modem.',
          ),
        ],
      ),
    );
  }

  @override
  Stream<GatewayMetrics> watchMetrics() => _metricsController.stream;

  @override
  Future<GatewayMetrics> getMetrics() async {
    await Future.delayed(const Duration(milliseconds: 150));
    return _metrics;
  }

  @override
  Stream<List<LogEntry>> watchLogs({LogLevel? filter}) {
    return _logsController.stream.map((list) {
      if (filter == null || filter == LogLevel.all) return list;
      return list.where((item) => item.level == filter).toList();
    });
  }

  @override
  Future<List<LogEntry>> getLogs({LogLevel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (filter == null || filter == LogLevel.all) return List.unmodifiable(_logs);
    return _logs.where((item) => item.level == filter).toList();
  }

  @override
  Future<void> clearLogs() async {
    _logs.clear();
    _logsController.add([]);
  }

  @override
  Future<String> executeTerminalCommand(String command) async {
    final cmd = command.trim().toLowerCase();
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';

    if (cmd == 'clear' || cmd == 'cls') {
      await clearLogs();
      return 'Console cleared.';
    }

    if (cmd == 'help') {
      return '''
Available commands:
  status        - Print gateway operational metrics
  sim-info      - Display hardware SIM slots status
  reconnect     - Force modem port renegotiation
  ping          - Send AT ping to cellular modem
  stats         - Show throughput & delivery statistics
  clear         - Clear terminal log view
''';
    }

    if (cmd == 'status') {
      return 'GATEWAY STATUS: ${_metrics.statusText} | UPTIME: ${_metrics.uptime} | SIMS: ${_metrics.activeSimCount}/${_metrics.totalSimCount} ACTIVE';
    }

    if (cmd == 'sim-info') {
      return '''
[SIM Slot 1]: MTN Network (ACTIVE) | RSSI: -75 dBm | 4G LTE
[SIM Slot 2]: Telebirr (INACTIVE - ERR_MODEM_04: OOS)
''';
    }

    if (cmd == 'reconnect') {
      _logs.add(
        LogEntry(
          id: 'log-${DateTime.now().millisecondsSinceEpoch}',
          timestamp: ts,
          level: LogLevel.modem,
          message: 'Renegotiating AT serial interface...',
        ),
      );
      _logsController.add(List.unmodifiable(_logs));
      return 'Modem interface reset complete: 2 slots initialized.';
    }

    if (cmd.startsWith('at')) {
      _logs.add(
        LogEntry(
          id: 'log-${DateTime.now().millisecondsSinceEpoch}',
          timestamp: ts,
          level: LogLevel.modem,
          message: 'TX: $command\nRX: OK',
        ),
      );
      _logsController.add(List.unmodifiable(_logs));
      return 'OK';
    }

    return 'Command unrecognized: "$command". Type "help" for a list of commands.';
  }

  @override
  Stream<List<ApiRequestItem>> watchRequests() => _requestsController.stream;

  @override
  Future<List<ApiRequestItem>> getRequests() async {
    await Future.delayed(const Duration(milliseconds: 120));
    return List.unmodifiable(_requests);
  }

  @override
  Future<ApiRequestItem?> getRequestById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    try {
      return _requests.firstWhere((r) => r.id == id || r.id.startsWith(id));
    } catch (_) {
      return _requests.isNotEmpty ? _requests.first : null;
    }
  }

  @override
  Future<ApiRequestItem> triggerTestRequest({
    required String recipient,
    required String message,
    required String sim,
  }) async {
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    final newId = 'req_${now.millisecondsSinceEpoch.toRadixString(16).substring(4)}';

    final newItem = ApiRequestItem(
      id: newId,
      method: 'POST',
      path: '/api/v1/sms',
      statusCode: 200,
      statusText: '200 OK',
      rawPayload: '{\n  "to": "$recipient",\n  "message": "$message",\n  "sim": "$sim",\n  "priority": "high"\n}',
      timestamp: ts,
      clientIp: '127.0.0.1 (Local Test)',
      authType: 'API Key Header',
      env: 'PROD',
      totalLatency: '94ms',
      breakdown: const LatencyBreakdown(
        queueMs: 4,
        validationMs: 1,
        routingMs: 8,
        modemMs: 81,
      ),
      pipelineSteps: [
        PipelineStepItem(title: 'API Request', timestamp: ts, isCompleted: true, durationMs: 15),
        PipelineStepItem(title: 'Validate', timestamp: ts, isCompleted: true, durationMs: 1),
        PipelineStepItem(title: 'Queue', timestamp: ts, isCompleted: true, durationMs: 4),
        PipelineStepItem(title: 'Route', timestamp: ts, isCompleted: true, durationMs: 8),
        PipelineStepItem(title: 'Network', timestamp: ts, isCompleted: true, durationMs: 81),
        PipelineStepItem(title: 'Delivered', timestamp: ts, isCompleted: true),
      ],
      traceLogs: [
        PipelineTraceItem(timestamp: ts, tag: '[RECV]', message: 'POST /v1/sms {"to": "$recipient", "msg": "$message"}'),
        PipelineTraceItem(timestamp: ts, tag: '[VALD]', message: 'Payload schema validated successfully.'),
        PipelineTraceItem(timestamp: ts, tag: '[QUE]', message: 'Enqueued on priority_queue_high'),
        PipelineTraceItem(timestamp: ts, tag: '[RTE]', message: 'Routed to $sim'),
        PipelineTraceItem(timestamp: ts, tag: '[NET]', message: 'Modem AT+CMGS dispatched successfully.'),
      ],
    );

    _requests.insert(0, newItem);
    _requestsController.add(List.unmodifiable(_requests));

    // Also update metrics
    _metrics = _metrics.copyWith(
      smsSentToday: _metrics.smsSentToday + 1,
    );
    _metricsController.add(_metrics);

    // Also append log
    _logs.insert(
      0,
      LogEntry(
        id: 'log-${now.millisecondsSinceEpoch}',
        timestamp: ts,
        level: LogLevel.sent,
        message: 'Test SMS dispatched to $recipient ($sim)',
        timeAgo: 'Just now',
      ),
    );
    _logsController.add(List.unmodifiable(_logs));

    return newItem;
  }

  @override
  Future<void> recordLog({
    required LogLevel level,
    required String message,
    bool isError = false,
  }) async {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    _logs.insert(
      0,
      LogEntry(
        id: 'log-${now.millisecondsSinceEpoch}-${_logs.length}',
        timestamp: ts,
        level: level,
        message: message,
        isError: isError,
        timeAgo: 'Just now',
      ),
    );
    _logsController.add(List.unmodifiable(_logs));
  }

  @override
  Future<void> recordApiRequest(ApiRequestItem item) async {
    _requests.insert(0, item);
    _requestsController.add(List.unmodifiable(_requests));
  }

  @override
  Future<HardwareErrorEvent> getHardwareError(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    return const HardwareErrorEvent(
      id: 'EVT-8923-FF',
      title: 'ERROR: SIM_UNAVAILABLE',
      description:
          'The selected SIM slot (SIM 2) is reporting an OOS (Out of Service) status. Communication with the modem failed after 3 retries.',
      errorCode: 'ERR_MODEM_04',
      severity: 'CRITICAL',
      occurrence: '05:22:01.124',
      simSlotNumber: 2,
      traces: [
        AtCommandTrace(timestamp: '05:22:00.890', command: 'TX: AT+CPIN?', isTx: true),
        AtCommandTrace(timestamp: '05:22:00.912', command: 'RX: +CPIN: READY', isTx: false),
        AtCommandTrace(timestamp: '05:22:00.950', command: 'TX: AT+CMGF=1', isTx: true),
        AtCommandTrace(timestamp: '05:22:00.988', command: 'RX: OK', isTx: false),
        AtCommandTrace(timestamp: '05:22:01.010', command: 'TX: AT+CMGS="+15550102"', isTx: true),
        AtCommandTrace(
          timestamp: '05:22:01.124',
          command: 'RX: +CME ERROR: SIM not inserted (10)',
          isTx: false,
          isError: true,
        ),
      ],
    );
  }

  @override
  Future<HardwareDiagnostics> runHardwareDiagnostics() async {
    await Future.delayed(const Duration(milliseconds: 400));
    return const HardwareDiagnostics(
      modemModel: 'SIMCOM SIM7600G-H LTE CAT4',
      firmwareVersion: '1418B09SIM7600M22_V1.3',
      temperatureCelsius: 38.4,
      batteryLevel: 94,
      isPowerConnected: true,
      serialPortStatus: 'TTYUSB2 (115200 8N1) CONNECTED',
      atEchoStatus: 'ATE0 OK',
    );
  }

  @override
  Future<bool> resetModemSlot(int slotNumber) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return true;
  }
}
