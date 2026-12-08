import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/models/sms_device_capability.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';

class PermissionState extends Equatable {
  const PermissionState({
    this.report,
    this.capability,
    this.isLoading = false,
    this.errorMessage,
  });

  final SmsPermissionReport? report;
  final SmsDeviceCapability? capability;
  final bool isLoading;
  final String? errorMessage;

  bool get isFullyGranted => report?.allGranted ?? false;
  bool get isPartiallyGranted => report?.isPartiallyGranted ?? false;
  bool get hasPermanentlyDenied => report?.hasPermanentlyDenied ?? false;

  PermissionState copyWith({
    SmsPermissionReport? report,
    SmsDeviceCapability? capability,
    bool? isLoading,
    String? errorMessage,
  }) {
    return PermissionState(
      report: report ?? this.report,
      capability: capability ?? this.capability,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [report, capability, isLoading, errorMessage];
}

class PermissionCubit extends Cubit<PermissionState> {
  PermissionCubit({
    required this.smsService,
  }) : super(const PermissionState());

  final SmsService smsService;

  Future<void> checkPermissions() async {
    emit(state.copyWith(isLoading: true));
    try {
      final report = await smsService.checkPermissions();
      final cap = await smsService.getDeviceCapability();
      emit(state.copyWith(
        isLoading: false,
        report: report,
        capability: cap,
      ));
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> requestPermissions() async {
    emit(state.copyWith(isLoading: true));
    try {
      final report = await smsService.requestPermissions();
      final cap = await smsService.getDeviceCapability();
      emit(state.copyWith(
        isLoading: false,
        report: report,
        capability: cap,
      ));
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<bool> openAppSettings() async {
    return await smsService.openAppSettings();
  }
}
