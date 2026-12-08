import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    this.title = 'SMS_GATEWAY',
    this.showStatus = true,
    this.statusText = 'ONLINE',
    this.isLive = false,
    this.actions,
    this.showBack = false,
    this.onBack,
  });

  final String title;
  final bool showStatus;
  final String statusText;
  final bool isLive;
  final List<Widget>? actions;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(56.0);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.gateway.background,
        border: Border(
          bottom: BorderSide(
            color: context.gateway.border,
            width: 1.0,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showBack)
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  tooltip: 'Back',
                )
              else
                Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: context.gateway.surfaceContainerHigh,
                    borderRadius: AppShapes.radius4,
                    border: Border.all(
                      color: context.gateway.outlineVariant,
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.terminal_rounded,
                      size: 18,
                      color: context.gateway.primary,
                    ),
                  ),
                ),
              Text(
                title,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: context.gateway.primary,
                ),
              ),
              const Spacer(),
              ...?actions,
              if (showStatus && actions == null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isLive
                        ? const Color(0x1A4ADE80)
                        : Colors.transparent,
                    borderRadius: AppShapes.radius4,
                    border: isLive
                        ? Border.all(
                            color: const Color(0xFF4ADE80).withValues(alpha: 0.3),
                            width: 1,
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusPip(
                        color: const Color(0xFF4ADE80),
                        size: 7,
                        isAnimated: isLive,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusText,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: const Color(0xFF4ADE80),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
