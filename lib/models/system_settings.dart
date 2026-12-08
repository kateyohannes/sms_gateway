import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/sim_slot.dart';

class SystemSettings extends Equatable {
  /// Build-time defaults: flutter run --dart-define=GATEWAY_API_KEY=... --dart-define=GATEWAY_API_ENDPOINT=...
  /// With no key the embedded server rejects every request until one is set in Settings.
  static const String defaultApiKey = String.fromEnvironment('GATEWAY_API_KEY');
  static const String defaultApiEndpoint =
      String.fromEnvironment('GATEWAY_API_ENDPOINT', defaultValue: 'http://10.0.2.2:8090/v1');

  const SystemSettings({
    required this.gatewayEnabled,
    required this.apiEndpoint,
    required this.apiKey,
    required this.authMethod,
    required this.simSlots,
    required this.retentionDays,
    required this.maxLogEntries,
    required this.verboseLogging,
    required this.alertGatewayOffline,
    required this.alertDeliveryFailed,
    required this.alertApiFailed,
    this.serverPort = 8080,
    this.serverHost = '0.0.0.0',
    this.deviceToken = '',
    this.gatewaySecret = '',
    this.enrolledDeviceId = '',
    this.enrolledAt = '',
  });

  final bool gatewayEnabled;
  final String apiEndpoint;
  final String apiKey;
  final String authMethod; // 'Bearer Token', 'API Key Header', 'Basic Auth'
  final List<SimSlot> simSlots;
  final int retentionDays;
  final int maxLogEntries;
  final bool verboseLogging;
  final bool alertGatewayOffline;
  final bool alertDeliveryFailed;
  final bool alertApiFailed;
  final int serverPort;
  final String serverHost;

  /// Set by device enrollment (POST /v1/devices/enroll).
  /// deviceToken authenticates this phone to the backend; gatewaySecret is what
  /// the backend presents when it pushes an SMS to this phone.
  final String deviceToken;
  final String gatewaySecret;
  final String enrolledDeviceId;
  final String enrolledAt; // ISO-8601

  bool get isEnrolled => deviceToken.isNotEmpty;

  /// Credential for requests this phone makes to the backend.
  String get outgoingKey => isEnrolled ? deviceToken : apiKey;
  String get outgoingAuthMethod => isEnrolled ? 'Bearer Token' : authMethod;

  /// Credential the backend must present when it calls this phone.
  String get incomingKey => isEnrolled ? gatewaySecret : apiKey;

  SystemSettings copyWith({
    bool? gatewayEnabled,
    String? apiEndpoint,
    String? apiKey,
    String? authMethod,
    List<SimSlot>? simSlots,
    int? retentionDays,
    int? maxLogEntries,
    bool? verboseLogging,
    bool? alertGatewayOffline,
    bool? alertDeliveryFailed,
    bool? alertApiFailed,
    int? serverPort,
    String? serverHost,
    String? deviceToken,
    String? gatewaySecret,
    String? enrolledDeviceId,
    String? enrolledAt,
  }) {
    return SystemSettings(
      gatewayEnabled: gatewayEnabled ?? this.gatewayEnabled,
      apiEndpoint: apiEndpoint ?? this.apiEndpoint,
      apiKey: apiKey ?? this.apiKey,
      authMethod: authMethod ?? this.authMethod,
      simSlots: simSlots ?? this.simSlots,
      retentionDays: retentionDays ?? this.retentionDays,
      maxLogEntries: maxLogEntries ?? this.maxLogEntries,
      verboseLogging: verboseLogging ?? this.verboseLogging,
      alertGatewayOffline: alertGatewayOffline ?? this.alertGatewayOffline,
      alertDeliveryFailed: alertDeliveryFailed ?? this.alertDeliveryFailed,
      alertApiFailed: alertApiFailed ?? this.alertApiFailed,
      serverPort: serverPort ?? this.serverPort,
      serverHost: serverHost ?? this.serverHost,
      deviceToken: deviceToken ?? this.deviceToken,
      gatewaySecret: gatewaySecret ?? this.gatewaySecret,
      enrolledDeviceId: enrolledDeviceId ?? this.enrolledDeviceId,
      enrolledAt: enrolledAt ?? this.enrolledAt,
    );
  }

  /// Settings with enrollment credentials removed (after revoke / "forget").
  SystemSettings withoutEnrollment() =>
      copyWith(deviceToken: '', gatewaySecret: '', enrolledDeviceId: '', enrolledAt: '');

  Map<String, dynamic> toJson() {
    return {
      'gatewayEnabled': gatewayEnabled,
      'apiEndpoint': apiEndpoint,
      'apiKey': apiKey,
      'authMethod': authMethod,
      'simSlots': simSlots.map((s) => s.toJson()).toList(),
      'retentionDays': retentionDays,
      'maxLogEntries': maxLogEntries,
      'verboseLogging': verboseLogging,
      'alertGatewayOffline': alertGatewayOffline,
      'alertDeliveryFailed': alertDeliveryFailed,
      'alertApiFailed': alertApiFailed,
      'serverPort': serverPort,
      'serverHost': serverHost,
      'deviceToken': deviceToken,
      'gatewaySecret': gatewaySecret,
      'enrolledDeviceId': enrolledDeviceId,
      'enrolledAt': enrolledAt,
    };
  }

  factory SystemSettings.fromJson(Map<String, dynamic> json) {
    final slotsRaw = json['simSlots'] as List<dynamic>? ?? [];
    final slots = slotsRaw
        .map((s) => SimSlot.fromJson(Map<String, dynamic>.from(s as Map)))
        .toList();

    return SystemSettings(
      gatewayEnabled: json['gatewayEnabled'] as bool? ?? true,
      apiEndpoint: json['apiEndpoint'] as String? ?? defaultApiEndpoint,
      apiKey: json['apiKey'] as String? ?? defaultApiKey,
      authMethod: json['authMethod'] as String? ?? 'API Key Header',
      simSlots: slots,
      retentionDays: json['retentionDays'] as int? ?? 30,
      maxLogEntries: json['maxLogEntries'] as int? ?? 5000,
      verboseLogging: json['verboseLogging'] as bool? ?? false,
      alertGatewayOffline: json['alertGatewayOffline'] as bool? ?? true,
      alertDeliveryFailed: json['alertDeliveryFailed'] as bool? ?? true,
      alertApiFailed: json['alertApiFailed'] as bool? ?? false,
      serverPort: json['serverPort'] as int? ?? 8080,
      serverHost: json['serverHost'] as String? ?? '0.0.0.0',
      deviceToken: json['deviceToken'] as String? ?? '',
      gatewaySecret: json['gatewaySecret'] as String? ?? '',
      enrolledDeviceId: json['enrolledDeviceId'] as String? ?? '',
      enrolledAt: json['enrolledAt'] as String? ?? '',
    );
  }

  @override
  List<Object?> get props => [
        gatewayEnabled,
        apiEndpoint,
        apiKey,
        authMethod,
        simSlots,
        retentionDays,
        maxLogEntries,
        verboseLogging,
        alertGatewayOffline,
        alertDeliveryFailed,
        alertApiFailed,
        serverPort,
        serverHost,
        deviceToken,
        gatewaySecret,
        enrolledDeviceId,
        enrolledAt,
      ];
}
