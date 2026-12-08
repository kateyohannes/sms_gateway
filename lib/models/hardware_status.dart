import 'package:equatable/equatable.dart';

class AtCommandTrace extends Equatable {
  const AtCommandTrace({
    required this.timestamp,
    required this.command,
    required this.isTx,
    this.isError = false,
  });

  final String timestamp; // e.g. "05:22:00.890"
  final String command; // e.g. "TX: AT+CPIN?" or "RX: +CME ERROR: SIM not inserted (10)"
  final bool isTx;
  final bool isError;

  @override
  List<Object?> get props => [timestamp, command, isTx, isError];
}

class HardwareErrorEvent extends Equatable {
  const HardwareErrorEvent({
    required this.id,
    required this.title,
    required this.description,
    required this.errorCode,
    required this.severity,
    required this.occurrence,
    this.simSlotNumber = 1,
    this.traces = const [],
  });

  final String id;
  final String title;
  final String description;
  final String errorCode;
  final String severity;
  final String occurrence;
  final int simSlotNumber;
  final List<AtCommandTrace> traces;

  @override
  List<Object?> get props => [
        id,
        title,
        description,
        errorCode,
        severity,
        occurrence,
        simSlotNumber,
        traces,
      ];
}

class HardwareDiagnostics extends Equatable {
  const HardwareDiagnostics({
    required this.modemModel,
    required this.firmwareVersion,
    required this.temperatureCelsius,
    required this.batteryLevel,
    required this.isPowerConnected,
    required this.serialPortStatus,
    required this.atEchoStatus,
    this.deviceBrand = '',
    this.androidVersion = '',
    this.sdkVersion = 0,
    this.buildId = '',
    this.radioVersion = '',
    this.batteryStatus = 'DISCHARGING',
    this.batteryHealth = 'GOOD',
    this.batteryVoltage = 4000,
    this.totalRamMb = 0,
    this.availableRamMb = 0,
    this.totalStorageGb = 0.0,
    this.availableStorageGb = 0.0,
    this.uptime = '',
    this.networkOperator = '',
    this.simOperator = '',
    this.phoneType = '',
    this.networkType = '',
    this.activeSimCount = 1,
    this.isOnline = true,
  });

  final String modemModel;
  final String firmwareVersion;
  final double temperatureCelsius;
  final int batteryLevel;
  final bool isPowerConnected;
  final String serialPortStatus;
  final String atEchoStatus;

  final String deviceBrand;
  final String androidVersion;
  final int sdkVersion;
  final String buildId;
  final String radioVersion;
  final String batteryStatus;
  final String batteryHealth;
  final int batteryVoltage;
  final int totalRamMb;
  final int availableRamMb;
  final double totalStorageGb;
  final double availableStorageGb;
  final String uptime;
  final String networkOperator;
  final String simOperator;
  final String phoneType;
  final String networkType;
  final int activeSimCount;
  final bool isOnline;

  factory HardwareDiagnostics.fromMap(Map<dynamic, dynamic> map) {
    return HardwareDiagnostics(
      modemModel: (map['deviceModel'] as String?) ?? 'Android Telephony RIL',
      firmwareVersion: (map['androidVersion'] as String?) ?? 'Android OS',
      temperatureCelsius: ((map['batteryTemperature'] as num?) ?? 30.0).toDouble(),
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? 100,
      isPowerConnected: (map['isPowerConnected'] as bool?) ?? false,
      serialPortStatus: (map['serialPortStatus'] as String?) ?? 'RIL Baseband Connected',
      atEchoStatus: (map['atEchoStatus'] as String?) ?? 'Active',
      deviceBrand: (map['deviceBrand'] as String?) ?? '',
      androidVersion: (map['androidVersion'] as String?) ?? '',
      sdkVersion: (map['sdkVersion'] as num?)?.toInt() ?? 0,
      buildId: (map['buildId'] as String?) ?? '',
      radioVersion: (map['radioVersion'] as String?) ?? 'Cellular Baseband',
      batteryStatus: (map['batteryStatus'] as String?) ?? 'DISCHARGING',
      batteryHealth: (map['batteryHealth'] as String?) ?? 'GOOD',
      batteryVoltage: (map['batteryVoltage'] as num?)?.toInt() ?? 4000,
      totalRamMb: (map['totalRamMb'] as num?)?.toInt() ?? 0,
      availableRamMb: (map['availableRamMb'] as num?)?.toInt() ?? 0,
      totalStorageGb: ((map['totalStorageGb'] as num?) ?? 0.0).toDouble(),
      availableStorageGb: ((map['availableStorageGb'] as num?) ?? 0.0).toDouble(),
      uptime: (map['uptime'] as String?) ?? '00h 00m',
      networkOperator: (map['networkOperator'] as String?) ?? 'Cellular Network',
      simOperator: (map['simOperator'] as String?) ?? 'Cellular SIM',
      phoneType: (map['phoneType'] as String?) ?? 'GSM Baseband',
      networkType: (map['networkType'] as String?) ?? '4G LTE',
      activeSimCount: (map['activeSimCount'] as num?)?.toInt() ?? 1,
      isOnline: (map['isOnline'] as bool?) ?? true,
    );
  }

  @override
  List<Object?> get props => [
        modemModel,
        firmwareVersion,
        temperatureCelsius,
        batteryLevel,
        isPowerConnected,
        serialPortStatus,
        atEchoStatus,
        deviceBrand,
        androidVersion,
        sdkVersion,
        buildId,
        radioVersion,
        batteryStatus,
        batteryHealth,
        batteryVoltage,
        totalRamMb,
        availableRamMb,
        totalStorageGb,
        availableStorageGb,
        uptime,
        networkOperator,
        simOperator,
        phoneType,
        networkType,
        activeSimCount,
        isOnline,
      ];
}
