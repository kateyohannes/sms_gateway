// Live end-to-end test against a running Go backend (skipped unless configured):
//
//   GATEWAY_E2E_URL=http://127.0.0.1:8090 GATEWAY_E2E_ADMIN_KEY=<API_KEY> \
//     flutter test test/services/enrollment_e2e_test.dart
//
// It drives the real app code — BackendSyncService and the embedded
// HttpGatewayServer — through: admin issues a code → phone enrolls → backend
// pushes an SMS to the phone using the gateway secret → phone sends it → admin
// revokes the device → the phone's next heartbeat is refused and it forgets
// its credentials.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/real_gateway_repository.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';

void main() {
  final url = Platform.environment['GATEWAY_E2E_URL'] ?? '';
  final adminKey = Platform.environment['GATEWAY_E2E_ADMIN_KEY'] ?? '';
  final skip = url.isEmpty || adminKey.isEmpty ? 'set GATEWAY_E2E_URL and GATEWAY_E2E_ADMIN_KEY to run' : null;

  Future<Map<String, dynamic>> admin(String method, String path, [Map<String, dynamic>? body]) async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(method, Uri.parse('$url$path'));
      req.headers.set('X-API-Key', adminKey);
      req.headers.contentType = ContentType.json;
      if (body != null) req.write(jsonEncode(body));
      final res = await req.close();
      final text = await utf8.decodeStream(res);
      return {'status': res.statusCode, ...jsonDecode(text) as Map<String, dynamic>};
    } finally {
      client.close(force: true);
    }
  }

  test('enroll → dispatch with gateway secret → revoke, against the real backend', () async {
    final smsService = MockSmsService();
    final settingsRepo = MockSettingsRepository();
    final s0 = await settingsRepo.getSettings();
    await settingsRepo.saveSettings(s0.copyWith(apiEndpoint: '$url/v1', apiKey: '', gatewayEnabled: true));
    final apiClient = BackendApiClient(timeout: const Duration(seconds: 10));
    final gatewayRepo = RealGatewayRepository(smsService: smsService, settingsRepository: settingsRepo, apiClient: apiClient);
    final smsRepo = HybridSmsRepository(smsService: smsService);
    final webhooks = WebhookForwarderService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
      apiClient: apiClient,
    );
    final server = HttpGatewayServer(
      smsRepository: smsRepo,
      gatewayRepository: gatewayRepo,
      settingsRepository: settingsRepo,
      webhookService: webhooks,
      apiClient: apiClient,
    );
    final sync = BackendSyncService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
      httpGatewayServer: server,
      smsRepository: smsRepo,
      apiClient: apiClient,
    );
    addTearDown(() async {
      sync.dispose();
      await server.stop();
      server.dispose();
      webhooks.dispose();
      smsRepo.dispose();
      gatewayRepo.dispose();
      apiClient.close(force: true);
    });

    // The phone's embedded server, which the backend pushes SMS to.
    await server.start(port: 0); // all interfaces, like a real phone: the app reports its LAN IP

    // 1. Admin issues a one-time code (what the dashboard's "Add device" does).
    final created = await admin('POST', '/v1/devices/enrollments', {'name': 'E2E phone', 'ttl_minutes': 5});
    expect(created['status'], 201, reason: '$created');
    final code = (created['data'] as Map)['code'] as String;

    // 2. The phone enrolls (what the Settings → Device enrollment card does).
    final result = await sync.enroll(endpoint: '$url/v1', code: code);
    expect(result.ok, isTrue, reason: result.error);
    final enrolled = await settingsRepo.getSettings();
    expect(enrolled.deviceToken, startsWith('gwd_'));
    expect(enrolled.gatewaySecret, startsWith('gws_'));

    final device = await admin('GET', '/v1/devices/${enrolled.enrolledDeviceId}');
    expect((device['data'] as Map)['enrolled'], isTrue);
    expect((device['data'] as Map)['port'], server.port);

    // 3. Admin sends an SMS: the backend must push it to the phone with the
    //    gateway secret, which the phone's server accepts.
    final sent = await admin('POST', '/v1/sms', {'to': '+251911000555', 'message': 'E2E via enrolled phone', 'device_id': enrolled.enrolledDeviceId});
    expect(sent['status'], 201, reason: '$sent');
    final msg = sent['data'] as Map;
    expect(msg['status'], anyOf('SENT', 'DELIVERED'), reason: 'dispatch to the phone failed: ${msg['error_message']}');
    expect(msg['device_id'], enrolled.enrolledDeviceId);

    // The phone reports through its token-authenticated endpoints.
    expect(await sync.sendHeartbeat(), isTrue);

    // 4. Admin revokes: the phone's next call is refused and it forgets its credentials.
    final revoked = await admin('POST', '/v1/devices/${enrolled.enrolledDeviceId}/revoke');
    expect(revoked['status'], 200);
    expect(await sync.sendHeartbeat(), isFalse);
    expect((await settingsRepo.getSettings()).isEnrolled, isFalse);
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));
}
