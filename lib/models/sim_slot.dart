import 'package:equatable/equatable.dart';

class SimSlot extends Equatable {
  const SimSlot({
    required this.slotNumber,
    required this.name,
    required this.carrier,
    required this.isActive,
    this.phoneNumber,
    this.signalDbm = -75,
    this.networkType = '4G LTE',
    this.imei = '862345041234567',
    this.iccid = '8925101234567890123',
    this.lastErrorCode,
  });

  final int slotNumber;
  final String name;
  final String carrier;
  final bool isActive;
  final String? phoneNumber;
  final int signalDbm;
  final String networkType;
  final String imei;
  final String iccid;
  final String? lastErrorCode;

  String get statusLabel => isActive ? 'ACTIVE' : 'INACTIVE';

  SimSlot copyWith({
    int? slotNumber,
    String? name,
    String? carrier,
    bool? isActive,
    String? phoneNumber,
    int? signalDbm,
    String? networkType,
    String? imei,
    String? iccid,
    String? lastErrorCode,
  }) {
    return SimSlot(
      slotNumber: slotNumber ?? this.slotNumber,
      name: name ?? this.name,
      carrier: carrier ?? this.carrier,
      isActive: isActive ?? this.isActive,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      signalDbm: signalDbm ?? this.signalDbm,
      networkType: networkType ?? this.networkType,
      imei: imei ?? this.imei,
      iccid: iccid ?? this.iccid,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'slotNumber': slotNumber,
      'name': name,
      'carrier': carrier,
      'isActive': isActive,
      'phoneNumber': phoneNumber,
      'signalDbm': signalDbm,
      'networkType': networkType,
      'imei': imei,
      'iccid': iccid,
      'lastErrorCode': lastErrorCode,
    };
  }

  factory SimSlot.fromJson(Map<String, dynamic> json) {
    return SimSlot(
      slotNumber: json['slotNumber'] as int? ?? 1,
      name: json['name'] as String? ?? 'SIM Slot 1',
      carrier: json['carrier'] as String? ?? 'Cellular',
      isActive: json['isActive'] as bool? ?? true,
      phoneNumber: json['phoneNumber'] as String?,
      signalDbm: json['signalDbm'] as int? ?? -75,
      networkType: json['networkType'] as String? ?? '4G LTE',
      imei: json['imei'] as String? ?? '',
      iccid: json['iccid'] as String? ?? '',
      lastErrorCode: json['lastErrorCode'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        slotNumber,
        name,
        carrier,
        isActive,
        phoneNumber,
        signalDbm,
        networkType,
        imei,
        iccid,
        lastErrorCode,
      ];
}
