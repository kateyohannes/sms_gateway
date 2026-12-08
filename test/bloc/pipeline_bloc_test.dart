import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_bloc.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_event.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_state.dart';
import 'package:sms_mobile_gateway/repositories/mock_gateway_repository.dart';

void main() {
  group('PipelineBloc Tests', () {
    late MockGatewayRepository repository;
    late PipelineBloc bloc;

    setUp(() {
      repository = MockGatewayRepository();
      bloc = PipelineBloc(gatewayRepository: repository);
    });

    tearDown(() {
      bloc.close();
    });

    test('Initial state is PipelineState with initial status', () {
      expect(bloc.state.status, PipelineStateStatus.initial);
      expect(bloc.state.requests, isEmpty);
      expect(bloc.state.selectedRequest, isNull);
    });

    test('LoadPipelineRequestsEvent loads requests and selects first request', () async {
      bloc.add(const LoadPipelineRequestsEvent());
      await Future.delayed(const Duration(milliseconds: 200));

      expect(bloc.state.status, PipelineStateStatus.success);
      expect(bloc.state.requests.isNotEmpty, isTrue);
      expect(bloc.state.selectedRequest, isNotNull);
    });

    test('SelectRequestDetailEvent updates selected request', () async {
      bloc.add(const LoadPipelineRequestsEvent());
      await Future.delayed(const Duration(milliseconds: 200));

      final firstId = bloc.state.requests.first.id;
      bloc.add(SelectRequestDetailEvent(firstId));
      await Future.delayed(const Duration(milliseconds: 150));

      expect(bloc.state.selectedRequest?.id, firstId);
    });

    test('TriggerTestPipelineRequestEvent adds a trace and updates selected request', () async {
      bloc.add(const TriggerTestPipelineRequestEvent(
        recipient: '+251911482421',
        message: 'Automated test trace',
        sim: 'SIM 1 - MTN',
      ));
      await Future.delayed(const Duration(milliseconds: 200));

      expect(bloc.state.requests.isNotEmpty, isTrue);
      expect(bloc.state.feedbackMessage, contains('Test pipeline trace generated'));
    });
  });
}
