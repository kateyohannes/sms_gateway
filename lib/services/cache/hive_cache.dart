import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';

/// Disk-backed cache (Hive) for backend GET responses and the device's
/// enrollment flag. Survives app restarts, so screens show the last known data
/// instantly and keep working while the backend is unreachable.
class HiveCache {
  HiveCache._(this._responses, this._state);

  static const _responsesBox = 'backend_responses';
  static const _stateBox = 'gateway_state';
  static const _tokenizedKey = 'tokenized';
  static const _verifiedAtKey = 'verified_at';

  final Box<String> _responses;
  final Box<dynamic> _state;

  /// Opens the boxes. Pass [directory] in tests; the app uses the default app dir.
  static Future<HiveCache> open({String? directory}) async {
    if (directory != null) {
      Hive.init(directory);
    } else {
      await Hive.initFlutter();
    }
    return HiveCache._(
      await Hive.openBox<String>(_responsesBox),
      await Hive.openBox<dynamic>(_stateBox),
    );
  }

  /// Cached body for [key] and when it was stored, or null.
  ({String body, DateTime storedAt})? read(String key) {
    final raw = _responses.get(key);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return (
        body: m['b'] as String,
        storedAt: DateTime.fromMillisecondsSinceEpoch(m['t'] as int),
      );
    } catch (_) {
      return null; // corrupt entry: treat as a miss
    }
  }

  Future<void> write(String key, String body) => _responses.put(
    key,
    jsonEncode({'b': body, 't': DateTime.now().millisecondsSinceEpoch}),
  );

  Future<void> clearResponses() => _responses.clear();

  /// Persisted "this phone holds a valid device token" flag.
  bool get isTokenized =>
      _state.get(_tokenizedKey, defaultValue: false) as bool;

  /// When the backend last confirmed the token, or null if never.
  DateTime? get verifiedAt {
    final ms = _state.get(_verifiedAtKey) as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> markTokenized({required bool verified}) async {
    await _state.put(_tokenizedKey, true);
    if (verified) {
      await _state.put(_verifiedAtKey, DateTime.now().millisecondsSinceEpoch);
    }
  }

  /// Not tokenized any more: also drop cached responses, which belonged to that identity.
  Future<void> markNotTokenized() async {
    await _state.put(_tokenizedKey, false);
    await _state.delete(_verifiedAtKey);
    await clearResponses();
  }
}
