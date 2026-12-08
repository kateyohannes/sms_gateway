import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:sms_mobile_gateway/repositories/mock_gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_sms_repository.dart';
import 'package:sms_mobile_gateway/services/cache/hive_cache.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';

void main() {
  late Directory dir;
  late HiveCache cache;
  late HttpServer backend;
  late int hits;
  late int status; // what the fake backend answers
  late BackendApiClient client;
  late int port; // read once: HttpServer.port throws after close

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hive_cache_test');
    cache = await HiveCache.open(directory: dir.path);
    hits = 0;
    status = 200;
    backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = backend.port;
    backend.listen((req) async {
      hits++;
      // gwd_ok: valid on a current backend. gwd_old: valid on a backend that predates
      // /devices/verify (answers it with 401, but heartbeats work). Anything else: revoked.
      final auth = req.headers.value('authorization');
      final path = req.uri.path;
      final rejected = path.endsWith('/devices/verify')
          ? auth != 'Bearer gwd_ok'
          : path.contains('/devices/') && auth != 'Bearer gwd_ok' && auth != 'Bearer gwd_old';
      req.response.headers.contentType = ContentType.json;
      if (path.endsWith('/devices/enroll')) {
        await utf8.decodeStream(req);
        req.response.statusCode = 201;
        req.response.write(jsonEncode({
          'success': true,
          'data': {
            'device': {'id': 'dev_qr'},
            'device_token': 'gwd_ok',
            'gateway_secret': 'gws_x',
          },
        }));
        await req.response.close();
        return;
      }
      req.response.statusCode = rejected ? 401 : status;
      req.response.write(jsonEncode({
        'success': true,
        'data': {'n': hits, 'tokenized': true},
      }));
      await req.response.close();
    });
    client = BackendApiClient(cache: cache, timeout: const Duration(seconds: 2));
  });

  tearDown(() async {
    await backend.close(force: true);
    client.close(force: true);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Uri url(String path) => Uri.parse('http://127.0.0.1:$port/v1$path');

  Future<BackendResponse> get(String path, {Duration? cacheFor}) =>
      client.getJson(url(path), apiKey: '', authMethod: 'API Key Header', cacheFor: cacheFor);

  test('a fresh cached response is served without hitting the backend', () async {
    final first = await get('/metrics', cacheFor: const Duration(minutes: 1));
    final second = await get('/metrics', cacheFor: const Duration(minutes: 1));
    expect(hits, 1);
    expect(first.fromCache, isFalse);
    expect(second.fromCache, isTrue);
    expect(second.json?['data']?['n'], 1);
  });

  test('without cacheFor every call goes to the network', () async {
    await get('/metrics');
    await get('/metrics');
    expect(hits, 2);
  });

  test('when the backend is unreachable the last stored copy is returned', () async {
    await get('/sms', cacheFor: Duration.zero);
    await backend.close(force: true);
    final res = await get('/sms', cacheFor: Duration.zero);
    expect(res.fromCache, isTrue);
    expect(res.isSuccess, isTrue);
  });

  test('auth errors are never hidden by the cache', () async {
    await get('/sms', cacheFor: Duration.zero);
    status = 401;
    final res = await get('/sms', cacheFor: Duration.zero);
    expect(res.statusCode, 401);
    expect(res.fromCache, isFalse);
  });

  test('the tokenized flag persists across reopen; clearing it drops cached responses', () async {
    await get('/sms', cacheFor: const Duration(minutes: 1));
    await cache.markTokenized(verified: true);
    await Hive.close();
    cache = await HiveCache.open(directory: dir.path);
    expect(cache.isTokenized, isTrue);
    expect(cache.verifiedAt, isNotNull);

    await cache.markNotTokenized();
    expect(cache.isTokenized, isFalse);
    expect(cache.read(url('/sms').toString()), isNull);
  });

  group('verifyEnrollment', () {
    late MockSettingsRepository settingsRepo;
    late BackendSyncService sync;

    setUp(() async {
      final sms = MockSmsService();
      final gateway = MockGatewayRepository();
      settingsRepo = MockSettingsRepository();
      sync = BackendSyncService(
        smsService: sms,
        settingsRepository: settingsRepo,
        gatewayRepository: gateway,
        httpGatewayServer: HttpGatewayServer(
          smsRepository: MockSmsRepository(),
          gatewayRepository: gateway,
          settingsRepository: settingsRepo,
        ),
        apiClient: client,
      );
    });

    Future<void> enrollAs(String token) async {
      final s = await settingsRepo.getSettings();
      await settingsRepo.saveSettings(s.copyWith(
        apiEndpoint: 'http://127.0.0.1:$port/v1',
        deviceToken: token,
        gatewaySecret: 'gws_x',
      ));
    }

    test('valid token: tokenized, and a recent confirmation skips the network', () async {
      await enrollAs('gwd_ok');
      expect(await sync.verifyEnrollment(), isTrue);
      expect(cache.isTokenized, isTrue);
      final calls = hits;
      expect(await sync.verifyEnrollment(), isTrue);
      expect(hits, calls, reason: 'second check within maxAge must come from Hive');
    });

    test('revoked token: not tokenized and credentials are cleared', () async {
      await enrollAs('gwd_revoked');
      expect(await sync.verifyEnrollment(), isFalse);
      expect((await settingsRepo.getSettings()).isEnrolled, isFalse);
      expect(cache.isTokenized, isFalse);
    });

    test('older backend without /devices/verify: a working heartbeat keeps the token', () async {
      await enrollAs('gwd_old');
      expect(await sync.verifyEnrollment(), isTrue);
      expect((await settingsRepo.getSettings()).isEnrolled, isTrue);
      expect(cache.isTokenized, isTrue);
    });

    test('backend unreachable: the stored token is trusted', () async {
      await enrollAs('gwd_ok');
      await backend.close(force: true);
      expect(await sync.verifyEnrollment(), isTrue);
      expect((await settingsRepo.getSettings()).isEnrolled, isTrue);
    });

    test('enroll marks the token verified before the enrolled settings are announced', () async {
      DateTime? verifiedWhenAnnounced;
      final sub = settingsRepo.watchSettings().listen((st) {
        if (st.isEnrolled) verifiedWhenAnnounced = cache.verifiedAt;
      });
      final result = await sync.enroll(endpoint: 'http://127.0.0.1:$port/v1', code: 'K7QM-2XRD-9PWA');
      await sub.cancel();
      expect(result.ok, isTrue);
      // The gate reacts to that announcement; a verified mark means it won't re-check the new token.
      expect(verifiedWhenAnnounced, isNotNull);
    });

    test('no token at all: not tokenized', () async {
      expect(await sync.verifyEnrollment(), isFalse);
    });
  });
}
