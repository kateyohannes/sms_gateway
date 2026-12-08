import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_bloc.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_event.dart';
import 'package:sms_mobile_gateway/bloc/terminal/terminal_state.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/screens/error_detail/error_detail_screen.dart';
import 'package:sms_mobile_gateway/screens/pipeline/request_detail_screen.dart';
import 'package:sms_mobile_gateway/theme/app_shapes.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';
import 'package:sms_mobile_gateway/widgets/app_filter_chip.dart';
import 'package:sms_mobile_gateway/widgets/app_header.dart';
import 'package:sms_mobile_gateway/widgets/app_snackbar.dart';
import 'package:sms_mobile_gateway/widgets/blip_cursor.dart';
import 'package:sms_mobile_gateway/widgets/empty_state.dart';
import 'package:sms_mobile_gateway/widgets/error_state.dart';
import 'package:sms_mobile_gateway/widgets/loading_view.dart';
import 'package:sms_mobile_gateway/widgets/status_pip.dart';

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final TextEditingController _commandController = TextEditingController();
  final FocusNode _commandFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _commandController.dispose();
    _commandFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _submitCommand() {
    final cmd = _commandController.text.trim();
    if (cmd.isNotEmpty) {
      context.read<TerminalBloc>().add(SubmitTerminalCommandEvent(cmd));
      _commandController.clear();
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.gateway.terminalBackground,
      appBar: AppHeader(
        title: 'Terminal',
        statusText: 'LIVE',
        isLive: true,
        actions: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x1A4ADE80),
              borderRadius: AppShapes.radius4,
              border: Border.all(
                color: const Color(0xFF4ADE80).withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusPip(color: Color(0xFF4ADE80), size: 6, isAnimated: true),
                SizedBox(width: 6),
                Text(
                  'LIVE',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4ADE80),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: BlocConsumer<TerminalBloc, TerminalState>(
        listener: (context, state) {
          if (state.errorMessage != null) {
            AppSnackbar.show(context, message: state.errorMessage!, isError: true);
          }
        },
        builder: (context, state) {
          if (state.status == TerminalStatus.loading && state.allLogs.isEmpty) {
            return const LoadingView(message: 'ATTACHING TO TTY LOG STREAM...');
          }

          if (state.status == TerminalStatus.failure && state.allLogs.isEmpty) {
            return ErrorState(
              message: state.errorMessage ?? 'Terminal connection failed',
              onRetry: () => context.read<TerminalBloc>().add(const LoadTerminalLogsEvent()),
            );
          }

          return Column(
            children: [
              // Filter & Action Toolbar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: context.gateway.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(
                      color: context.gateway.border,
                      width: 1.0,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            AppFilterChip<LogLevel>(
                              label: 'ALL',
                              value: LogLevel.all,
                              selectedValue: state.activeFilter,
                              onSelected: (val) => context.read<TerminalBloc>().add(FilterTerminalLogsEvent(val)),
                            ),
                            const SizedBox(width: 6),
                            AppFilterChip<LogLevel>(
                              label: 'REQUEST',
                              value: LogLevel.request,
                              selectedValue: state.activeFilter,
                              onSelected: (val) => context.read<TerminalBloc>().add(FilterTerminalLogsEvent(val)),
                            ),
                            const SizedBox(width: 6),
                            AppFilterChip<LogLevel>(
                              label: 'SMS',
                              value: LogLevel.sms,
                              selectedValue: state.activeFilter,
                              onSelected: (val) => context.read<TerminalBloc>().add(FilterTerminalLogsEvent(val)),
                            ),
                            const SizedBox(width: 6),
                            AppFilterChip<LogLevel>(
                              label: 'ERROR',
                              value: LogLevel.error,
                              selectedValue: state.activeFilter,
                              onSelected: (val) => context.read<TerminalBloc>().add(FilterTerminalLogsEvent(val)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Action: Clear
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      tooltip: 'Clear terminal',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => context.read<TerminalBloc>().add(const ClearTerminalLogsEvent()),
                    ),
                    // Action: Copy / Export
                    IconButton(
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      tooltip: 'Export logs',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        final logText = state.filteredLogs.map((l) => '${l.timestamp} [${l.level.name.toUpperCase()}] ${l.message}').join('\n');
                        Clipboard.setData(ClipboardData(text: logText));
                        AppSnackbar.show(context, message: 'Logs copied to clipboard', isSuccess: true);
                      },
                    ),
                    // Action: Pause / Resume
                    IconButton(
                      icon: Icon(
                        state.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                        size: 18,
                        color: state.isPaused ? context.gateway.statusWarning : null,
                      ),
                      tooltip: state.isPaused ? 'Resume stream' : 'Pause stream',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => context.read<TerminalBloc>().add(const ToggleTerminalPauseEvent()),
                    ),
                  ],
                ),
              ),

              if (state.isPaused)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  color: context.gateway.surfaceContainerHighest,
                  child: Center(
                    child: Text(
                      'STREAM PAUSED',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: context.gateway.statusWarning,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),

              // Terminal Logs View
              Expanded(
                child: state.filteredLogs.isEmpty
                    ? const EmptyState(
                        title: 'NO LOGS MATCH FILTER',
                        description: 'Waiting for inbound API requests or cellular events...',
                        icon: Icons.terminal_rounded,
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        itemCount: state.filteredLogs.length,
                        itemBuilder: (context, index) {
                          final log = state.filteredLogs[index];
                          final isDividerNeeded = index < state.filteredLogs.length - 1 &&
                              log.level == LogLevel.response;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLogLine(context, log),
                              if (isDividerNeeded)
                                Container(
                                  margin: const EdgeInsets.symmetric(vertical: 10),
                                  height: 1,
                                  color: context.gateway.borderSubtle.withValues(alpha: 0.6),
                                ),
                            ],
                          );
                        },
                      ),
              ),

              // Last Command Output Callout
              if (state.lastCommandOutput != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: context.gateway.surfaceContainerLow,
                    border: Border(
                      top: BorderSide(color: context.gateway.border, width: 1.0),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SYS > ',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: context.gateway.statusOnline,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          state.lastCommandOutput!,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            color: context.gateway.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Interactive Terminal Input Prompt
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                decoration: BoxDecoration(
                  color: context.gateway.surfaceContainerLowest,
                  border: Border(
                    top: BorderSide(color: context.gateway.border, width: 1.0),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '> ',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.gateway.statusOnline,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _commandController,
                        focusNode: _commandFocusNode,
                        onSubmitted: (_) => _submitCommand(),
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          color: context.gateway.primary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'type "help", "status", "reconnect", "clear"...',
                          hintStyle: GoogleFonts.jetBrainsMono(
                            fontSize: 12,
                            color: context.gateway.outlineVariant,
                          ),
                          filled: false,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    const BlipCursor(width: 8, height: 14),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, size: 16),
                      onPressed: _submitCommand,
                      tooltip: 'Send command',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLogLine(BuildContext context, LogEntry log) {
    Color tagColor;
    Color? tagBg;

    switch (log.level) {
      case LogLevel.request:
        tagColor = const Color(0xFF60A5FA); // Blue
        break;
      case LogLevel.auth:
        tagColor = context.gateway.outline;
        break;
      case LogLevel.sms:
        tagColor = const Color(0xFFC084FC); // Purple/Lilac
        break;
      case LogLevel.modem:
        tagColor = context.gateway.outline;
        break;
      case LogLevel.sent:
      case LogLevel.delivery:
        tagColor = const Color(0xFF4ADE80); // Green
        break;
      case LogLevel.response:
        tagColor = const Color(0xFF60A5FA);
        break;
      case LogLevel.error:
        tagColor = context.gateway.statusCritical;
        tagBg = context.gateway.errorContainer;
        break;
      default:
        tagColor = context.gateway.outline;
    }

    return InkWell(
      onTap: () {
        if (log.isError) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const ErrorDetailScreen(),
            ),
          );
        } else if (log.level == LogLevel.request || log.level == LogLevel.response) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const RequestDetailScreen(),
            ),
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Timestamp
            SizedBox(
              width: 90,
              child: Text(
                log.timestamp,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  color: context.gateway.outline,
                ),
              ),
            ),
            const SizedBox(width: 4),
            // Tag Pill / Label
            Container(
              width: 78,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: tagBg ?? Colors.transparent,
                borderRadius: AppShapes.radius2,
              ),
              child: Text(
                log.level.label,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: tagColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Message Body
            Expanded(
              child: Text(
                log.message,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  color: log.isError
                      ? context.gateway.statusError
                      : log.level == LogLevel.delivery
                          ? context.gateway.statusOnline
                          : context.gateway.onSurface,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
