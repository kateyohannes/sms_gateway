import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.gateway.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: context.gateway.border,
            width: 1.0,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(
                context,
                index: 0,
                label: 'Dashboard',
                icon: Icons.grid_view_rounded,
              ),
              _buildNavItem(
                context,
                index: 1,
                label: 'Terminal',
                icon: Icons.terminal_rounded,
              ),
              _buildNavItem(
                context,
                index: 2,
                label: 'SMS',
                icon: Icons.chat_bubble_outline_rounded,
              ),
              _buildNavItem(
                context,
                index: 3,
                label: 'Settings',
                icon: Icons.settings_outlined,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context, {
    required int index,
    required String label,
    required IconData icon,
  }) {
    final isSelected = currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        borderRadius: AppShapes.radius4,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF353D47) // Matching reference highlight box
                : Colors.transparent,
            borderRadius: AppShapes.radius4,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected
                    ? context.gateway.primary
                    : context.gateway.outline,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected
                      ? context.gateway.primary
                      : context.gateway.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
