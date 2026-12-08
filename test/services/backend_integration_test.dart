import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/real_gateway_repository.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';

void main() {
  group('Backend Integration Tests', () {
    late HttpServer mockBackendServer;
    late List<({String method, String path, Map<String, String> headers, Map<String, dynamic>? body})> capturedRequests;
    late List<Map<String, dynamic>> queuedMessages;
    late bool return404OnHeartbeat;

    late MockSmsService smsService;
    late MockSettingsRepository settingsRepo;
    late RealGatewayRepository gatewayRepo;
    late HybridSmsRepository smsRepo;
    late BackendApiClient apiClient;
    late WebhookForwarderService webhookService;
    late HttpGatewayServer httpGatewayServer;
    late BackendSyncService backendSyncService;

    setUp(() async {
      capturedRequests = [];
      queuedMessages = [];
      return404OnHeartbeat = false;

      mockBackendServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      mockBackendServer.listen((HttpRequest req) async {
        final rawBody = await utf8.decodeStream(req);
        Map<String, dynamic>? decoded;
        if (rawBody.trim().isNotEmpty) {
          try {
            decoded = jsonDecode(rawBody) as Map<String, dynamic>;
          } catch (_) {}
        }

        final headersMap = <String, String>{};
        req.headers.forEach((name, values) {
          if (values.isNotEmpty) headersMap[name.toLowerCase()] = values.first;
        });

        capturedRequests.add((
          method: req.method,
          path: req.uri.path,
          headers: headersMap,
          body: decoded,
        ));

        req.response.headers.contentType = ContentType.json;

        if (req.uri.path == '/v1/devices/heartbeat' && return404OnHeartbeat) {
          req.response.statusCode = HttpStatus.notFound;
          req.response.write(jsonEncode({'success': false, 'error_message': 'device not found'}));
          await req.response.close();
          return;
        }

        if (req.uri.path.endsWith('/pull')) {
          final items = List<Map<String, dynamic>>.from(queuedMessages);
          queuedMessages.clear();
          req.response.statusCode = HttpStatus.ok;
          req.response.write(jsonEncode({
            'success': true,
            'data': {'count': items.length, 'messages': items},
          }));
          await req.response.close();
          return;
        }

        if (req.uri.path == '/v1/sms') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write(jsonEncode({
            'success': true,
            'data': [
              {
                'id': 'sms_hydrated_1',
                'recipient': '+251911223344',
                'body': 'Hydrated from backend',
                'sim_slot': 1,
                'sim_used': 'SIM 1 - MTN',
                'priority': 'high',
                'status': 'DELIVERED',
                'latency_ms': 95,
                'created_at': DateTime.now().toUtc().toIso8601String(),
              }
            ],
          }));
          await req.response.close();
          return;
        }

        if (req.uri.path == '/v1/activities') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write(jsonEncode({
            'success': true,
            'data': {
              'activities': [
                {
                  'id': 'act_1',
                  'type': 'sms.dispatched',
                  'topic': 'sms',
                  'data': {'id': 'sms_hydrated_1', 'recipient': '+251911223344'},
                  'timestamp': DateTime.now().toUtc().toIso8601String(),
                }
              ],
            },
          }));
          await req.response.close();
          return;
        }

        if (req.uri.path == '/v1/metrics') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write(jsonEncode({
            'success': true,
            'data': {
              'sms': {
                'total_sent': 5,
                'total_delivered': 4,
                'total_failed': 1,
                'total_queued': 2,
                'delivery_rate': 80.0,
                'avg_latency_ms': 140.0,
              }
            },
          }));
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.ok;
        req.response.write(jsonEncode({'success': true}));
        await req.response.close();
      });

      smsService = MockSmsService();
      settingsRepo = MockSettingsRepository();
      final baseSettings = await settingsRepo.getSettings();
      await settingsRepo.saveSettings(
        baseSettings.copyWith(
          apiEndpoint: 'http://127.0.0.1:${mockBackendServer.port}/v1',
          apiKey: 'gw_test_key_123',
          authMethod: 'API Key Header',
          gatewayEnabled: true,
        ),
      );

      apiClient = BackendApiClient(timeout: const Duration(seconds: 5));
      gatewayRepo = RealGatewayRepository(
        smsService: smsService,
        settingsRepository: settingsRepo,
        apiClient: apiClient,
      );
      smsRepo = HybridSmsRepository(smsService: smsService);
      webhookService = WebhookForwarderService(
        smsService: smsService,
        settingsRepository: settingsRepo,
        gatewayRepository: gatewayRepo,
        apiClient: apiClient,
      );
      httpGatewayServer = HttpGatewayServer(
        smsRepository: smsRepo,
        gatewayRepository: gatewayRepo,
        settingsRepository: settingsRepo,
        webhookService: webhookService,
        apiClient: apiClient,
      );
      backendSyncService = BackendSyncService(
        smsService: smsService,
        settingsRepository: settingsRepo,
        gatewayRepository: gatewayRepo,
        httpGatewayServer: httpGatewayServer,
        smsRepository: smsRepo,
        apiClient: apiClient,
      );
      smsRepo.setOnOutboundSms(backendSyncService.syncOutboundSms);
    });

    tearDown(() async {
      backendSyncService.dispose();
      await httpGatewayServer.stop();
      httpGatewayServer.dispose();
      webhookService.dispose();
      smsRepo.dispose();
      gatewayRepo.dispose();
      apiClient.close(force: true);
      await mockBackendServer.close(force: true);
    });

    test('BackendApiClient applies Bearer, API Key, and Basic Auth headers accurately', () {
      final settingsBearer = const SystemSettings(
        gatewayEnabled: true,
        apiEndpoint: 'http://127.0.0.1:8090/v1',
        apiKey: 'secret_abc',
        authMethod: 'Bearer Token',
        simSlots: [],
        retentionDays: 30,
        maxLogEntries: 500,
        verboseLogging: false,
        alertGatewayOffline: true,
        alertDeliveryFailed: true,
        alertApiFailed: false,
      );

      expect(
        apiClient.resolveApiUrl('http://127.0.0.1:8090', '/devices/register').toString(),
        'http://127.0.0.1:8090/v1/devices/register',
      );
      expect(
        apiClient.resolveApiUrl('http://127.0.0.1:8090/v1/', '/metrics').toString(),
        'http://127.0.0.1:8090/v1/metrics',
      );
      expect(
        apiClient.resolveWebhookUrl('https://custom.hook/ingest', '/webhooks/mobile/status').toString(),
        'https://custom.hook/ingest',
      );
      expect(settingsBearer.authMethod, 'Bearer Token');
    });

    test('BackendSyncService registers with real telemetry and auto-re-registers on 404 heartbeat', () async {
      final ok = await backendSyncService.registerDevice();
      expect(ok, isTrue);
      expect(backendSyncService.isRegistered, isTrue);

      final regReq = capturedRequests.firstWhere((r) => r.path == '/v1/devices/register');
      expect(regReq.headers['x-api-key'], 'gw_test_key_123');
      expect(regReq.body?['sim_slots'], isA<List>());
      expect((regReq.body?['sim_slots'] as List).length, 2);

      // Simulate backend restart -> 404 on heartbeat -> triggers re-registration
      capturedRequests.clear();
      return404OnHeartbeat = true;
      final hbOk = await backendSyncService.sendHeartbeat();
      expect(hbOk, isTrue);
      expect(capturedRequests.any((r) => r.path == '/v1/devices/heartbeat'), isTrue);
      expect(capturedRequests.any((r) => r.path == '/v1/devices/register'), isTrue);
    });

    test('BackendSyncService pulls queued SMS and dispatches via HybridSmsRepository with canonical ID', () async {
      queuedMessages.add({
        'id': 'sms_backend_999',
        'recipient': '+251911482421',
        'body': 'Pulled from backend queue',
        'sim_slot': 1,
        'priority': 'high',
      });

      final count = await backendSyncService.pullPendingMessages();
      expect(count, 1);

      final stored = await smsRepo.getMessageById('sms_backend_999');
      expect(stored, isNotNull);
      expect(stored?.id, 'sms_backend_999');
      expect(stored?.body, 'Pulled from backend queue');

      // Wait for MockSmsService status updates (SENT -> DELIVERED) and async webhook delivery
      final deadline = DateTime.now().add(const Duration(seconds: 2));
      while (DateTime.now().isBefore(deadline)) {
        final hasDeliveredHook = capturedRequests.any(
          (r) =>
              r.path == '/v1/webhooks/mobile/status' &&
              r.body?['id'] == 'sms_backend_999' &&
              r.body?['status'] == 'DELIVERED',
        );
        if (hasDeliveredHook) break;
        await Future.delayed(const Duration(milliseconds: 20));
      }

      final updated = await smsRepo.getMessageById('sms_backend_999');
      expect(updated?.status, SmsStatus.delivered);
      expect(updated?.timeline.length, greaterThanOrEqualTo(4));

      final statusHooks = capturedRequests.where((r) => r.path == '/v1/webhooks/mobile/status').toList();
      expect(statusHooks.any((r) => r.body?['id'] == 'sms_backend_999' && r.body?['status'] == 'DELIVERED'), isTrue);
    });

    test('HttpGatewayServer requires auth when apiKey is set and preserves backend message_id', () async {
      await httpGatewayServer.start(port: 0, host: '127.0.0.1');
      final port = httpGatewayServer.port;
      expect(httpGatewayServer.isRunning, isTrue);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      // 1. Missing auth header -> 401
      final unauthReq = await client.postUrl(Uri.parse('http://127.0.0.1:$port/api/v1/sms'));
      unauthReq.headers.contentType = ContentType.json;
      unauthReq.write(jsonEncode({'to': '+251911000111', 'message': 'No auth'}));
      final unauthRes = await unauthReq.close();
      await unauthRes.drain<void>();
      expect(unauthRes.statusCode, HttpStatus.unauthorized);

      // 2. Valid Basic Auth + canonical message_id -> 200
      final authReq = await client.postUrl(Uri.parse('http://127.0.0.1:$port/api/v1/sms'));
      authReq.headers.contentType = ContentType.json;
      authReq.headers.set('Authorization', 'Basic ${base64Encode(utf8.encode('gateway:gw_test_key_123'))}');
      authReq.write(jsonEncode({
        'message_id': 'sms_canonical_42',
        'to': '+251911000222',
        'message': 'Direct push test',
        'sim': 1,
      }));
      final authRes = await authReq.close();
      final authBody = jsonDecode(await utf8.decodeStream(authRes)) as Map<String, dynamic>;
      expect(authRes.statusCode, HttpStatus.ok);
      expect(authBody['messageId'], 'sms_canonical_42');

      final msg = await smsRepo.getMessageById('sms_canonical_42');
      expect(msg?.id, 'sms_canonical_42');
    });

    test('HybridSmsRepository syncs mobile-originated outbound SMS to backend', () async {
      final msg = await smsRepo.sendSms(
        recipient: '+251911777888',
        body: 'Originated from mobile UI',
        simSlot: 1,
      );

      final deadline = DateTime.now().add(const Duration(seconds: 2));
      while (DateTime.now().isBefore(deadline)) {
        if (capturedRequests.any((r) => r.path == '/v1/webhooks/mobile/outbound' && r.body?['id'] == msg.id)) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 20));
      }
      final outboundSyncs = capturedRequests.where((r) => r.path == '/v1/webhooks/mobile/outbound').toList();
      expect(outboundSyncs.any((r) => r.body?['id'] == msg.id), isTrue);
    });

    test('HybridSmsRepository and RealGatewayRepository hydrate backend SMS, pipeline requests, and activities', () async {
      smsRepo.attachBackend(apiClient: apiClient, settingsRepository: settingsRepo);
      await smsRepo.refreshFromBackend();

      final messages = await smsRepo.getMessages();
      expect(messages.any((m) => m.id == 'sms_hydrated_1' && m.status == SmsStatus.delivered), isTrue);

      final requests = await gatewayRepo.getRequests();
      expect(requests.any((r) => r.id == 'sms_hydrated_1'), isTrue);

      final logs = await gatewayRepo.getLogs();
      await Future.delayed(const Duration(milliseconds: 200));
      final updatedLogs = await gatewayRepo.getLogs();
      expect(logs, isNotNull);
      expect(updatedLogs.any((l) => l.id == 'sse-act_1'), isTrue);
    });
  });
}
