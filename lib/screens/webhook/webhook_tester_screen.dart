import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/services/webhook/webhook_forwarder_service.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_card.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/app_text_field.dart';

class WebhookTesterScreen extends StatefulWidget {
  const WebhookTesterScreen({
    super.key,
    required this.webhookService,
    this.initialUrl = '',
    this.initialApiKey = '',
  });

  final WebhookForwarderService webhookService;
  final String initialUrl;
  final String initialApiKey;

  @override
  State<WebhookTesterScreen> createState() => _WebhookTesterScreenState();
}

class _WebhookTesterScreenState extends State<WebhookTesterScreen> {
  late TextEditingController _urlController;
  late TextEditingController _apiKeyController;

  bool _isTesting = false;
  Map<String, dynamic>? _lastResult;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialUrl);
    _apiKeyController = TextEditingController(text: widget.initialApiKey);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _testEndpoint() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      AppSnackbar.show(context, message: 'Please provide a valid HTTP/HTTPS URL', isError: true);
      return;
    }

    setState(() {
      _isTesting = true;
      _lastResult = null;
    });

    final res = await widget.webhookService.testWebhookEndpoint(
      url: url,
      apiKey: _apiKeyController.text.trim(),
    );

    if (mounted) {
      setState(() {
        _isTesting = false;
        _lastResult = res;
      });

      if (res['success'] == true) {
        AppSnackbar.show(
          context,
          message: 'Webhook probe successful (${res["statusCode"]} OK in ${res["latencyMs"]}ms)',
          isSuccess: true,
        );
      } else {
        AppSnackbar.show(
          context,
          message: 'Webhook probe failed: ${res["error"] ?? "HTTP ${res['statusCode']}"}',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _lastResult;

    return Scaffold(
      appBar: const AppHeader(
        title: 'SMS_GATEWAY',
        statusText: 'ONLINE',
        showBack: true,
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          Text(
            'Webhook Endpoint Tester',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: context.gateway.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Send real HTTP ping requests to verify server responsiveness & JSON ingestion.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: context.gateway.outline,
            ),
          ),
          const SizedBox(height: 16),

          // Config Card
          AppCard(
            title: 'ENDPOINT PARAMETERS',
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                AppTextField(
                  label: 'TARGET WEBHOOK URL',
                  controller: _urlController,
                  hint: 'https://api.yourdomain.com/webhooks/sms',
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'BEARER TOKEN / API KEY (OPTIONAL)',
                  controller: _apiKeyController,
                  hint: 'sk_live_...',
                  isPassword: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          AppButton(
            label: _isTesting ? 'TRANSMITTING PROBE...' : 'SEND TEST WEBHOOK PING',
            icon: const Icon(Icons.send_rounded, size: 16),
            isLoading: _isTesting,
            onPressed: _testEndpoint,
          ),
          const SizedBox(height: 16),

          // Result Card (if any)
          if (result != null) ...[
            AppCard(
              title: 'PROBE RESPONSE',
              padding: const EdgeInsets.all(16),
              borderColor: result['success'] == true ? context.gateway.border : context.gateway.errorBorder,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'HTTP Status',
                        style: GoogleFonts.inter(fontSize: 13, color: context.gateway.outline),
                      ),
                      AppBadge(
                        label: result['success'] == true
                            ? '${result["statusCode"]} OK'
                            : (result['statusCode'] != 0 ? 'HTTP ${result["statusCode"]}' : 'NETWORK ERROR'),
                        variant: result['success'] == true ? BadgeVariant.online : BadgeVariant.critical,
                        showPip: true,
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Roundtrip Latency',
                        style: GoogleFonts.inter(fontSize: 13, color: context.gateway.outline),
                      ),
                      Text(
                        '${result["latencyMs"]} ms',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.gateway.primary,
                        ),
                      ),
                    ],
                  ),
                  if (result['responseBody'] != null) ...[
                    const Divider(height: 18),
                    Text(
                      'RESPONSE PAYLOAD',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: context.gateway.outline,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.gateway.surfaceContainerLowest,
                        borderRadius: AppShapes.radius2,
                        border: Border.all(color: context.gateway.border, width: 0.8),
                      ),
                      child: Text(
                        result['responseBody'],
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          color: context.gateway.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (result['error'] != null) ...[
                    const Divider(height: 18),
                    Text(
                      'ERROR DETAILS',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: context.gateway.statusError,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      result['error'],
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        color: context.gateway.statusError,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
