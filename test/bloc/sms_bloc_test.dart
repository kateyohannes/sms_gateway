import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_state.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/repositories/mock_sms_repository.dart';

void main() {
  group('SmsBloc Tests', () {
    late MockSmsRepository repository;
    late SmsBloc smsBloc;

    setUp(() {
      repository = MockSmsRepository();
      smsBloc = SmsBloc(smsRepository: repository);
    });

    tearDown(() {
      smsBloc.close();
    });

    test('Initial state is SmsState with initial status', () {
      expect(smsBloc.state.status, SmsStateStatus.initial);
      expect(smsBloc.state.messages, isEmpty);
    });

    test('LoadSmsListEvent populates message list', () async {
      smsBloc.add(const LoadSmsListEvent());
      await expectLater(
        smsBloc.stream,
        emitsInOrder([
          const SmsState(status: SmsStateStatus.loading),
          predicate<SmsState>((s) =>
              s.status == SmsStateStatus.success && s.messages.isNotEmpty),
        ]),
      );
    });

    test('FilterSmsByStatusEvent filters message list', () async {
      smsBloc.add(const LoadSmsListEvent());
      await Future.delayed(const Duration(milliseconds: 150));

      smsBloc.add(const FilterSmsByStatusEvent(SmsStatus.delivered));
      await Future.delayed(const Duration(milliseconds: 150));

      expect(
        smsBloc.state.messages.every((m) => m.status == SmsStatus.delivered),
        isTrue,
      );
    });

    test('SendSmsSubmittedEvent adds a new message and updates list', () async {
      smsBloc.add(
        const SendSmsSubmittedEvent(
          recipient: '+251911999999',
          body: 'Test dispatch verification',
          simSlot: 1,
        ),
      );

      await Future.delayed(const Duration(milliseconds: 150));

      expect(smsBloc.state.isSending, isFalse);
      expect(smsBloc.state.selectedMessage?.body, 'Test dispatch verification');
      expect(
        smsBloc.state.messages.any((m) => m.body == 'Test dispatch verification'),
        isTrue,
      );
    });
  });
}
