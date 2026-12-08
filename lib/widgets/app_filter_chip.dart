import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class AppFilterChip<T> extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.value,
    required this.selectedValue,
    required this.onSelected,
    this.badgeCount,
    this.isUppercase = true,
  });

  final String label;
  final T value;
  final T selectedValue;
  final ValueChanged<T> onSelected;
  final int? badgeCount;
  final bool isUppercase;

  @override
  Widget build(BuildContext context) {
    final isSelected = value == selectedValue;

    return InkWell(
      onTap: () => onSelected(value),
      borderRadius: AppShapes.radius4,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? context.gateway.surfaceContainerHighest
              : context.gateway.surfaceContainerLowest,
          borderRadius: AppShapes.radius4,
          border: Border.all(
            color: isSelected
                ? context.gateway.outlineVariant
                : context.gateway.border,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isUppercase ? label.toUpperCase() : label,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.5,
                color: isSelected
                    ? context.gateway.primary
                    : context.gateway.onSurfaceVariant,
              ),
            ),
            if (badgeCount != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? context.gateway.outlineVariant
                      : context.gateway.surfaceContainerLow,
                  borderRadius: AppShapes.radius2,
                ),
                child: Text(
                  '$badgeCount',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? context.gateway.primary
                        : context.gateway.outline,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
