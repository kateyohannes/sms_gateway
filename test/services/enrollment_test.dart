import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/real_gateway_repository.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';

/// A fake backend that implements the enrollment contract of the Go backend:
/// one valid code, then only the issued device token is accepted.
const _validCode = 'K7QM2XRD9PWA';
const _deviceToken = 'gwd_test_token';
const _gatewaySecret = 'gws_test_secret';

void main() {
  late HttpServer backend;
  late List<({String path, Map<String, String> headers, Map<String, dynamic>? body})> requests;
  late bool revoked;
  late MockSmsService smsService;
  late MockSettingsRepository settingsRepo;
  late BackendApiClient apiClient;
  late RealGatewayRepository gatewayRepo;
  late HybridSmsRepository smsRepo;
  late WebhookForwarderService webhooks;
  late HttpGatewayServer server;
  late BackendSyncService sync;

  String base() => 'http://127.0.0.1:${backend.port}';

  setUp(() async {
    requests = [];
    revoked = false;
    backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    backend.listen((req) async {
      final raw = await utf8.decodeStream(req);
      final body = raw.trim().isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      final headers = <String, String>{};
      req.headers.forEach((k, v) => headers[k.toLowerCase()] = v.first);
      requests.add((path: req.uri.path, headers: headers, body: body));
      req.response.headers.contentType = ContentType.json;

      void reply(int code, Map<String, dynamic> json) {
        req.response.statusCode = code;
        req.response.write(jsonEncode(json));
      }

      if (req.uri.path == '/v1/devices/enroll') {
        final code = (body?['code'] as String? ?? '').toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
        if (code == _validCode) {
          reply(201, {
            'success': true,
            'data': {
              'device': {'id': body?['id'], 'enrolled': true},
              'device_token': _deviceToken,
              'gateway_secret': _gatewaySecret,
            },
          });
        } else {
          reply(401, {'success': false, 'error_message': 'enrollment code is invalid or expired'});
        }
      } else if (headers['authorization'] != 'Bearer $_deviceToken' || revoked) {
        reply(401, {'success': false, 'error_message': 'Device token required'});
      } else if (req.uri.path.endsWith('/pull')) {
        reply(200, {'success': true, 'data': {'count': 0, 'messages': []}});
      } else {
        reply(200, {'success': true, 'data': {}});
      }
      await req.response.close();
    });

    smsService = MockSmsService();
    settingsRepo = MockSettingsRepository();
    final s = await settingsRepo.getSettings();
    await settingsRepo.saveSettings(s.copyWith(
      apiEndpoint: 'http://127.0.0.1:1/v1', // a different, unreachable backend before enrolling
      apiKey: 'shared_key_must_not_be_sent',
      authMethod: 'API Key Header',
      gatewayEnabled: true,
    ));
    apiClient = BackendApiClient(timeout: const Duration(seconds: 5));
    gatewayRepo = RealGatewayRepository(smsService: smsService, settingsRepository: settingsRepo, apiClient: apiClient);
    smsRepo = HybridSmsRepository(smsService: smsService);
    webhooks = WebhookForwarderService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
      apiClient: apiClient,
    );
    server = HttpGatewayServer(
      smsRepository: smsRepo,
      gatewayRepository: gatewayRepo,
      settingsRepository: settingsRepo,
      webhookService: webhooks,
      apiClient: apiClient,
    );
    sync = BackendSyncService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
      httpGatewayServer: server,
      smsRepository: smsRepo,
      apiClient: apiClient,
    );
  });

  tearDown(() async {
    sync.dispose();
    await server.stop();
    server.dispose();
    webhooks.dispose();
    smsRepo.dispose();
    gatewayRepo.dispose();
    apiClient.close(force: true);
    await backend.close(force: true);
  });

  test('enrolling stores credentials and switches every backend call to the device token', () async {
    final result = await sync.enroll(endpoint: '${base()}/v1', code: 'k7qm-2xrd-9pwa');
    expect(result.ok, isTrue, reason: result.error);

    final s = await settingsRepo.getSettings();
    expect(s.isEnrolled, isTrue);
    expect(s.deviceToken, _deviceToken);
    expect(s.gatewaySecret, _gatewaySecret);
    expect(s.enrolledDeviceId, sync.deviceId);
    expect(s.apiEndpoint, '${base()}/v1');

    // The enroll request itself carries no credentials; it sends the device details.
    final enrollReq = requests.firstWhere((r) => r.path == '/v1/devices/enroll');
    expect(enrollReq.headers.containsKey('x-api-key'), isFalse);
    expect(enrollReq.body?['id'], sync.deviceId);
    expect(enrollReq.body?.containsKey('ip_address'), isTrue);

    // Registration (run by enroll) and a heartbeat both use the device token only.
    expect(await sync.sendHeartbeat(), isTrue);
    final after = requests.where((r) => r.path != '/v1/devices/enroll').toList();
    expect(after.map((r) => r.path), containsAll(['/v1/devices/register', '/v1/devices/heartbeat']));
    for (final r in after) {
      expect(r.headers['authorization'], 'Bearer $_deviceToken', reason: r.path);
      expect(r.headers['x-api-key'], isNull, reason: 'shared key leaked on ${r.path}');
    }
  });

  test('a wrong code fails with the backend message and changes nothing', () async {
    final before = await settingsRepo.getSettings();
    final result = await sync.enroll(endpoint: '${base()}/v1', code: 'AAAA-AAAA-AAAA');
    expect(result.ok, isFalse);
    expect(result.error, contains('invalid or expired'));
    expect(await settingsRepo.getSettings(), before);

    final short = await sync.enroll(endpoint: '${base()}/v1', code: '123');
    expect(short.ok, isFalse);
    expect(short.error, contains('12-character'));
  });

  test('a revoked token (401) clears the enrollment so the user can enroll again', () async {
    expect((await sync.enroll(endpoint: '${base()}/v1', code: _validCode)).ok, isTrue);
    revoked = true;
    expect(await sync.sendHeartbeat(), isFalse);
    final s = await settingsRepo.getSettings();
    expect(s.isEnrolled, isFalse);
    expect(s.gatewaySecret, isEmpty);
  });

  test('once enrolled, the embedded server accepts only the gateway secret', () async {
    final s = (await settingsRepo.getSettings()).copyWith(deviceToken: _deviceToken, gatewaySecret: _gatewaySecret);
    final client = HttpClient();
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final results = <bool>[];
    srv.listen((req) {
      results.add(apiClient.isAuthorizedRequest(req.headers, s));
      req.response.close();
    });
    Future<void> hit(String header) async {
      final r = await client.getUrl(Uri.parse('http://127.0.0.1:${srv.port}/'));
      r.headers.set('Authorization', header);
      await (await r.close()).drain();
    }

    await hit('Bearer $_gatewaySecret');
    await hit('Bearer shared_key_must_not_be_sent');
    await hit('Bearer $_deviceToken');
    expect(results, [true, false, false]);
    client.close(force: true);
    await srv.close(force: true);
  });

  test('enrollment fields survive JSON and can be cleared', () {
    const base = SystemSettings(
      gatewayEnabled: true,
      apiEndpoint: 'http://x/v1',
      apiKey: 'k',
      authMethod: 'API Key Header',
      simSlots: [],
      retentionDays: 30,
      maxLogEntries: 500,
      verboseLogging: false,
      alertGatewayOffline: true,
      alertDeliveryFailed: true,
      alertApiFailed: false,
    );
    final enrolled = base.copyWith(deviceToken: 't', gatewaySecret: 'g', enrolledDeviceId: 'd', enrolledAt: '2026-01-01T00:00:00Z');
    expect(SystemSettings.fromJson(enrolled.toJson()), enrolled);
    expect(enrolled.outgoingKey, 't');
    expect(enrolled.outgoingAuthMethod, 'Bearer Token');
    expect(enrolled.incomingKey, 'g');
    final cleared = enrolled.withoutEnrollment();
    expect(cleared.isEnrolled, isFalse);
    expect(cleared.outgoingKey, 'k');
    expect(cleared.outgoingAuthMethod, 'API Key Header');
  });
}
