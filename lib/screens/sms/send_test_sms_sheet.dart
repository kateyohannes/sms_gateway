import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_bloc.dart';
import 'package:sms_mobile_gateway/bloc/pipeline/pipeline_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_state.dart';
import 'package:sms_mobile_gateway/core/utils/input_validators.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';
import 'package:sms_mobile_gateway/repositories/sms_repository.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_button.dart';
import 'package:sms_mobile_gateway/widgets/app_text_field.dart';

class SendTestSmsSheet extends StatefulWidget {
  const SendTestSmsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SendTestSmsSheet(),
    );
  }

  @override
  State<SendTestSmsSheet> createState() => _SendTestSmsSheetState();
}

class _SendTestSmsSheetState extends State<SendTestSmsSheet> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController(text: '+251911482421');
  final _bodyController = TextEditingController(
    text: 'Your verification code is 482910.',
  );
  int _selectedSim = 1;
  final String _selectedPriority = 'high';
  List<SmsSubscriptionInfo> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    _loadDetectedSims();
  }

  Future<void> _loadDetectedSims() async {
    try {
      final subs = await context.read<SmsRepository>().getActiveSubscriptions();
      if (mounted && subs.isNotEmpty) {
        setState(() {
          _subscriptions = subs;
          _selectedSim = subs.first.slotIndex + 1;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _send() {
    if (_formKey.currentState?.validate() ?? false) {
      final phone = _phoneController.text.trim();
      final body = _bodyController.text.trim();

      String simName = 'SIM $_selectedSim';
      if (_subscriptions.isNotEmpty) {
        final match = _subscriptions.firstWhere(
          (s) => s.slotIndex == (_selectedSim - 1),
          orElse: () => _subscriptions.first,
        );
        simName = 'SIM ${match.slotIndex + 1} - ${match.carrierName}';
      }

      // Dispatch to SmsBloc
      context.read<SmsBloc>().add(
            SendSmsSubmittedEvent(
              recipient: phone,
              body: body,
              simSlot: _selectedSim,
              priority: _selectedPriority,
            ),
          );

      // Also trigger PipelineBloc trace
      context.read<PipelineBloc>().add(
            TriggerTestPipelineRequestEvent(
              recipient: phone,
              message: body,
              sim: simName,
            ),
          );

      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: context.gateway.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppShapes.r8)),
        border: Border.all(color: context.gateway.border, width: 1.0),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: context.gateway.outlineVariant,
                    borderRadius: AppShapes.radius2,
                  ),
                ),
              ),

              // Title & Close Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Send Test SMS',
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: context.gateway.primary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Recipient Phone Number
              AppTextField(
                label: 'Recipient Phone',
                hint: '+251 911 000 000',
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: InputValidators.validatePhoneNumber,
              ),
              const SizedBox(height: 14),

              // SIM Slot Selection
              Text(
                'ROUTING SIM SLOT',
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
                  child: DropdownButton<int>(
                    value: _selectedSim,
                    dropdownColor: context.gateway.surfaceContainerHigh,
                    isExpanded: true,
                    icon: Icon(Icons.keyboard_arrow_down, color: context.gateway.outline),
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 13,
                      color: context.gateway.primary,
                    ),
                    items: _subscriptions.isNotEmpty
                        ? _subscriptions.map((sub) {
                            return DropdownMenuItem<int>(
                              value: sub.slotIndex + 1,
                              child: Text(
                                'SIM ${sub.slotIndex + 1} - ${sub.carrierName}',
                              ),
                            );
                          }).toList()
                        : const [
                            DropdownMenuItem(
                              value: 1,
                              child: Text('SIM 1 - Cellular (Default)'),
                            ),
                          ],
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedSim = val);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Message Body
              AppTextField(
                label: 'Message Body',
                hint: 'Type SMS payload...',
                controller: _bodyController,
                maxLines: 3,
                isMonospace: false,
                validator: InputValidators.validateSmsBody,
              ),
              const SizedBox(height: 6),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _bodyController,
                builder: (context, value, _) {
                  final len = value.text.length;
                  final segments = (len / 160).ceil().clamp(1, 10);
                  return Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$len / 160 ($segments segment${segments > 1 ? "s" : ""})',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        color: context.gateway.outline,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),

              // Action Buttons
              BlocBuilder<SmsBloc, SmsState>(
                builder: (context, state) {
                  return AppButton(
                    label: 'DISPATCH TEST PAYLOAD',
                    icon: const Icon(Icons.send_rounded, size: 16),
                    isLoading: state.isSending,
                    onPressed: _send,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
