import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_bloc.dart';
import 'package:sms_mobile_gateway/bloc/dashboard/dashboard_event.dart';
import 'package:sms_mobile_gateway/bloc/permission/permission_cubit.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_bloc.dart';
import 'package:sms_mobile_gateway/bloc/sms/sms_event.dart';
import 'package:sms_mobile_gateway/core/responsive/breakpoints.dart';
import 'package:sms_mobile_gateway/core/utils/app_lifecycle_handler.dart';
import 'package:sms_mobile_gateway/screens/dashboard/dashboard_screen.dart';
import 'package:sms_mobile_gateway/screens/settings/settings_screen.dart';
import 'package:sms_mobile_gateway/screens/sms/sms_history_screen.dart';
import 'package:sms_mobile_gateway/screens/terminal/terminal_screen.dart';
import 'package:sms_mobile_gateway/widgets/app_bottom_nav.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  late int _currentIndex;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTabSelected(int index) {
    setState(() => _currentIndex = index);
    _pageController.jumpToPage(index);
  }

  void _handleAppResumed() {
    // Refresh permissions and data when returning from background / settings
    context.read<PermissionCubit>().checkPermissions();
    context.read<DashboardBloc>().add(const LoadDashboardEvent());
    context.read<SmsBloc>().add(const LoadSmsListEvent());
  }

  @override
  Widget build(BuildContext context) {
    return AppLifecycleHandler(
      onResumed: _handleAppResumed,
      child: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                DashboardScreen(onNavigateTab: _onTabSelected),
                const TerminalScreen(),
                const SmsHistoryScreen(),
                const SettingsScreen(),
              ],
            ),
          ),
        ),
        bottomNavigationBar: AppBottomNav(
          currentIndex: _currentIndex,
          onTap: _onTabSelected,
        ),
      ),
    );
  }
}
