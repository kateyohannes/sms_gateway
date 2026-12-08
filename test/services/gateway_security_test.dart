import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';

SystemSettings _settings(String key) => SystemSettings(
      gatewayEnabled: true,
      apiEndpoint: 'http://127.0.0.1:8090/v1',
      apiKey: key,
      authMethod: 'API Key Header',
      simSlots: const [],
      retentionDays: 30,
      maxLogEntries: 500,
      verboseLogging: false,
      alertGatewayOffline: true,
      alertDeliveryFailed: true,
      alertApiFailed: false,
    );

/// Sends one request with [headers] and returns what isAuthorizedRequest decided.
Future<bool> _authorized(String configuredKey, Map<String, String> headers) async {
  final client = BackendApiClient();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final decision = server.first.then((req) async {
    final ok = client.isAuthorizedRequest(req.headers, _settings(configuredKey));
    req.response.statusCode = 204;
    await req.response.close();
    return ok;
  });
  final http = HttpClient();
  final req = await http.get('127.0.0.1', server.port, '/');
  headers.forEach(req.headers.set);
  await (await req.close()).drain<void>();
  http.close();
  await server.close();
  return decision;
}

void main() {
  test('empty configured key rejects every request (fail closed)', () async {
    expect(await _authorized('', {}), isFalse);
    expect(await _authorized('', {'X-API-Key': ''}), isFalse);
  });

  test('matching key is accepted, missing or wrong key rejected', () async {
    expect(await _authorized('k_1234567890abcdef', {'X-API-Key': 'k_1234567890abcdef'}), isTrue);
    expect(await _authorized('k_1234567890abcdef', {'Authorization': 'Bearer k_1234567890abcdef'}), isTrue);
    expect(await _authorized('k_1234567890abcdef', {}), isFalse);
    expect(await _authorized('k_1234567890abcdef', {'X-API-Key': 'wrong'}), isFalse);
  });

  test('callback signature matches the Go backend (pkg/callback.Sign)', () {
    expect(
      BackendApiClient.signCallback('secret', 1700000000, '{"a":1}'),
      '49f24e537407743fa4a0242bb63b94b9a47ee99cbbe071ccd8a22550ae411686',
    );
  });
}
