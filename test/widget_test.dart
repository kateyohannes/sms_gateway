import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_mobile_gateway/main.dart';
import 'package:sms_mobile_gateway/repositories/mock_gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/mock_sms_repository.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/mock_sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/sync/sse_client_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';
import 'package:sms_mobile_gateway/widgets/app_bottom_nav.dart';

void main() {
  testWidgets('SMS Gateway App boots up and displays Dashboard with metrics',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final smsService = MockSmsService();
    final gatewayRepo = MockGatewayRepository();
    final smsRepo = MockSmsRepository();
    final settingsRepo = MockSettingsRepository();

    final httpGatewayServer = HttpGatewayServer(
      smsRepository: smsRepo,
      gatewayRepository: gatewayRepo,
      settingsRepository: settingsRepo,
    );

    final webhookService = WebhookForwarderService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
    );

    final backendSyncService = BackendSyncService(
      smsService: smsService,
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
      httpGatewayServer: httpGatewayServer,
    );

    final sseClientService = SseClientService(
      settingsRepository: settingsRepo,
      gatewayRepository: gatewayRepo,
    );

    await tester.pumpWidget(
      SmsGatewayApp(
        smsService: smsService,
        gatewayRepository: gatewayRepo,
        smsRepository: smsRepo,
        settingsRepository: settingsRepo,
        httpGatewayServer: httpGatewayServer,
        webhookService: webhookService,
        backendSyncService: backendSyncService,
        sseClientService: sseClientService,
      ),
    );

    // The dashboard sits behind the enrollment gate: enroll the mock phone.
    settingsRepo.getSettings().then(
      (s) => settingsRepo.saveSettings(s.copyWith(deviceToken: 'gwd_test', gatewaySecret: 'gws_test')),
    );

    // Pump frames to load settings, pass the gate and load initial bloc data
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify header branding
    expect(find.text('SMS_GATEWAY'), findsWidgets);
    expect(find.text('ONLINE'), findsWidgets);

    // Verify Metric cards on Dashboard
    expect(find.text('SMS SENT TODAY'), findsOneWidget);
    expect(find.text('DELIVERY RATE'), findsOneWidget);
    expect(find.text('THROUGHPUT'), findsOneWidget);

    // Verify Bottom Navigation tabs
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Terminal'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Tap on Terminal Tab in bottom nav
    await tester.tap(find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text('Terminal'),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify Terminal screen elements
    expect(find.text('LIVE'), findsWidgets);
    expect(find.text('ALL'), findsOneWidget);
    expect(find.text('REQUEST'), findsWidgets);
    expect(find.text('ERROR'), findsWidgets);

    // Tap on SMS Tab in bottom nav
    await tester.tap(find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text('SMS'),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify SMS Logs screen
    expect(find.text('SMS Logs'), findsOneWidget);
    expect(find.text('Delivered'), findsWidgets);
    expect(find.text('Failed'), findsWidgets);

    // Tap on Settings Tab in bottom nav
    await tester.tap(find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text('Settings'),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify Settings screen
    expect(find.text('System Settings'), findsOneWidget);
    expect(find.text('Gateway Status'), findsOneWidget);
    expect(find.text('Device enrollment'), findsOneWidget);
    expect(find.text('ENROLLED'), findsWidgets); // status pill + enrolled-at fact
    expect(find.text('API Configuration'), findsOneWidget);

    // Scroll until the card is on screen rather than by a fixed offset, so adding
    // cards above it does not break the test.
    await tester.dragUntilVisible(find.text('Hardware & SIM'), find.byType(ListView), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Hardware & SIM'), findsOneWidget);
  });

  testWidgets('A phone that is not tokenized opens the enrollment screen, not the app',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final smsService = MockSmsService();
    final gatewayRepo = MockGatewayRepository();
    final smsRepo = MockSmsRepository();
    final settingsRepo = MockSettingsRepository(); // no device token
    final httpGatewayServer = HttpGatewayServer(
      smsRepository: smsRepo,
      gatewayRepository: gatewayRepo,
      settingsRepository: settingsRepo,
    );

    await tester.pumpWidget(
      SmsGatewayApp(
        smsService: smsService,
        gatewayRepository: gatewayRepo,
        smsRepository: smsRepo,
        settingsRepository: settingsRepo,
        httpGatewayServer: httpGatewayServer,
        webhookService: WebhookForwarderService(
          smsService: smsService,
          settingsRepository: settingsRepo,
          gatewayRepository: gatewayRepo,
        ),
        backendSyncService: BackendSyncService(
          smsService: smsService,
          settingsRepository: settingsRepo,
          gatewayRepository: gatewayRepo,
          httpGatewayServer: httpGatewayServer,
        ),
        sseClientService: SseClientService(
          settingsRepository: settingsRepo,
          gatewayRepository: gatewayRepo,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Enroll this device'), findsOneWidget);
    expect(find.text('Scan QR code'), findsOneWidget);
    expect(find.byType(AppBottomNav), findsNothing);
  });
}
