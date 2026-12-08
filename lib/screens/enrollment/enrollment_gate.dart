import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/repositories/settings_repository.dart';
import 'package:sms_mobile_gateway/screens/settings/device_enrollment_card.dart';
import 'package:sms_mobile_gateway/services/cache/hive_cache.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/app_typography.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';

/// Shows [child] only while this phone is tokenized (enrolled with the backend).
/// Until then every launch opens the enrollment screen. The flag is persisted in
/// Hive so the decision is instant on the next launch, and on open the backend
/// is asked (at most hourly) whether the token is still valid; a revoked token
/// sends the phone back to enrollment.
class EnrollmentGate extends StatefulWidget {
  const EnrollmentGate({super.key, required this.child, this.cache});

  final Widget child;
  final HiveCache? cache;

  @override
  State<EnrollmentGate> createState() => _EnrollmentGateState();
}

class _EnrollmentGateState extends State<EnrollmentGate> {
  SystemSettings? _settings;
  late bool _tokenized = widget.cache?.isTokenized ?? false;
  bool _verifying = false;
  StreamSubscription<SystemSettings>? _sub;

  @override
  void initState() {
    super.initState();
    final repo = context.read<SettingsRepository>();
    _sub = repo.watchSettings().listen(_apply);
    repo.getSettings().then(_apply);
  }

  void _apply(SystemSettings s) {
    if (!mounted) return;
    setState(() {
      _settings = s;
      _tokenized = s.isEnrolled;
    });
    final cache = widget.cache;
    if (cache != null && cache.isTokenized != s.isEnrolled) {
      s.isEnrolled ? cache.markTokenized(verified: false) : cache.markNotTokenized();
    }
    if (s.isEnrolled && !_verifying) {
      _verifying = true;
      // A rejected token clears the enrollment, which arrives back here via watchSettings.
      context.read<BackendSyncService>().verifyEnrollment().whenComplete(() => _verifying = false);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_tokenized) return widget.child;
    final settings = _settings;
    if (settings == null) return const Scaffold(body: LoadingView(message: 'CHECKING DEVICE ENROLLMENT...'));
    return EnrollmentScreen(settings: settings);
  }
}

/// Full-screen enrollment shown until the phone holds a device token.
class EnrollmentScreen extends StatelessWidget {
  const EnrollmentScreen({super.key, required this.settings});

  final SystemSettings settings;

  @override
  Widget build(BuildContext context) {
    final g = context.gateway;
    return Scaffold(
      appBar: const AppHeader(title: 'SMS_GATEWAY', showStatus: false),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          Text('Enroll this device', style: AppTypography.headlineMd(context)),
          const SizedBox(height: 6),
          Text(
            'This phone is not tokenized yet. Create a one-time code in the dashboard '
            '(Add device → enrollment code), then enter the backend URL and code below.',
            style: AppTypography.bodyMd(context, color: g.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          DeviceEnrollmentCard(settings: settings),
        ],
      ),
    );
  }
}
