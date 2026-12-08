import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/core/utils/input_validators.dart';

void main() {
  group('InputValidators Tests', () {
    test('Validates international phone numbers correctly', () {
      expect(InputValidators.validatePhoneNumber('+251911482421'), isNull);
      expect(InputValidators.validatePhoneNumber('+12025550143'), isNull);
      expect(InputValidators.validatePhoneNumber('0911482421'), isNull);
      expect(InputValidators.validatePhoneNumber(''), isNotNull);
      expect(InputValidators.validatePhoneNumber('   '), isNotNull);
      expect(InputValidators.validatePhoneNumber('invalid-phone'), isNotNull);
      expect(InputValidators.validatePhoneNumber('123'), isNotNull);
    });

    test('Validates SMS body content correctly', () {
      expect(InputValidators.validateSmsBody('Hello world'), isNull);
      expect(InputValidators.validateSmsBody(''), isNotNull);
      expect(InputValidators.validateSmsBody('   '), isNotNull);
      
      final veryLong = 'A' * 1601;
      expect(InputValidators.validateSmsBody(veryLong), isNotNull);
    });

    test('Validates endpoint URLs correctly', () {
      expect(InputValidators.validateEndpointUrl('https://api.sms-gateway.internal/v1'), isNull);
      expect(InputValidators.validateEndpointUrl('http://192.168.1.100:8080/sms'), isNull);
      expect(InputValidators.validateEndpointUrl('not-a-url'), isNotNull);
      expect(InputValidators.validateEndpointUrl(''), isNotNull);
    });

    test('Validates API keys correctly', () {
      expect(InputValidators.validateApiKey('gw_sec_live_99401284'), isNull);
      expect(InputValidators.validateApiKey('short'), isNotNull);
      expect(InputValidators.validateApiKey(''), isNotNull);
    });
  });
}
