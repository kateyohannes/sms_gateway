import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/models/system_settings.dart';
import 'package:sms_mobile_gateway/screens/enrollment/qr_scan_screen.dart';
import 'package:sms_mobile_gateway/services/sync/backend_sync_service.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/app_text_field.dart';

/// Settings card for joining a backend with a one-time enrollment code from the
/// dashboard (Devices → Add device). On success the phone stores its own device
/// token and gateway secret; the shared API key is no longer used for the backend.
class DeviceEnrollmentCard extends StatefulWidget {
  const DeviceEnrollmentCard({super.key, required this.settings, this.onEnrolled});

  final SystemSettings settings;

  /// Called with the backend URL after a successful enrollment.
  final ValueChanged<String>? onEnrolled;

  @override
  State<DeviceEnrollmentCard> createState() => _DeviceEnrollmentCardState();
}

class _DeviceEnrollmentCardState extends State<DeviceEnrollmentCard> {
  late final TextEditingController _urlController;
  final TextEditingController _codeController = TextEditingController();
  bool _busy = false;
  bool _showForm = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: _baseUrl(widget.settings.apiEndpoint));
  }

  @override
  void dispose() {
    _urlController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// The dashboard shows http://host:port; the app stores …/v1. Accept either.
  static String _baseUrl(String endpoint) {
    var u = endpoint.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u.endsWith('/v1') ? u.substring(0, u.length - 3) : u;
  }

  Future<void> _enroll() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final url = '${_baseUrl(_urlController.text)}/v1';
    final result = await context.read<BackendSyncService>().enroll(endpoint: url, code: _codeController.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.ok ? null : result.error;
      if (result.ok) {
        _showForm = false;
        _codeController.clear();
      }
    });
    if (result.ok) {
      widget.onEnrolled?.call(url);
      AppSnackbar.show(context, message: 'Enrolled as ${result.deviceId}', isSuccess: true);
    }
  }

  /// Opens the camera; a scanned dashboard QR fills the URL and code and enrolls at once.
  Future<void> _scan() async {
    final qr = await Navigator.of(context).push<EnrollmentQr>(
      MaterialPageRoute(builder: (_) => const QrScanScreen()),
    );
    if (qr == null || !mounted) return;
    setState(() {
      if (qr.url != null) _urlController.text = _baseUrl(qr.url!);
      _codeController.text = qr.code;
    });
    if (_urlController.text.trim().startsWith('http')) await _enroll();
  }

  Future<void> _forget() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove enrollment?'),
        content: const Text(
          'This phone forgets its device token and stops talking to the backend until it enrolls again with a new code.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<BackendSyncService>().forgetEnrollment();
    if (mounted) setState(() => _showForm = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final g = context.gateway;
    final enrolled = s.isEnrolled;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 18, color: g.primary),
              const SizedBox(width: 8),
              Text(
                'Device enrollment',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: g.primary),
              ),
              const Spacer(),
              _StatusChip(enrolled: enrolled),
            ],
          ),
          const SizedBox(height: 10),
          if (enrolled && !_showForm) ...[
            _Fact(label: 'DEVICE ID', value: s.enrolledDeviceId),
            _Fact(label: 'BACKEND', value: _baseUrl(s.apiEndpoint)),
            _Fact(label: 'ENROLLED', value: _friendlyTime(s.enrolledAt)),
            const SizedBox(height: 6),
            Text(
              'This phone authenticates with its own device token. The API key above is not used for the backend.',
              style: GoogleFonts.inter(fontSize: 12, color: g.outline),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Re-enroll',
                    variant: AppButtonVariant.secondary,
                    height: 38,
                    onPressed: () => setState(() => _showForm = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Remove',
                    variant: AppButtonVariant.danger,
                    height: 38,
                    onPressed: _forget,
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              'In the dashboard open Devices → Add device, then enter the backend URL and the one-time code shown there.',
              style: GoogleFonts.inter(fontSize: 12, color: g.outline),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Scan QR code',
              height: 40,
              icon: const Icon(Icons.qr_code_scanner, size: 16),
              onPressed: _busy ? null : _scan,
            ),
            const SizedBox(height: 12),
            Text('or enter it manually', style: GoogleFonts.inter(fontSize: 12, color: g.outline)),
            const SizedBox(height: 12),
            AppTextField(
              label: 'BACKEND URL',
              controller: _urlController,
              hint: 'http://192.168.1.20:8090',
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'ENROLLMENT CODE',
              controller: _codeController,
              hint: 'K7QM-2XRD-9PWA',
              keyboardType: TextInputType.visiblePassword, // no autocorrect / suggestions
              suffixIcon: IconButton(
                tooltip: 'Paste',
                icon: Icon(Icons.content_paste, size: 18, color: g.outline),
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) _codeController.text = data!.text!.trim();
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: g.errorContainer,
                  borderRadius: AppShapes.radius4,
                  border: Border.all(color: g.errorBorder),
                ),
                child: Text(_error!, style: GoogleFonts.jetBrainsMono(fontSize: 12, color: g.statusError)),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                if (enrolled)
                  Expanded(
                    child: AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      height: 40,
                      onPressed: _busy ? null : () => setState(() => _showForm = false),
                    ),
                  ),
                if (enrolled) const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: 'Enroll this phone',
                    height: 40,
                    isLoading: _busy,
                    icon: const Icon(Icons.link, size: 16),
                    onPressed: _busy ? null : _enroll,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _friendlyTime(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.enrolled});
  final bool enrolled;

  @override
  Widget build(BuildContext context) {
    final g = context.gateway;
    final color = enrolled ? g.statusSuccess : g.statusWarning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppShapes.radius4,
      ),
      child: Text(
        enrolled ? 'ENROLLED' : 'NOT ENROLLED',
        style: GoogleFonts.jetBrainsMono(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: color),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final g = context.gateway;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: GoogleFonts.jetBrainsMono(fontSize: 11, color: g.outline, letterSpacing: 0.5)),
          ),
          Expanded(
            child: SelectableText(value, style: GoogleFonts.jetBrainsMono(fontSize: 12, color: g.primary)),
          ),
        ],
      ),
    );
  }
}
