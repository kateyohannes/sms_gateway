import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';

class SseClientService {
  SseClientService({
    required this.settingsRepository,
    required this.gatewayRepository,
    BackendApiClient? apiClient,
    this.onQueuedSms,
  })  : _apiClient = apiClient ?? BackendApiClient(),
        _ownsApiClient = apiClient == null;

  final SettingsRepository settingsRepository;
  final GatewayRepository gatewayRepository;
  final BackendApiClient _apiClient;
  final bool _ownsApiClient;
  Future<void> Function()? onQueuedSms;

  HttpClient? _activeClient;
  StreamSubscription<String>? _streamSub;
  StreamSubscription<SystemSettings>? _settingsSub;
  Timer? _reconnectTimer;
  SystemSettings? _lastSettings;
  bool _isConnected = false;
  bool _disposed = false;
  int _connectionEpoch = 0;
  bool _loggedAuthError = false;

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();

  bool get isConnected => _isConnected;
  Stream<Map<String, dynamic>> get eventStream => _eventController.stream;

  void setQueuedSmsHandler(Future<void> Function()? handler) {
    onQueuedSms = handler;
  }

  void connect() {
    if (_disposed) return;
    _settingsSub ??= settingsRepository.watchSettings().listen(_onSettingsChanged);
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _streamSub?.cancel();
    _streamSub = null;
    _activeClient?.close(force: true);
    _activeClient = null;
    _connectInternal(++_connectionEpoch);
  }

  void disconnect() {
    _connectionEpoch++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _streamSub?.cancel();
    _streamSub = null;
    _activeClient?.close(force: true);
    _activeClient = null;
    _isConnected = false;
  }

  void _onSettingsChanged(SystemSettings next) {
    if (_disposed) return;
    final prev = _lastSettings;
    _lastSettings = next;
    if (prev == null) return;

    if (!next.gatewayEnabled) {
      disconnect();
      return;
    }

    final changed = prev.apiEndpoint != next.apiEndpoint ||
        prev.outgoingKey != next.outgoingKey ||
        prev.authMethod != next.authMethod ||
        prev.gatewayEnabled != next.gatewayEnabled;
    if (changed) {
      connect();
    }
  }

  Future<void> _connectInternal(int epoch) async {
    if (_disposed || epoch != _connectionEpoch) return;

    final settings = await settingsRepository.getSettings();
    _lastSettings ??= settings;
    final endpoint = settings.apiEndpoint.trim();

    if (endpoint.isEmpty || !endpoint.startsWith('http') || !settings.gatewayEnabled) {
      _isConnected = false;
      return;
    }

    try {
      final client = HttpClient();
      _activeClient = client;

      final uri = _apiClient.resolveApiUrl(endpoint, '/events/stream').replace(
            queryParameters: const {'topic': 'all'},
          );
      final request = await client.getUrl(uri);
      request.headers.set('Accept', 'text/event-stream');
      request.headers.set('Cache-Control', 'no-cache');
      _apiClient.applyAuthHeaders(
        request.headers,
        apiKey: settings.outgoingKey,
        authMethod: settings.outgoingAuthMethod,
      );

      final response = await request.close();
      if (_disposed || epoch != _connectionEpoch) {
        client.close(force: true);
        return;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        _isConnected = true;
        _loggedAuthError = false;

        _streamSub = response.transform(utf8.decoder).transform(const LineSplitter()).listen(
          (line) => _handleSseLine(line, settings),
          onError: (_) {
            if (epoch == _connectionEpoch) {
              _isConnected = false;
              _scheduleReconnect(const Duration(seconds: 5), epoch);
            }
          },
          onDone: () {
            if (epoch == _connectionEpoch) {
              _isConnected = false;
              _scheduleReconnect(const Duration(seconds: 5), epoch);
            }
          },
        );
      } else {
        await response.drain<void>();
        _isConnected = false;
        if (response.statusCode == HttpStatus.unauthorized ||
            response.statusCode == HttpStatus.forbidden) {
          if (!_loggedAuthError) {
            _loggedAuthError = true;
            await gatewayRepository.recordLog(
              level: LogLevel.error,
              message: 'SSE auth rejected (${response.statusCode}): verify API Key & Auth Method in Settings',
              isError: true,
            );
          }
          _scheduleReconnect(const Duration(seconds: 20), epoch);
        } else {
          _scheduleReconnect(const Duration(seconds: 10), epoch);
        }
      }
    } catch (_) {
      if (epoch == _connectionEpoch) {
        _isConnected = false;
        _scheduleReconnect(const Duration(seconds: 10), epoch);
      }
    }
  }

  void _scheduleReconnect(Duration delay, int epoch) {
    if (_disposed || epoch != _connectionEpoch) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (!_disposed && epoch == _connectionEpoch) {
        connect();
      }
    });
  }

  String _currentEvent = 'message';

  void _handleSseLine(String line, SystemSettings settings) {
    if (line.isEmpty) {
      _currentEvent = 'message';
      return;
    }
    if (line.startsWith(':')) {
      return;
    }
    if (line.startsWith('event:')) {
      _currentEvent = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      final dataStr = line.substring(5).trim();
      try {
        final decoded = jsonDecode(dataStr);
        if (decoded is Map<String, dynamic>) {
          final eventName = _currentEvent;
          if (!_eventController.isClosed) {
            _eventController.add({
              'event': eventName,
              'data': decoded,
            });
          }

          _routeSseEvent(eventName, decoded, settings);
        }
      } catch (_) {}
    }
  }

  void _routeSseEvent(
    String eventName,
    Map<String, dynamic> data,
    SystemSettings settings,
  ) {
    if (eventName == 'sms.queued') {
      onQueuedSms?.call();
      gatewayRepository.recordLog(
        level: LogLevel.sms,
        message: 'SSE: Queued SMS ${data['id'] ?? ''} -> ${data['recipient'] ?? ''}',
      );
      return;
    }

    if (eventName == 'device.heartbeat') {
      if (settings.verboseLogging) {
        gatewayRepository.recordLog(
          level: LogLevel.info,
          message: 'SSE: Heartbeat acknowledged for ${data['id'] ?? data['device_id'] ?? 'device'}',
        );
      }
      return;
    }

    if (eventName == 'connected') {
      gatewayRepository.recordLog(
        level: LogLevel.auth,
        message: 'SSE stream connected (${data['client_id'] ?? 'live'})',
      );
      return;
    }

    final isError = eventName == 'sms.failed' || eventName == 'device.offline';
    final level = switch (eventName) {
      'sms.created' || 'sms.incoming' => LogLevel.sms,
      'sms.dispatched' => LogLevel.sent,
      'sms.status_update' => LogLevel.delivery,
      'sms.failed' || 'device.offline' => LogLevel.error,
      'device.registered' => LogLevel.auth,
      _ => LogLevel.info,
    };

    final summary = data['recipient'] ?? data['sender'] ?? data['id'] ?? data['message'] ?? '';
    gatewayRepository.recordLog(
      level: level,
      message: summary.toString().isNotEmpty ? 'SSE [$eventName]: $summary' : 'SSE [$eventName]',
      isError: isError,
    );
  }

  void dispose() {
    _disposed = true;
    _settingsSub?.cancel();
    _settingsSub = null;
    disconnect();
    if (_ownsApiClient) {
      _apiClient.close(force: true);
    }
    _eventController.close();
  }
}
