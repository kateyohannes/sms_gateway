import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/permission/permission_cubit.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';

void main() {
  group('PermissionCubit Tests', () {
    late MockSmsService mockService;
    late PermissionCubit cubit;

    setUp(() {
      mockService = MockSmsService();
      cubit = PermissionCubit(smsService: mockService);
    });

    tearDown(() {
      cubit.close();
    });

    test('Initial state has null report and not loading', () {
      expect(cubit.state.report, isNull);
      expect(cubit.state.isLoading, isFalse);
    });

    test('checkPermissions queries native report and device capability', () async {
      await cubit.checkPermissions();

      expect(cubit.state.report?.allGranted, isTrue);
      expect(cubit.state.capability?.isSupported, isTrue);
      expect(cubit.state.capability?.isDualSimSupported, isTrue);
    });

    test('requestPermissions requests runtime permissions', () async {
      mockService.setPermissions(SmsPermissionReport.allDenied());
      await cubit.checkPermissions();
      expect(cubit.state.isFullyGranted, isFalse);

      await cubit.requestPermissions();
      expect(cubit.state.isFullyGranted, isTrue);
    });

    test('openAppSettings returns true on successful intent launch', () async {
      final res = await cubit.openAppSettings();
      expect(res, isTrue);
    });
  });
}
