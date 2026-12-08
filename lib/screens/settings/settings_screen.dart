import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/permission/permission_cubit.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_bloc.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_event.dart';
import 'package:sms_mobile_gateway/bloc/settings/settings_state.dart';
import 'package:sms_mobile_gateway/models/sim_slot.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/repositories/gateway_repository.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/screens/hardware/hardware_status_screen.dart';
import 'package:sms_mobile_gateway/screens/settings/device_enrollment_card.dart';
import 'package:sms_mobile_gateway/screens/webhook/webhook_tester_screen.dart';
import 'package:sms_mobile_gateway/services/server/http_gateway_server.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/utils/export_helper.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/app_text_field.dart';
import 'package:sms_mobile_gateway/widgets/error_state.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _endpointController;
  late TextEditingController _apiKeyController;
  late TextEditingController _retentionController;
  late TextEditingController _maxEntriesController;
  late TextEditingController _serverPortController;
  late TextEditingController _serverHostController;
  String _selectedAuthMethod = 'Bearer Token';
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _endpointController = TextEditingController();
    _apiKeyController = TextEditingController();
    _retentionController = TextEditingController();
    _maxEntriesController = TextEditingController();
    _serverPortController = TextEditingController();
    _serverHostController = TextEditingController();
  }

  @override
  void dispose() {
    _endpointController.dispose();
    _apiKeyController.dispose();
    _retentionController.dispose();
    _maxEntriesController.dispose();
    _serverPortController.dispose();
    _serverHostController.dispose();
    super.dispose();
  }

  void _syncControllers(SettingsState state) {
    if (state.settings != null && !_initialized) {
      _endpointController.text = state.settings!.apiEndpoint;
      _apiKeyController.text = state.settings!.apiKey;
      _retentionController.text = '${state.settings!.retentionDays}';
      _maxEntriesController.text = '${state.settings!.maxLogEntries}';
      _serverPortController.text = '${state.settings!.serverPort}';
      _serverHostController.text = state.settings!.serverHost;
      _selectedAuthMethod = state.settings!.authMethod;
      _initialized = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(
        title: 'SMS_GATEWAY',
        statusText: 'ONLINE',
        isLive: true,
      ),
      body: BlocConsumer<SettingsBloc, SettingsState>(
        listener: (context, state) {
          if (state.feedbackMessage != null) {
            AppSnackbar.show(context, message: state.feedbackMessage!, isSuccess: true);
          }
          if (state.errorMessage != null) {
            AppSnackbar.show(context, message: state.errorMessage!, isError: true);
          }
        },
        builder: (context, state) {
          if (state.status == SettingsStatus.loading && state.settings == null) {
            return const LoadingView(message: 'FETCHING SYSTEM CONFIGURATION...');
          }

          if (state.status == SettingsStatus.failure && state.settings == null) {
            return ErrorState(
              message: state.errorMessage ?? 'Failed to load settings',
              onRetry: () => context.read<SettingsBloc>().add(const LoadSettingsEvent()),
            );
          }

          _syncControllers(state);
          final settings = state.settings;
          if (settings == null) return const LoadingView();

          return ListView(
            padding: AppSpacing.screenPadding,
            children: [
              // Title & Subtitle
              Text(
                'System Settings',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: context.gateway.primary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Configure gateway parameters, API endpoints, and system behaviors.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: context.gateway.outline,
                ),
              ),
              const SizedBox(height: 16),

              // Card 1: Gateway Status
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.router_outlined,
                          size: 18,
                          color: context.gateway.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Gateway Status',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.gateway.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Gateway Enabled',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: context.gateway.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Master toggle for SMS processing.',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: context.gateway.outline,
                              ),
                            ),
                          ],
                        ),
                        Checkbox(
                          value: settings.gatewayEnabled,
                          activeColor: const Color(0xFF3B82F6),
                          checkColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: AppShapes.radius2),
                          side: BorderSide(color: context.gateway.outline, width: 1.2),
                          onChanged: (val) {
                            if (val != null) {
                              context.read<SettingsBloc>().add(ToggleGatewayMasterEvent(val));
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card: Device enrollment (one-time code from the dashboard)
              DeviceEnrollmentCard(
                settings: settings,
                onEnrolled: (url) => _endpointController.text = url,
              ),
              const SizedBox(height: 14),

              // Card 2: API Configuration
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.widgets_outlined,
                          size: 18,
                          color: context.gateway.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'API Configuration',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.gateway.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      label: 'API ENDPOINT',
                      controller: _endpointController,
                      hint: 'https://api.gateway.internal/v1',
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'API KEY',
                      controller: _apiKeyController,
                      isPassword: true,
                      hint: 'sk_live_...',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'AUTHENTICATION METHOD',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: context.gateway.outline,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: context.gateway.surfaceContainerLowest,
                        borderRadius: AppShapes.radius4,
                        border: Border.all(color: context.gateway.border, width: 1.0),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedAuthMethod,
                          dropdownColor: context.gateway.surfaceContainerHigh,
                          isExpanded: true,
                          icon: Icon(Icons.keyboard_arrow_down, color: context.gateway.outline),
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 13,
                            color: context.gateway.primary,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'Bearer Token',
                              child: Text('Bearer Token'),
                            ),
                            DropdownMenuItem(
                              value: 'API Key Header',
                              child: Text('API Key Header (X-API-Key)'),
                            ),
                            DropdownMenuItem(
                              value: 'Basic Auth',
                              child: Text('Basic Authentication'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedAuthMethod = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.speed_rounded, size: 15),
                            label: const Text('Test Webhook Endpoint'),
                            onPressed: () {
                              final webhookService = context.read<WebhookForwarderService>();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => WebhookTesterScreen(
                                    webhookService: webhookService,
                                    initialUrl: _endpointController.text.trim(),
                                    initialApiKey: _apiKeyController.text.trim(),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card: Local Embedded HTTP REST Server
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Builder(
                  builder: (context) {
                    final httpServer = context.read<HttpGatewayServer>();
                    return StreamBuilder<bool>(
                      stream: httpServer.statusStream,
                      initialData: httpServer.isRunning,
                      builder: (context, snapshot) {
                        final isRunning = snapshot.data ?? httpServer.isRunning;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.cloud_upload_outlined,
                                        size: 18,
                                        color: context.gateway.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Embedded HTTP REST Server',
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.inter(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: context.gateway.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                AppBadge(
                                  label: isRunning ? 'LISTENING' : 'OFFLINE',
                                  variant: isRunning ? BadgeVariant.online : BadgeVariant.inactive,
                                  showPip: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Allows local applications and backend servers to POST SMS requests directly to this device over LAN/Wi-Fi.',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: context.gateway.outline,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: AppTextField(
                                    label: 'BIND IP / HOST',
                                    controller: _serverHostController,
                                    hint: '0.0.0.0 (Any) or 127.0.0.1',
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 2,
                                  child: AppTextField(
                                    label: 'REST PORT',
                                    controller: _serverPortController,
                                    keyboardType: TextInputType.number,
                                    hint: '8080',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: context.gateway.surfaceContainerLowest,
                                borderRadius: AppShapes.radius2,
                                border: Border.all(color: context.gateway.border, width: 0.8),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'ACTIVE ENDPOINT:',
                                          style: GoogleFonts.jetBrainsMono(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            color: context.gateway.outline,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          httpServer.serverUrl,
                                          style: GoogleFonts.jetBrainsMono(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF60A5FA),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.copy_rounded, size: 16),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    tooltip: 'Copy URL',
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: httpServer.serverUrl));
                                      AppSnackbar.show(context, message: 'Server URL copied to clipboard', isSuccess: true);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Server Active (Port ${httpServer.port})',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: context.gateway.primary,
                                  ),
                                ),
                                Switch(
                                  value: isRunning,
                                  activeThumbColor: const Color(0xFF60A5FA),
                                  onChanged: (val) {
                                    final p = int.tryParse(_serverPortController.text.trim()) ?? 8080;
                                    final h = _serverHostController.text.trim();
                                    if (val) {
                                      httpServer.start(port: p, host: h.isEmpty ? '0.0.0.0' : h);
                                    } else {
                                      httpServer.stop();
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                                label: const Text('APPLY & RESTART REST SERVER'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                                onPressed: () async {
                                  final p = int.tryParse(_serverPortController.text.trim());
                                  if (p == null || p < 1024 || p > 65535) {
                                    AppSnackbar.show(context, message: 'Invalid port number (use 1024 - 65535)', isError: true);
                                    return;
                                  }
                                  final h = _serverHostController.text.trim();
                                  final validHost = h.isEmpty ? '0.0.0.0' : h;

                                  final settingsBloc = context.read<SettingsBloc>();
                                  final syncService = context.read<BackendSyncService>();

                                  await httpServer.restart(port: p, host: validHost);

                                  // Update settings and re-register device with backend
                                  if (state.settings != null) {
                                    final updated = state.settings!.copyWith(
                                      serverPort: p,
                                      serverHost: validHost,
                                    );
                                    settingsBloc.add(SaveSettingsEvent(updated));
                                  }

                                  try {
                                    await syncService.registerDevice();
                                  } catch (_) {}

                                  if (context.mounted) {
                                    AppSnackbar.show(context, message: 'REST Server restarted on ${httpServer.serverUrl}', isSuccess: true);
                                  }
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Card 2.5: Android SMS Permissions & Telephony Bridge
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: BlocBuilder<PermissionCubit, PermissionState>(
                  builder: (context, permState) {
                    final report = permState.report;
                    final isGranted = report?.allGranted ?? false;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.security_rounded,
                                    size: 18,
                                    color: context.gateway.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Telephony & Permissions',
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: context.gateway.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppBadge(
                              label: isGranted ? 'ACTIVE' : 'ACTION NEEDED',
                              variant: isGranted ? BadgeVariant.online : BadgeVariant.warning,
                              showPip: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildPermissionItem(
                          context,
                          permission: 'SEND_SMS',
                          description: 'Transmit outbound cellular SMS',
                          state: report?.sendSms ?? SmsPermissionState.unknown,
                        ),
                        const Divider(height: 14),
                        _buildPermissionItem(
                          context,
                          permission: 'RECEIVE_SMS',
                          description: 'Intercept incoming SMS broadcasts',
                          state: report?.receiveSms ?? SmsPermissionState.unknown,
                        ),
                        const Divider(height: 14),
                        _buildPermissionItem(
                          context,
                          permission: 'READ_PHONE_STATE',
                          description: 'Identify active SIM subscriptions',
                          state: report?.readPhoneState ?? SmsPermissionState.unknown,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.settings_outlined, size: 14),
                                label: const Text('App Settings'),
                                onPressed: () {
                                  context.read<PermissionCubit>().openAppSettings();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.refresh_rounded, size: 14),
                                label: const Text('Grant / Verify'),
                                onPressed: () {
                                  context.read<PermissionCubit>().requestPermissions();
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Card 3: Hardware & SIM
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.sim_card_outlined,
                              size: 18,
                              color: context.gateway.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Hardware & SIM',
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.gateway.primary,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const HardwareStatusScreen(),
                              ),
                            );
                          },
                          child: Text(
                            'Diagnostics >',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF60A5FA),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final slot in settings.simSlots) ...[
                      _buildSimSlotRow(context, slot),
                      if (slot != settings.simSlots.last) const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card 4: Logs & Data Management
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.sync_rounded,
                          size: 18,
                          color: context.gateway.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Logs & Data Management',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.gateway.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            label: 'RETENTION (DAYS)',
                            controller: _retentionController,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppTextField(
                            label: 'MAX LOG ENTRIES',
                            controller: _maxEntriesController,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Verbose / Debug Logging',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: context.gateway.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Increases disk I/O significantly.',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: context.gateway.outline,
                              ),
                            ),
                          ],
                        ),
                        Switch(
                          value: settings.verboseLogging,
                          activeThumbColor: const Color(0xFF60A5FA),
                          onChanged: (val) {
                            final updated = settings.copyWith(verboseLogging: val);
                            context.read<SettingsBloc>().add(SaveSettingsEvent(updated));
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Card 5: System Alerts
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_none_rounded,
                          size: 18,
                          color: context.gateway.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'System Alerts',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.gateway.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildAlertCheckbox(
                      context,
                      title: 'Gateway Offline',
                      subtitle: 'Alert when device loses connectivity.',
                      value: settings.alertGatewayOffline,
                      onChanged: (val) {
                        context.read<SettingsBloc>().add(
                              UpdateAlertsEvent(
                                alertGatewayOffline: val,
                                alertDeliveryFailed: settings.alertDeliveryFailed,
                                alertApiFailed: settings.alertApiFailed,
                              ),
                            );
                      },
                    ),
                    const Divider(height: 16),
                    _buildAlertCheckbox(
                      context,
                      title: 'SMS Delivery Failed',
                      subtitle: 'Network-level rejection.',
                      value: settings.alertDeliveryFailed,
                      onChanged: (val) {
                        context.read<SettingsBloc>().add(
                              UpdateAlertsEvent(
                                alertGatewayOffline: settings.alertGatewayOffline,
                                alertDeliveryFailed: val,
                                alertApiFailed: settings.alertApiFailed,
                              ),
                            );
                      },
                    ),
                    const Divider(height: 16),
                    _buildAlertCheckbox(
                      context,
                      title: 'API Request Failed',
                      subtitle: 'Webhook/Callback errors.',
                      value: settings.alertApiFailed,
                      onChanged: (val) {
                        context.read<SettingsBloc>().add(
                              UpdateAlertsEvent(
                                alertGatewayOffline: settings.alertGatewayOffline,
                                alertDeliveryFailed: settings.alertDeliveryFailed,
                                alertApiFailed: val,
                              ),
                            );
                      },
                    ),
                  ],
                ),
              ),
              // Card 6: Data Export & Reports
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.file_download_outlined,
                          size: 18,
                          color: context.gateway.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Data Export & Reports',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.gateway.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.table_chart_outlined, size: 15),
                            label: const Text('Export SMS (CSV)'),
                            onPressed: () async {
                              final smsRepo = context.read<SmsRepository>();
                              final msgs = await smsRepo.getMessages();
                              final csv = ExportHelper.exportSmsToCsv(msgs);
                              await ExportHelper.copyToClipboard(csv);
                              if (context.mounted) {
                                AppSnackbar.show(
                                  context,
                                  message: 'Exported ${msgs.length} SMS records as CSV to clipboard',
                                  isSuccess: true,
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.data_object_rounded, size: 15),
                            label: const Text('Export SMS (JSON)'),
                            onPressed: () async {
                              final smsRepo = context.read<SmsRepository>();
                              final msgs = await smsRepo.getMessages();
                              final jsonStr = ExportHelper.exportSmsToJson(msgs);
                              await ExportHelper.copyToClipboard(jsonStr);
                              if (context.mounted) {
                                AppSnackbar.show(
                                  context,
                                  message: 'Exported ${msgs.length} SMS records as JSON to clipboard',
                                  isSuccess: true,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.terminal_rounded, size: 15),
                            label: const Text('Export Terminal Logs (TXT)'),
                            onPressed: () async {
                              final gatewayRepo = context.read<GatewayRepository>();
                              final logs = await gatewayRepo.getLogs();
                              final txt = ExportHelper.exportLogsToText(logs);
                              await ExportHelper.copyToClipboard(txt);
                              if (context.mounted) {
                                AppSnackbar.show(
                                  context,
                                  message: 'Exported ${logs.length} log lines to clipboard',
                                  isSuccess: true,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Save Settings Button
              AppButton(
                label: 'APPLY CONFIGURATION',
                icon: const Icon(Icons.save_outlined, size: 16),
                isLoading: state.isSaving,
                onPressed: () async {
                  final ret = int.tryParse(_retentionController.text) ?? 30;
                  final maxE = int.tryParse(_maxEntriesController.text) ?? 5000;
                  final serverPort = int.tryParse(_serverPortController.text.trim()) ?? 8080;
                  final serverHost = _serverHostController.text.trim();
                  final validHost = serverHost.isEmpty ? '0.0.0.0' : serverHost;

                  final updated = settings.copyWith(
                    apiEndpoint: _endpointController.text.trim(),
                    apiKey: _apiKeyController.text.trim(),
                    authMethod: _selectedAuthMethod,
                    retentionDays: ret,
                    maxLogEntries: maxE,
                    serverPort: serverPort,
                    serverHost: validHost,
                  );

                  final settingsBloc = context.read<SettingsBloc>();
                  final httpServer = context.read<HttpGatewayServer>();
                  final syncService = context.read<BackendSyncService>();

                  settingsBloc.add(SaveSettingsEvent(updated));

                  if (httpServer.port != serverPort || httpServer.host != validHost) {
                    await httpServer.restart(port: serverPort, host: validHost);
                  }

                  try {
                    await syncService.registerDevice();
                  } catch (_) {}
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSimSlotRow(BuildContext context, SimSlot slot) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.gateway.surfaceContainerLowest,
        borderRadius: AppShapes.radius4,
        border: Border.all(color: context.gateway.border, width: 1),
      ),
      child: Row(
        children: [
          Icon(
            Icons.sim_card_outlined,
            size: 20,
            color: slot.isActive ? context.gateway.primary : context.gateway.outline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slot.name,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.gateway.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  slot.carrier,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    color: context.gateway.outline,
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () {
              context.read<SettingsBloc>().add(
                    ToggleSimSlotEvent(
                      slotNumber: slot.slotNumber,
                      isActive: !slot.isActive,
                    ),
                  );
            },
            child: AppBadge(
              label: slot.statusLabel,
              variant: slot.isActive ? BadgeVariant.online : BadgeVariant.failed,
              showPip: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCheckbox(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.gateway.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  color: context.gateway.outline,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Checkbox(
          value: value,
          activeColor: const Color(0xFF3B82F6),
          checkColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: AppShapes.radius2),
          side: BorderSide(color: context.gateway.outline, width: 1.2),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _buildPermissionItem(
    BuildContext context, {
    required String permission,
    required String description,
    required SmsPermissionState state,
  }) {
    Color badgeColor;
    String label;
    BadgeVariant variant;

    switch (state) {
      case SmsPermissionState.granted:
        badgeColor = const Color(0xFF4ADE80);
        label = 'GRANTED';
        variant = BadgeVariant.online;
        break;
      case SmsPermissionState.permanentlyDenied:
        badgeColor = context.gateway.statusError;
        label = 'PERM DENIED';
        variant = BadgeVariant.failed;
        break;
      case SmsPermissionState.denied:
        badgeColor = context.gateway.statusWarning;
        label = 'DENIED';
        variant = BadgeVariant.warning;
        break;
      case SmsPermissionState.restricted:
        badgeColor = context.gateway.outline;
        label = 'RESTRICTED';
        variant = BadgeVariant.tag;
        break;
      case SmsPermissionState.unknown:
        badgeColor = context.gateway.outline;
        label = 'UNKNOWN';
        variant = BadgeVariant.tag;
        break;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                permission,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.gateway.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: context.gateway.outline,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppBadge(
          label: label,
          variant: variant,
          showPip: true,
          customTextColor: badgeColor,
        ),
      ],
    );
  }
}

