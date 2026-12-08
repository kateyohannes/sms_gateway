import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_typography.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.label,
    this.hint,
    this.initialValue,
    this.controller,
    this.onChanged,
    this.isMonospace = true,
    this.isPassword = false,
    this.keyboardType,
    this.maxLines = 1,
    this.readOnly = false,
    this.suffixIcon,
    this.prefixIcon,
    this.validator,
  });

  final String? label;
  final String? hint;
  final String? initialValue;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final bool isMonospace;
  final bool isPassword;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool readOnly;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final String? Function(String?)? validator;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscure;

  @override
  void initState() {
    super.initState();
    _obscure = widget.isPassword;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!.toUpperCase(),
            style: AppTypography.monoLabel(context).copyWith(
              color: context.gateway.outline,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextFormField(
          controller: widget.controller,
          initialValue: widget.initialValue,
          onChanged: widget.onChanged,
          obscureText: _obscure,
          keyboardType: widget.keyboardType,
          maxLines: widget.isPassword ? 1 : widget.maxLines,
          readOnly: widget.readOnly,
          validator: widget.validator,
          style: widget.isMonospace
              ? GoogleFonts.jetBrainsMono(
                  fontSize: 13,
                  color: context.gateway.primary,
                  fontWeight: FontWeight.w400,
                )
              : GoogleFonts.inter(
                  fontSize: 14,
                  color: context.gateway.primary,
                  fontWeight: FontWeight.w400,
                ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: widget.isMonospace
                ? GoogleFonts.jetBrainsMono(
                    fontSize: 13,
                    color: context.gateway.outlineVariant,
                  )
                : GoogleFonts.inter(
                    fontSize: 13,
                    color: context.gateway.outlineVariant,
                  ),
            filled: true,
            fillColor: context.gateway.surfaceContainerLowest,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            prefixIcon: widget.prefixIcon,
            suffixIcon: widget.isPassword
                ? IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                      color: context.gateway.outline,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : widget.suffixIcon,
            enabledBorder: OutlineInputBorder(
              borderRadius: AppShapes.radius4,
              borderSide: BorderSide(color: context.gateway.border, width: 1.0),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: AppShapes.radius4,
              borderSide: BorderSide(
                color: context.gateway.statusInfo,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: AppShapes.radius4,
              borderSide: BorderSide(
                color: context.gateway.statusError,
                width: 1.0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
