import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';

class HttpGatewayServer {
  HttpGatewayServer({
    required this.smsRepository,
    required this.gatewayRepository,
    required this.settingsRepository,
    this.webhookService,
    BackendApiClient? apiClient,
  }) : _apiClient = apiClient ?? BackendApiClient();

  final SmsRepository smsRepository;
  final GatewayRepository gatewayRepository;
  final SettingsRepository settingsRepository;
  final WebhookForwarderService? webhookService;
  final BackendApiClient _apiClient;

  HttpServer? _server;
  bool _isRunning = false;
  int _port = 8080;
  String _host = '0.0.0.0';
  String _localIp = '127.0.0.1';

  final _statusController = StreamController<bool>.broadcast();

  bool get isRunning => _isRunning;
  int get port => _port;
  String get host => _host;
  String get localIp => _localIp;
  String get serverUrl => 'http://$_localIp:$_port';
  Stream<bool> get statusStream => _statusController.stream;

  Future<void> start({int port = 8080, String host = '0.0.0.0'}) async {
    if (_isRunning) return;
    _port = port;
    _host = host;

    try {
      _localIp = await _resolveLocalIp();
      dynamic bindAddress = InternetAddress.anyIPv4;
      if (_host.isNotEmpty && _host != '0.0.0.0' && _host != 'any') {
        bindAddress = _host;
      }
      _server = await HttpServer.bind(bindAddress, _port);
      _port = _server!.port;
      _isRunning = true;
      _statusController.add(true);

      _server!.listen(
        _handleRequest,
        onError: (err) {
          _isRunning = false;
          _statusController.add(false);
        },
      );
    } catch (e) {
      _isRunning = false;
      _statusController.add(false);
    }
  }

  Future<void> restart({int? port, String? host}) async {
    final targetPort = port ?? _port;
    final targetHost = host ?? _host;
    await stop();
    await start(port: targetPort, host: targetHost);
  }

  Future<void> stop() async {
    if (!_isRunning) return;
    await _server?.close(force: true);
    _server = null;
    _isRunning = false;
    _statusController.add(false);
  }

  Future<String> _resolveLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return '127.0.0.1';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    final stopwatch = Stopwatch()..start();
    final clientIp = request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';

    // CORS Headers
    response.headers.add('Access-Control-Allow-Origin', '*');
    response.headers.add('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    response.headers.add('Access-Control-Allow-Headers', 'Origin, Content-Type, Authorization, X-API-Key');

    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.ok;
      await response.close();
      return;
    }

    final path = request.uri.path;
    final method = request.method;

    // 1. Health Endpoint: GET /health or GET /api/v1/health
    if (method == 'GET' && (path == '/health' || path == '/api/v1/health')) {
      final metrics = await gatewayRepository.getMetrics();
      final settings = await settingsRepository.getSettings();
      response.headers.contentType = ContentType.json;
      response.statusCode = HttpStatus.ok;
      response.write(
        jsonEncode({
          'status': settings.gatewayEnabled ? 'ONLINE' : 'PAUSED',
          'gateway': 'SMS Mobile Gateway',
          'serverUrl': serverUrl,
          'uptime': metrics.uptime,
          'activeSimCount': metrics.activeSimCount,
          'smsSentToday': metrics.smsSentToday,
          'deliveryRate': metrics.deliveryRate,
          'timestamp': DateTime.now().toIso8601String(),
        }),
      );
      await response.close();
      return;
    }

    // 2. Send SMS Endpoint: POST /api/v1/sms
    if (method == 'POST' && path == '/api/v1/sms') {
      final settings = await settingsRepository.getSettings();

      // Check Gateway Master Toggle
      if (!settings.gatewayEnabled) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.serviceUnavailable;
        response.write(
          jsonEncode({
            'success': false,
            'error': 'GATEWAY_DISABLED',
            'message': 'SMS Gateway processing is currently disabled in app settings.',
          }),
        );
        await response.close();
        return;
      }

      // API Key / Auth validation
      if (!_apiClient.isAuthorizedRequest(request.headers, settings)) {
        await gatewayRepository.recordLog(
          level: LogLevel.auth,
          message: 'Unauthorized POST /api/v1/sms attempt from $clientIp',
          isError: true,
        );
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.unauthorized;
        response.write(
          jsonEncode({
            'success': false,
            'error': 'UNAUTHORIZED',
            'message': 'Invalid or missing API Key / Authorization header.',
          }),
        );
        await response.close();
        return;
      }

      // Read JSON Body
      String bodyStr;
      try {
        bodyStr = await utf8.decodeStream(request);
      } catch (_) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.badRequest;
        response.write(jsonEncode({'success': false, 'error': 'Invalid UTF-8 payload'}));
        await response.close();
        return;
      }

      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(bodyStr) as Map<String, dynamic>;
      } catch (_) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.badRequest;
        response.write(jsonEncode({'success': false, 'error': 'Malformed JSON body'}));
        await response.close();
        return;
      }

      final incomingMsgId = (data['message_id'] ?? data['messageId']) as String?;
      final to = (data['to'] ?? data['recipient'] ?? data['phone']) as String?;
      final message = (data['message'] ?? data['body'] ?? data['text']) as String?;
      final simSlot = (data['sim'] ?? data['simSlot'] as num?)?.toInt() ?? 1;
      final priority = (data['priority'] as String?) ?? 'high';
      final callbackUrl =
          (data['callback_url'] ?? data['webhook_url'] ?? data['callbackUrl'] ?? data['webhookUrl']) as String?;

      if (to == null || to.trim().isEmpty || message == null || message.trim().isEmpty) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.badRequest;
        response.write(
          jsonEncode({
            'success': false,
            'error': 'INVALID_PAYLOAD',
            'message': '"to" (phone number) and "message" fields are required.',
          }),
        );
        await response.close();
        return;
      }

      // Respect SIM slot active/inactive toggle in Settings
      final matchedSlot = settings.simSlots.where((s) => s.slotNumber == simSlot).toList();
      if (matchedSlot.isNotEmpty && !matchedSlot.first.isActive) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.badRequest;
        response.write(
          jsonEncode({
            'success': false,
            'error': 'SIM_DISABLED',
            'message': 'SIM Slot $simSlot is disabled in mobile gateway settings.',
          }),
        );
        await response.close();
        return;
      }

      // Dispatch SMS
      try {
        final SmsMessage smsMsg;
        if (smsRepository is HybridSmsRepository) {
          smsMsg = await (smsRepository as HybridSmsRepository).sendSms(
            recipient: to.trim(),
            body: message.trim(),
            simSlot: simSlot,
            priority: priority,
            customId: incomingMsgId?.trim().isNotEmpty == true ? incomingMsgId!.trim() : null,
            syncOutbound: incomingMsgId == null || incomingMsgId.trim().isEmpty,
          );
        } else {
          smsMsg = await smsRepository.sendSms(
            recipient: to.trim(),
            body: message.trim(),
            simSlot: simSlot,
            priority: priority,
          );
        }

        if (callbackUrl != null && callbackUrl.trim().isNotEmpty) {
          webhookService?.registerCallbackUrl(smsMsg.id, callbackUrl.trim());
        }

        stopwatch.stop();
        final elapsedMs = stopwatch.elapsedMilliseconds;

        final now = DateTime.now();
        final ts =
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
        final isSuccess = smsMsg.status != SmsStatus.failed;
        final statusCode = isSuccess ? HttpStatus.ok : HttpStatus.internalServerError;

        await gatewayRepository.recordApiRequest(
          ApiRequestItem(
            id: smsMsg.id,
            method: 'POST',
            path: '/api/v1/sms',
            statusCode: statusCode,
            statusText: isSuccess ? '200 OK' : '500 DISPATCH_FAILURE',
            rawPayload: bodyStr,
            timestamp: ts,
            clientIp: clientIp,
            authType: settings.authMethod,
            env: 'PROD',
            totalLatency: '${elapsedMs}ms',
            breakdown: LatencyBreakdown(
              queueMs: 2,
              validationMs: 1,
              routingMs: 3,
              modemMs: (elapsedMs - 6).clamp(1, 60000),
            ),
            pipelineSteps: [
              PipelineStepItem(title: 'API Request', timestamp: ts, isCompleted: true, durationMs: 2),
              PipelineStepItem(title: 'Validate', timestamp: ts, isCompleted: true, durationMs: 1),
              PipelineStepItem(title: 'Route', timestamp: ts, isCompleted: true, durationMs: 3),
              PipelineStepItem(
                title: isSuccess ? 'Network' : 'Failed',
                timestamp: ts,
                isCompleted: isSuccess,
                isError: !isSuccess,
                durationMs: elapsedMs,
              ),
            ],
            traceLogs: [
              PipelineTraceItem(timestamp: ts, tag: '[RECV]', message: 'POST /api/v1/sms from $clientIp'),
              PipelineTraceItem(timestamp: ts, tag: '[VALD]', message: 'Auth (${settings.authMethod}) & schema validated'),
              PipelineTraceItem(timestamp: ts, tag: '[RTE]', message: 'Routed to ${smsMsg.simUsed}'),
              PipelineTraceItem(
                timestamp: ts,
                tag: '[NET]',
                message: isSuccess ? 'Dispatched to Android SmsManager (${smsMsg.id})' : 'Failed: ${smsMsg.errorCode ?? "Modem error"}',
                isError: !isSuccess,
              ),
            ],
          ),
        );

        await gatewayRepository.recordLog(
          level: LogLevel.request,
          message: 'POST /api/v1/sms -> ${to.trim()} (${smsMsg.simUsed}) [${elapsedMs}ms]',
          isError: !isSuccess,
        );

        response.headers.contentType = ContentType.json;
        response.statusCode = statusCode;
        response.write(
          jsonEncode({
            'success': isSuccess,
            'messageId': smsMsg.id,
            'recipient': to.trim(),
            'status': smsMsg.status.label.toUpperCase(),
            'simUsed': smsMsg.simUsed,
            'latencyMs': elapsedMs,
            'timestamp': ts,
            'errorCode': smsMsg.errorCode,
          }),
        );
      } catch (e) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.internalServerError;
        response.write(
          jsonEncode({
            'success': false,
            'error': 'DISPATCH_FAILURE',
            'message': e.toString(),
          }),
        );
      }
      await response.close();
      return;
    }

    // 3. Status Endpoint: GET /api/v1/status?id=sms_...
    if (method == 'GET' && path == '/api/v1/status') {
      final settings = await settingsRepository.getSettings();
      if (!_apiClient.isAuthorizedRequest(request.headers, settings)) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.unauthorized;
        response.write(jsonEncode({'success': false, 'error': 'UNAUTHORIZED'}));
        await response.close();
        return;
      }

      final msgId = request.uri.queryParameters['id'];
      if (msgId == null || msgId.isEmpty) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.badRequest;
        response.write(jsonEncode({'success': false, 'error': 'Query parameter "id" is required'}));
        await response.close();
        return;
      }

      final msg = await smsRepository.getMessageById(msgId);
      if (msg == null) {
        response.headers.contentType = ContentType.json;
        response.statusCode = HttpStatus.notFound;
        response.write(jsonEncode({'success': false, 'error': 'Message not found'}));
        await response.close();
        return;
      }

      response.headers.contentType = ContentType.json;
      response.statusCode = HttpStatus.ok;
      response.write(
        jsonEncode({
          'success': true,
          'messageId': msg.id,
          'recipient': msg.fullRecipient ?? msg.recipient,
          'status': msg.status.label.toUpperCase(),
          'simUsed': msg.simUsed,
          'timestamp': msg.timestamp,
        }),
      );
      await response.close();
      return;
    }

    // 4. Default 404
    response.headers.contentType = ContentType.json;
    response.statusCode = HttpStatus.notFound;
    response.write(
      jsonEncode({
        'error': 'NOT_FOUND',
        'message': 'Path $path is not recognized. Use GET /health or POST /api/v1/sms',
      }),
    );
    await response.close();
  }

  void dispose() {
    stop();
    _statusController.close();
  }
}
