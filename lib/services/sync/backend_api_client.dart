import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/services/cache/hive_cache.dart';

class BackendResponse {
  const BackendResponse({
    required this.statusCode,
    required this.body,
    this.json,
    this.error,
    this.fromCache = false,
  });

  final int statusCode;
  final String body;
  final Map<String, dynamic>? json;
  final String? error;

  /// True when served from the Hive cache instead of the network.
  final bool fromCache;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// Shared HTTP client for clean communication with the Go SMS Gateway Backend.
class BackendApiClient {
  BackendApiClient({
    HttpClient? httpClient,
    Duration timeout = const Duration(seconds: 10),
    this.cache,
  })  : _httpClient = httpClient ?? (HttpClient()..connectionTimeout = timeout),
        _timeout = timeout;

  final HttpClient _httpClient;
  final Duration _timeout;

  /// Optional disk cache for GET responses (see [getJson]'s `cacheFor`).
  final HiveCache? cache;

  /// Resolves a backend API endpoint under `/v1` from the user-configured [rawUrl].
  Uri resolveApiUrl(String rawUrl, String subpath) {
    var trimmed = rawUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final normalizedSubpath = subpath.startsWith('/') ? subpath : '/$subpath';
    final parsed = Uri.parse(trimmed);
    if (parsed.path.isEmpty || parsed.path == '/') {
      return Uri.parse('$trimmed/v1$normalizedSubpath');
    }
    if (parsed.path.endsWith('/v1')) {
      return Uri.parse('$trimmed$normalizedSubpath');
    }
    final v1Index = parsed.path.indexOf('/v1/');
    if (v1Index >= 0) {
      final basePath = parsed.path.substring(0, v1Index + 3);
      return parsed.replace(path: '$basePath$normalizedSubpath', query: null);
    }
    return Uri.parse('$trimmed/v1$normalizedSubpath');
  }

  /// Resolves a webhook target URL, preserving custom non-`/v1` paths if supplied.
  Uri resolveWebhookUrl(String rawUrl, String defaultSubpath) {
    var trimmed = rawUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final parsed = Uri.parse(trimmed);
    if (parsed.path.isEmpty || parsed.path == '/' || parsed.path == '/v1') {
      final base = parsed.path == '/v1' ? trimmed : '$trimmed/v1';
      final normalizedSubpath = defaultSubpath.startsWith('/') ? defaultSubpath : '/$defaultSubpath';
      return Uri.parse('$base$normalizedSubpath');
    }
    return parsed;
  }

  /// Applies authentication headers matching the user's configured [authMethod].
  void applyAuthHeaders(
    HttpHeaders headers, {
    required String apiKey,
    required String authMethod,
  }) {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) return;

    switch (authMethod) {
      case 'Bearer Token':
        headers.set('Authorization', 'Bearer $trimmedKey');
        break;
      case 'Basic Auth':
        final creds = trimmedKey.contains(':') ? trimmedKey : 'gateway:$trimmedKey';
        final encoded = base64Encode(utf8.encode(creds));
        headers.set('Authorization', 'Basic $encoded');
        break;
      case 'API Key Header':
      default:
        headers.set('X-API-Key', trimmedKey);
        break;
    }
  }

  /// Checks whether an incoming request to the mobile embedded server matches [settings].
  bool isAuthorizedRequest(HttpHeaders headers, SystemSettings settings) {
    // Enrolled phones accept only their gateway secret, never the shared key.
    final expectedKey = settings.incomingKey.trim();
    // Fail closed: with no key configured the gateway must not accept anyone.
    if (expectedKey.isEmpty) return false;

    final apiKeyHeader = headers.value('X-API-Key')?.trim();
    if (apiKeyHeader != null && _secureEquals(apiKeyHeader, expectedKey)) {
      return true;
    }

    final authHeader = headers.value('Authorization')?.trim();
    if (authHeader == null || authHeader.isEmpty) {
      return false;
    }

    if (authHeader.startsWith('Bearer ')) {
      return _secureEquals(authHeader.substring(7).trim(), expectedKey);
    }

    if (authHeader.startsWith('Basic ')) {
      try {
        final decoded = utf8.decode(base64Decode(authHeader.substring(6).trim()));
        final colonIdx = decoded.indexOf(':');
        if (colonIdx >= 0) {
          final pass = decoded.substring(colonIdx + 1);
          final user = decoded.substring(0, colonIdx);
          return _secureEquals(pass, expectedKey) || _secureEquals(user, expectedKey);
        }
        return _secureEquals(decoded, expectedKey);
      } catch (_) {
        return false;
      }
    }

    return _secureEquals(authHeader, expectedKey);
  }

  /// Constant-time string comparison so key checks don't leak timing.
  static bool _secureEquals(String a, String b) {
    final x = utf8.encode(a), y = utf8.encode(b);
    if (x.length != y.length) return false;
    var diff = 0;
    for (var i = 0; i < x.length; i++) {
      diff |= x[i] ^ y[i];
    }
    return diff == 0;
  }

  /// HMAC-SHA256 of `timestamp.body`, matching the Go backend's callback signature.
  static String signCallback(String secret, int timestamp, String body) =>
      Hmac(sha256, utf8.encode(secret)).convert(utf8.encode('$timestamp.$body')).toString();

  Future<BackendResponse> postJson(
    Uri uri, {
    required Map<String, dynamic> body,
    required String apiKey,
    required String authMethod,
    String? signingSecret,
  }) async {
    try {
      final request = await _httpClient.postUrl(uri).timeout(_timeout);
      request.headers.contentType = ContentType.json;
      applyAuthHeaders(request.headers, apiKey: apiKey, authMethod: authMethod);
      final encoded = jsonEncode(body);
      if (signingSecret != null && signingSecret.isNotEmpty) {
        final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        request.headers.set('X-Gateway-Timestamp', '$ts');
        request.headers.set('X-Gateway-Signature', 'sha256=${signCallback(signingSecret, ts, encoded)}');
      }
      request.write(encoded);

      final response = await request.close().timeout(_timeout);
      final responseBody = await utf8.decodeStream(response).timeout(_timeout);
      Map<String, dynamic>? decoded;
      if (responseBody.trim().isNotEmpty) {
        try {
          final raw = jsonDecode(responseBody);
          if (raw is Map<String, dynamic>) {
            decoded = raw;
          }
        } catch (_) {}
      }
      return BackendResponse(
        statusCode: response.statusCode,
        body: responseBody,
        json: decoded,
      );
    } catch (e) {
      return BackendResponse(
        statusCode: 0,
        body: '',
        error: e.toString(),
      );
    }
  }

  /// GETs [uri]. With [cacheFor] and a [cache], a response younger than
  /// [cacheFor] is served from Hive without a network call, fresh 2xx responses
  /// are stored, and when the backend is unreachable the last stored copy is
  /// returned. Auth errors (401/403) are never masked by the cache.
  Future<BackendResponse> getJson(
    Uri uri, {
    required String apiKey,
    required String authMethod,
    Duration? cacheFor,
  }) async {
    final store = cacheFor == null ? null : cache;
    final key = uri.toString();
    if (store != null) {
      final hit = store.read(key);
      if (hit != null && DateTime.now().difference(hit.storedAt) < cacheFor!) {
        return _fromCache(hit.body);
      }
    }
    final res = await _fetchJson(uri, apiKey: apiKey, authMethod: authMethod);
    if (store != null) {
      if (res.isSuccess) {
        await store.write(key, res.body);
      } else if (res.statusCode == 0) {
        final stale = store.read(key);
        if (stale != null) return _fromCache(stale.body);
      }
    }
    return res;
  }

  BackendResponse _fromCache(String body) =>
      BackendResponse(statusCode: 200, body: body, json: _decodeMap(body), fromCache: true);

  static Map<String, dynamic>? _decodeMap(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final raw = jsonDecode(body);
      return raw is Map<String, dynamic> ? raw : null;
    } catch (_) {
      return null;
    }
  }

  Future<BackendResponse> _fetchJson(
    Uri uri, {
    required String apiKey,
    required String authMethod,
  }) async {
    try {
      final request = await _httpClient.getUrl(uri).timeout(_timeout);
      request.headers.set('Accept', 'application/json');
      applyAuthHeaders(request.headers, apiKey: apiKey, authMethod: authMethod);

      final response = await request.close().timeout(_timeout);
      final responseBody = await utf8.decodeStream(response).timeout(_timeout);
      Map<String, dynamic>? decoded;
      if (responseBody.trim().isNotEmpty) {
        try {
          final raw = jsonDecode(responseBody);
          if (raw is Map<String, dynamic>) {
            decoded = raw;
          }
        } catch (_) {}
      }
      return BackendResponse(
        statusCode: response.statusCode,
        body: responseBody,
        json: decoded,
      );
    } catch (e) {
      return BackendResponse(
        statusCode: 0,
        body: '',
        error: e.toString(),
      );
    }
  }

  Future<HttpClientRequest> openSseRequest(
    Uri uri, {
    required String apiKey,
    required String authMethod,
  }) async {
    final request = await _httpClient.getUrl(uri);
    request.headers.set('Accept', 'text/event-stream');
    request.headers.set('Cache-Control', 'no-cache');
    applyAuthHeaders(request.headers, apiKey: apiKey, authMethod: authMethod);
    return request;
  }

  void close({bool force = false}) {
    _httpClient.close(force: force);
  }
}
