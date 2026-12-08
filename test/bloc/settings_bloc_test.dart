import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_bloc.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_event.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_state.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';

void main() {
  group('SettingsBloc Tests', () {
    late MockSettingsRepository repository;
    late SettingsBloc settingsBloc;

    setUp(() {
      repository = MockSettingsRepository();
      settingsBloc = SettingsBloc(settingsRepository: repository);
    });

    tearDown(() {
      settingsBloc.close();
    });

    test('LoadSettingsEvent loads system configuration', () async {
      settingsBloc.add(const LoadSettingsEvent());
      await expectLater(
        settingsBloc.stream,
        emitsInOrder([
          const SettingsState(status: SettingsStatus.loading),
          predicate<SettingsState>((s) =>
              s.status == SettingsStatus.success &&
              s.settings != null &&
              s.settings!.gatewayEnabled == true),
        ]),
      );
    });

    test('ToggleGatewayMasterEvent updates gateway state', () async {
      settingsBloc.add(const LoadSettingsEvent());
      await Future.delayed(const Duration(milliseconds: 150));

      settingsBloc.add(const ToggleGatewayMasterEvent(false));
      await Future.delayed(const Duration(milliseconds: 150));

      expect(settingsBloc.state.settings?.gatewayEnabled, isFalse);
    });
  });
}
