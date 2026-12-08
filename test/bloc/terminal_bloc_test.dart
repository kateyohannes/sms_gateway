import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_bloc.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_event.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_state.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/repositories/mock_gateway_repository.dart';

void main() {
  group('TerminalBloc Tests', () {
    late MockGatewayRepository repository;
    late TerminalBloc bloc;

    setUp(() {
      repository = MockGatewayRepository();
      bloc = TerminalBloc(gatewayRepository: repository);
    });

    tearDown(() {
      bloc.close();
    });

    test('Initial state is TerminalState with initial status and empty logs', () {
      expect(bloc.state.status, TerminalStatus.initial);
      expect(bloc.state.allLogs, isEmpty);
      expect(bloc.state.filteredLogs, isEmpty);
      expect(bloc.state.isPaused, isFalse);
    });

    test('LoadTerminalLogsEvent loads logs and applies active filter', () async {
      bloc.add(const LoadTerminalLogsEvent());
      await Future.delayed(const Duration(milliseconds: 180));

      expect(bloc.state.status, TerminalStatus.success);
      expect(bloc.state.allLogs.isNotEmpty, isTrue);
      expect(bloc.state.filteredLogs.length, bloc.state.allLogs.length);
    });

    test('FilterTerminalLogsEvent filters logs by log level', () async {
      bloc.add(const LoadTerminalLogsEvent());
      await Future.delayed(const Duration(milliseconds: 180));

      bloc.add(const FilterTerminalLogsEvent(LogLevel.error));
      await Future.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.activeFilter, LogLevel.error);
      expect(bloc.state.filteredLogs.every((l) => l.level == LogLevel.error), isTrue);
    });

    test('SubmitTerminalCommandEvent executes AT command and updates output', () async {
      bloc.add(const SubmitTerminalCommandEvent('status'));
      await Future.delayed(const Duration(milliseconds: 150));

      expect(bloc.state.lastCommandOutput, contains('GATEWAY STATUS'));
    });

    test('ToggleTerminalPauseEvent pauses/resumes terminal log reception', () async {
      expect(bloc.state.isPaused, isFalse);

      bloc.add(const ToggleTerminalPauseEvent());
      await Future.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isPaused, isTrue);

      bloc.add(const ToggleTerminalPauseEvent());
      await Future.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isPaused, isFalse);
    });

    test('ClearTerminalLogsEvent clears all logs and sets notice', () async {
      bloc.add(const LoadTerminalLogsEvent());
      await Future.delayed(const Duration(milliseconds: 180));

      bloc.add(const ClearTerminalLogsEvent());
      await Future.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.allLogs, isEmpty);
      expect(bloc.state.filteredLogs, isEmpty);
      expect(bloc.state.lastCommandOutput, 'Terminal buffer cleared.');
    });
  });
}
