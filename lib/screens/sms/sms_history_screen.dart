import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_state.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';
import 'package:sms_mobile_gateway/screens/sms/send_test_sms_sheet.dart';
import 'package:sms_mobile_gateway/screens/sms/sms_detail_screen.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/app_spacing.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/utils/export_helper.dart';
import 'package:sms_mobile_gateway/widgets/app_badge.dart';
import 'package:sms_mobile_gateway/widgets/app_filter_chip.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/empty_state.dart';
import 'package:sms_mobile_gateway/widgets/error_state.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';
import 'package:sms_mobile_gateway/widgets/sms_permission_banner.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class SmsHistoryScreen extends StatefulWidget {
  const SmsHistoryScreen({super.key});

  @override
  State<SmsHistoryScreen> createState() => _SmsHistoryScreenState();
}

class _SmsHistoryScreenState extends State<SmsHistoryScreen> {
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppHeader(
        title: 'SMS_GATEWAY',
        statusText: 'ONLINE',
        isLive: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined, size: 20),
            tooltip: 'Export SMS Records',
            onPressed: () async {
              final msgs = context.read<SmsBloc>().state.messages;
              final csv = ExportHelper.exportSmsToCsv(msgs);
              await ExportHelper.copyToClipboard(csv);
              if (context.mounted) {
                AppSnackbar.show(
                  context,
                  message: 'Exported ${msgs.length} SMS records to clipboard (CSV)',
                  isSuccess: true,
                );
              }
            },
          ),
          IconButton(
            icon: Icon(
              _isSearching ? Icons.close_rounded : Icons.search_rounded,
              size: 20,
              color: context.gateway.primary,
            ),
            tooltip: _isSearching ? 'Close search' : 'Search logs',
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  context.read<SmsBloc>().add(const SearchSmsEvent(''));
                }
              });
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: context.gateway.primary,
        foregroundColor: context.gateway.onPrimary,
        shape: const RoundedRectangleBorder(borderRadius: AppShapes.radius4),
        tooltip: 'Send Test SMS',
        onPressed: () => SendTestSmsSheet.show(context),
        child: const Icon(Icons.add_rounded, size: 22),
      ),
      body: BlocConsumer<SmsBloc, SmsState>(
        listener: (context, state) {
          if (state.feedbackMessage != null) {
            AppSnackbar.show(context, message: state.feedbackMessage!, isSuccess: true);
          }
          if (state.errorMessage != null) {
            AppSnackbar.show(context, message: state.errorMessage!, isError: true);
          }
        },
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Search Input Bar (if expanded)
              if (_isSearching)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: context.gateway.surfaceContainerLowest,
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (val) {
                      context.read<SmsBloc>().add(SearchSmsEvent(val));
                    },
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 13,
                      color: context.gateway.primary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search by phone, body, or message ID...',
                      hintStyle: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        color: context.gateway.outlineVariant,
                      ),
                      prefixIcon: const Icon(Icons.search, size: 16),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                context.read<SmsBloc>().add(const SearchSmsEvent(''));
                              },
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),

              // Title Section
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text(
                  'SMS Logs',
                  style: GoogleFonts.inter(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: context.gateway.primary,
                  ),
                ),
              ),

              // Filter Tabs (All, Sent, Delivered, Failed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppFilterChip<SmsStatus>(
                        label: 'All',
                        value: SmsStatus.all,
                        selectedValue: state.activeFilter,
                        isUppercase: false,
                        onSelected: (val) => context.read<SmsBloc>().add(FilterSmsByStatusEvent(val)),
                      ),
                      const SizedBox(width: 8),
                      AppFilterChip<SmsStatus>(
                        label: 'Sent',
                        value: SmsStatus.sent,
                        selectedValue: state.activeFilter,
                        isUppercase: false,
                        onSelected: (val) => context.read<SmsBloc>().add(FilterSmsByStatusEvent(val)),
                      ),
                      const SizedBox(width: 8),
                      AppFilterChip<SmsStatus>(
                        label: 'Delivered',
                        value: SmsStatus.delivered,
                        selectedValue: state.activeFilter,
                        isUppercase: false,
                        onSelected: (val) => context.read<SmsBloc>().add(FilterSmsByStatusEvent(val)),
                      ),
                      const SizedBox(width: 8),
                      AppFilterChip<SmsStatus>(
                        label: 'Failed',
                        value: SmsStatus.failed,
                        selectedValue: state.activeFilter,
                        isUppercase: false,
                        onSelected: (val) => context.read<SmsBloc>().add(FilterSmsByStatusEvent(val)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Messages List
              Expanded(
                child: _buildMessagesBody(context, state),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMessagesBody(BuildContext context, SmsState state) {
    if (state.status == SmsStateStatus.loading && state.messages.isEmpty) {
      return const LoadingView(message: 'FETCHING SMS DISPATCH LOGS...');
    }

    if (state.status == SmsStateStatus.failure && state.messages.isEmpty) {
      return ErrorState(
        message: state.errorMessage ?? 'Failed to load SMS logs',
        onRetry: () => context.read<SmsBloc>().add(const LoadSmsListEvent()),
      );
    }

    if (state.messages.isEmpty) {
      return EmptyState(
        title: 'NO SMS RECORDS FOUND',
        description: state.searchQuery.isNotEmpty
            ? 'No messages matched "${state.searchQuery}".'
            : 'No SMS messages have been logged under the selected filter.',
        icon: Icons.chat_bubble_outline_rounded,
        actionLabel: 'SEND TEST SMS',
        onAction: () => SendTestSmsSheet.show(context),
      );
    }

    return ListView.builder(
      padding: AppSpacing.screenPadding,
      itemCount: state.messages.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const SmsPermissionBanner();
        }
        final msg = state.messages[index - 1];
        return _buildSmsCard(context, msg);
      },
    );
  }

  Widget _buildSmsCard(BuildContext context, SmsMessage msg) {
    Color pipColor;
    BadgeVariant badgeVariant;
    bool isAnimated = false;
    bool showCheck = false;
    bool showCross = false;

    switch (msg.status) {
      case SmsStatus.delivered:
        pipColor = const Color(0xFF4ADE80);
        badgeVariant = BadgeVariant.delivered;
        showCheck = true;
        break;
      case SmsStatus.processing:
        pipColor = const Color(0xFF60A5FA);
        badgeVariant = BadgeVariant.processing;
        isAnimated = true;
        break;
      case SmsStatus.failed:
        pipColor = context.gateway.statusError;
        badgeVariant = BadgeVariant.failed;
        showCross = true;
        break;
      case SmsStatus.sent:
        pipColor = const Color(0xFF60A5FA);
        badgeVariant = BadgeVariant.info;
        break;
      case SmsStatus.queued:
        pipColor = context.gateway.statusWarning;
        badgeVariant = BadgeVariant.tag;
        break;
      case SmsStatus.all:
        pipColor = context.gateway.outline;
        badgeVariant = BadgeVariant.tag;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.gateway.surfaceContainerLow,
        borderRadius: AppShapes.radius4,
        border: Border.all(
          color: context.gateway.border,
          width: 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppShapes.radius4,
          onTap: () {
            context.read<SmsBloc>().add(SelectSmsMessageEvent(msg.id));
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SmsDetailScreen(message: msg),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Phone Number with Status Pip
                Row(
                  children: [
                    StatusPip(color: pipColor, size: 7, isAnimated: isAnimated),
                    const SizedBox(width: 8),
                    Text(
                      msg.recipient,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.gateway.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Message Body Snippet
                Text(
                  '"${msg.body}"',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: context.gateway.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),

                // Divider
                Divider(
                  height: 1,
                  thickness: 0.8,
                  color: context.gateway.borderSubtle.withValues(alpha: 0.8),
                ),
                const SizedBox(height: 10),

                // Footer: Timestamp & Status Tag
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      msg.timestamp,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        color: context.gateway.outline,
                      ),
                    ),
                    AppBadge(
                      label: msg.status.label.toUpperCase(),
                      variant: badgeVariant,
                      showCheck: showCheck,
                      showCross: showCross,
                      isAnimated: isAnimated,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
