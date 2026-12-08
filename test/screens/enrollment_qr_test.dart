import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/screens/enrollment/qr_scan_screen.dart';

void main() {
  test('parses the dashboard pairing QR (url-encoded url and code)', () {
    // Same format as the dashboard's AddDeviceModal pairing() string.
    final qr = parseEnrollmentQr(
      'smsgw://enroll?url=${Uri.encodeComponent('http://192.168.1.20:8090')}&code=K7QM-2XRD-9PWA',
    );
    expect(qr, isNotNull);
    expect(qr!.url, 'http://192.168.1.20:8090');
    expect(qr.code, 'K7QM-2XRD-9PWA');
  });

  test('accepts a bare code, with or without dashes', () {
    expect(parseEnrollmentQr('K7QM-2XRD-9PWA')?.code, 'K7QM-2XRD-9PWA');
    expect(parseEnrollmentQr('  k7qm2xrd9pwa ')?.url, isNull);
  });

  test('drops a non-http url but keeps the code', () {
    final qr = parseEnrollmentQr('smsgw://enroll?url=javascript:alert(1)&code=K7QM-2XRD-9PWA');
    expect(qr?.url, isNull);
    expect(qr?.code, 'K7QM-2XRD-9PWA');
  });

  test('rejects unrelated QR codes', () {
    expect(parseEnrollmentQr('https://example.com'), isNull);
    expect(parseEnrollmentQr('smsgw://enroll?url=http://x&code='), isNull);
    expect(parseEnrollmentQr('smsgw://other?code=K7QM-2XRD-9PWA'), isNull);
    expect(parseEnrollmentQr('WIFI:S:home;T:WPA;P:secret;;'), isNull);
  });
}
