import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_event.dart';
import 'package:sms_mobile_gateway/bloc/permission/permission_cubit.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_bloc.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_event.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_bloc.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_bloc.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_event.dart';
import 'package:sms_mobile_gateway/config/app_config.dart';
import 'package:sms_mobile_gateway/core/utils/app_lifecycle_handler.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/hybrid_sms_repository.dart';
import 'package:sms_mobile_gateway/repositories/real_gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/real_settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/screens/enrollment/enrollment_gate.dart';
import 'package:sms_mobile_gateway/screens/main_scaffold.dart';
import 'package:sms_mobile_gateway/services/cache/hive_cache.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sms/native_sms_service.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';
import 'package:sms_mobile_gateway/services/sync/backend_api_client.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/sync/sse_client_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';
import 'package:sms_mobile_gateway/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final smsService = NativeSmsService();
  final cache = await HiveCache.open();
  final backendApiClient = BackendApiClient(cache: cache);
  final settingsRepository = RealSettingsRepository(smsService: smsService);
  final gatewayRepository = RealGatewayRepository(
    smsService: smsService,
    settingsRepository: settingsRepository,
    apiClient: backendApiClient,
  );
  final smsRepository = HybridSmsRepository(smsService: smsService);

  final webhookService = WebhookForwarderService(
    smsService: smsService,
    settingsRepository: settingsRepository,
    gatewayRepository: gatewayRepository,
    apiClient: backendApiClient,
  );

  final httpGatewayServer = HttpGatewayServer(
    smsRepository: smsRepository,
    gatewayRepository: gatewayRepository,
    settingsRepository: settingsRepository,
    webhookService: webhookService,
    apiClient: backendApiClient,
  );

  final backendSyncService = BackendSyncService(
    smsService: smsService,
    settingsRepository: settingsRepository,
    gatewayRepository: gatewayRepository,
    httpGatewayServer: httpGatewayServer,
    smsRepository: smsRepository,
    apiClient: backendApiClient,
  );

  // Sync mobile-originated outbound SMS (e.g. Send Test SMS sheet, LAN client) to backend
  smsRepository.setOnOutboundSms(backendSyncService.syncOutboundSms);

  final sseClientService = SseClientService(
    settingsRepository: settingsRepository,
    gatewayRepository: gatewayRepository,
    apiClient: backendApiClient,
    onQueuedSms: backendSyncService.pullPendingMessages,
  );

  smsRepository.attachBackend(
    apiClient: backendApiClient,
    settingsRepository: settingsRepository,
    sseStream: sseClientService.eventStream,
  );
  gatewayRepository.attachSseStream(sseClientService.eventStream);

  // Load persisted server port/host before starting embedded REST server
  final initialSettings = await settingsRepository.getSettings();
  await httpGatewayServer.start(
    port: initialSettings.serverPort,
    host: initialSettings.serverHost,
  );
  backendSyncService.start();
  sseClientService.connect();

  runApp(
    SmsGatewayApp(
      smsService: smsService,
      gatewayRepository: gatewayRepository,
      smsRepository: smsRepository,
      settingsRepository: settingsRepository,
      httpGatewayServer: httpGatewayServer,
      webhookService: webhookService,
      backendSyncService: backendSyncService,
      sseClientService: sseClientService,
      cache: cache,
    ),
  );
}

class SmsGatewayApp extends StatelessWidget {
  const SmsGatewayApp({
    super.key,
    required this.smsService,
    required this.gatewayRepository,
    required this.smsRepository,
    required this.settingsRepository,
    required this.httpGatewayServer,
    required this.webhookService,
    required this.backendSyncService,
    required this.sseClientService,
    this.cache,
  });

  final SmsService smsService;
  final GatewayRepository gatewayRepository;
  final SmsRepository smsRepository;
  final SettingsRepository settingsRepository;
  final HttpGatewayServer httpGatewayServer;
  final WebhookForwarderService webhookService;
  final BackendSyncService backendSyncService;
  final SseClientService sseClientService;
  final HiveCache? cache;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<SmsService>.value(value: smsService),
        RepositoryProvider<GatewayRepository>.value(value: gatewayRepository),
        RepositoryProvider<SmsRepository>.value(value: smsRepository),
        RepositoryProvider<SettingsRepository>.value(value: settingsRepository),
        RepositoryProvider<HttpGatewayServer>.value(value: httpGatewayServer),
        RepositoryProvider<WebhookForwarderService>.value(value: webhookService),
        RepositoryProvider<BackendSyncService>.value(value: backendSyncService),
        RepositoryProvider<SseClientService>.value(value: sseClientService),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<PermissionCubit>(
            create: (context) => PermissionCubit(
              smsService: context.read<SmsService>(),
            )..checkPermissions(),
          ),
          BlocProvider<DashboardBloc>(
            create: (context) => DashboardBloc(
              gatewayRepository: context.read<GatewayRepository>(),
            )..add(const LoadDashboardEvent()),
          ),
          BlocProvider<TerminalBloc>(
            create: (context) => TerminalBloc(
              gatewayRepository: context.read<GatewayRepository>(),
            )..add(const LoadTerminalLogsEvent()),
          ),
          BlocProvider<SmsBloc>(
            create: (context) => SmsBloc(
              smsRepository: context.read<SmsRepository>(),
            )..add(const LoadSmsListEvent()),
          ),
          BlocProvider<PipelineBloc>(
            create: (context) => PipelineBloc(
              gatewayRepository: context.read<GatewayRepository>(),
            )..add(const LoadPipelineRequestsEvent()),
          ),
          BlocProvider<SettingsBloc>(
            create: (context) => SettingsBloc(
              settingsRepository: context.read<SettingsRepository>(),
            )..add(const LoadSettingsEvent()),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, child) {
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppTheme.systemOverlayStyle,
              child: MaterialApp(
                title: AppConfig.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.dark,
                darkTheme: AppTheme.dark,
                themeMode: ThemeMode.dark,
                home: AppLifecycleHandler(
                  onResumed: () {
                    backendSyncService.sendHeartbeat();
                    if (!sseClientService.isConnected) {
                      sseClientService.connect();
                    }
                  },
                  child: EnrollmentGate(cache: cache, child: const MainScaffold()),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
