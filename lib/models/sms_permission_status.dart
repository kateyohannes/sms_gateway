import 'package:equatable/equatable.dart';

enum SmsPermissionState {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unknown;

  static SmsPermissionState fromString(String? value) {
    return switch (value?.toLowerCase()) {
      'granted' => SmsPermissionState.granted,
      'permanentlydenied' => SmsPermissionState.permanentlyDenied,
      'restricted' => SmsPermissionState.restricted,
      'denied' => SmsPermissionState.denied,
      _ => SmsPermissionState.unknown,
    };
  }

  bool get isGranted => this == SmsPermissionState.granted;
  bool get isPermanentlyDenied => this == SmsPermissionState.permanentlyDenied;
}

class SmsPermissionReport extends Equatable {
  const SmsPermissionReport({
    required this.sendSms,
    required this.readSms,
    required this.receiveSms,
    required this.readPhoneState,
    required this.allGranted,
    required this.hasPermanentlyDenied,
  });

  final SmsPermissionState sendSms;
  final SmsPermissionState readSms;
  final SmsPermissionState receiveSms;
  final SmsPermissionState readPhoneState;
  final bool allGranted;
  final bool hasPermanentlyDenied;

  bool get isPartiallyGranted =>
      !allGranted &&
      (sendSms.isGranted || readSms.isGranted || receiveSms.isGranted);

  factory SmsPermissionReport.fromMap(Map<dynamic, dynamic> map) {
    final send = SmsPermissionState.fromString(map['sendSms'] as String?);
    final read = SmsPermissionState.fromString(map['readSms'] as String?);
    final receive = SmsPermissionState.fromString(map['receiveSms'] as String?);
    final phone = SmsPermissionState.fromString(map['readPhoneState'] as String?);

    return SmsPermissionReport(
      sendSms: send,
      readSms: read,
      receiveSms: receive,
      readPhoneState: phone,
      allGranted: (map['allGranted'] as bool?) ?? (send.isGranted && receive.isGranted),
      hasPermanentlyDenied: (map['hasPermanentlyDenied'] as bool?) ??
          (send.isPermanentlyDenied || read.isPermanentlyDenied || receive.isPermanentlyDenied),
    );
  }

  factory SmsPermissionReport.allDenied() {
    return const SmsPermissionReport(
      sendSms: SmsPermissionState.denied,
      readSms: SmsPermissionState.denied,
      receiveSms: SmsPermissionState.denied,
      readPhoneState: SmsPermissionState.denied,
      allGranted: false,
      hasPermanentlyDenied: false,
    );
  }

  factory SmsPermissionReport.allGranted() {
    return const SmsPermissionReport(
      sendSms: SmsPermissionState.granted,
      readSms: SmsPermissionState.granted,
      receiveSms: SmsPermissionState.granted,
      readPhoneState: SmsPermissionState.granted,
      allGranted: true,
      hasPermanentlyDenied: false,
    );
  }

  @override
  List<Object?> get props => [
        sendSms,
        readSms,
        receiveSms,
        readPhoneState,
        allGranted,
        hasPermanentlyDenied,
      ];
}
