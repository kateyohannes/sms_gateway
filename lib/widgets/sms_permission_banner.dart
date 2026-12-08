import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/permission/permission_cubit.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';

class SmsPermissionBanner extends StatelessWidget {
  const SmsPermissionBanner({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PermissionCubit, PermissionState>(
      builder: (context, state) {
        final report = state.report;
        if (report == null) return const SizedBox.shrink();

        if (report.allGranted) {
          if (compact) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0x1A4ADE80),
              borderRadius: AppShapes.radius4,
              border: Border.all(
                color: const Color(0xFF4ADE80).withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF4ADE80)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Native SMS Subsystem: Active & Permitted',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF4ADE80),
                    ),
                  ),
                ),
                const AppBadge(
                  label: 'GRANTED',
                  variant: BadgeVariant.online,
                ),
              ],
            ),
          );
        }

        // Needs permissions
        final isPermanentlyDenied = report.hasPermanentlyDenied;
        final isPartial = report.isPartiallyGranted;

        final Color bannerBg = isPermanentlyDenied
            ? context.gateway.errorContainer
            : isPartial
                ? const Color(0x1AFBBF24)
                : context.gateway.surfaceContainerLow;

        final Color borderColor = isPermanentlyDenied
            ? context.gateway.errorBorder
            : isPartial
                ? const Color(0x4DFBBF24)
                : context.gateway.border;

        final Color textColor = isPermanentlyDenied
            ? context.gateway.statusError
            : isPartial
                ? context.gateway.statusWarning
                : context.gateway.primary;

        final String title = isPermanentlyDenied
            ? 'SMS Access Permanently Denied'
            : isPartial
                ? 'Some SMS Permissions Missing'
                : 'Android SMS Access Required';

        final String description = isPermanentlyDenied
            ? 'Android security requires manual permission enablement in App Settings.'
            : 'Grant SEND_SMS and RECEIVE_SMS permissions to process gateway SMS messages.';

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bannerBg,
            borderRadius: AppShapes.radius4,
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isPermanentlyDenied
                        ? Icons.error_outline_rounded
                        : Icons.warning_amber_rounded,
                    size: 18,
                    color: textColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: context.gateway.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isPermanentlyDenied)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.gateway.primary,
                        foregroundColor: context.gateway.onPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: AppShapes.radius4),
                      ),
                      icon: const Icon(Icons.settings_outlined, size: 14),
                      label: Text(
                        'OPEN SETTINGS',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        context.read<PermissionCubit>().openAppSettings();
                      },
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.gateway.primary,
                        foregroundColor: context.gateway.onPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: AppShapes.radius4),
                      ),
                      icon: const Icon(Icons.lock_open_rounded, size: 14),
                      label: Text(
                        'GRANT SMS ACCESS',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () {
                        context.read<PermissionCubit>().requestPermissions();
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
