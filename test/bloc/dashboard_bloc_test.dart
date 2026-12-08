import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_event.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_state.dart';
import 'package:sms_mobile_gateway/repositories/mock_gateway_repository.dart';

void main() {
  group('DashboardBloc Tests', () {
    late MockGatewayRepository repository;
    late DashboardBloc bloc;

    setUp(() {
      repository = MockGatewayRepository();
      bloc = DashboardBloc(gatewayRepository: repository);
    });

    tearDown(() {
      bloc.close();
    });

    test('Initial state is DashboardState with initial status', () {
      expect(bloc.state.status, DashboardStatus.initial);
      expect(bloc.state.metrics, isNull);
      expect(bloc.state.recentLogs, isEmpty);
    });

    test('LoadDashboardEvent loads metrics and recent logs successfully', () async {
      bloc.add(const LoadDashboardEvent());
      await Future.delayed(const Duration(milliseconds: 200));

      expect(bloc.state.status, DashboardStatus.success);
      expect(bloc.state.metrics, isNotNull);
      expect(bloc.state.metrics?.smsSentToday, 1248);
      expect(bloc.state.recentLogs.isNotEmpty, isTrue);
    });

    test('RefreshDashboardEvent updates metrics state', () async {
      bloc.add(const RefreshDashboardEvent());
      await Future.delayed(const Duration(milliseconds: 200));

      expect(bloc.state.status, DashboardStatus.success);
      expect(bloc.state.metrics, isNotNull);
    });
  });
}
