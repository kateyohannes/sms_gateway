import 'package:flutter/widgets.dart';

/// Callback signature for lifecycle state changes
typedef LifecycleCallback = void Function(AppLifecycleState state);

/// A widget that listens to AppLifecycleState changes (e.g. app resumed from background)
/// and triggers callbacks to refresh permissions or re-sync gateway state.
class AppLifecycleHandler extends StatefulWidget {
  const AppLifecycleHandler({
    super.key,
    required this.child,
    this.onResumed,
    this.onPaused,
    this.onStateChanged,
  });

  final Widget child;
  final VoidCallback? onResumed;
  final VoidCallback? onPaused;
  final LifecycleCallback? onStateChanged;

  @override
  State<AppLifecycleHandler> createState() => _AppLifecycleHandlerState();
}

class _AppLifecycleHandlerState extends State<AppLifecycleHandler>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.onStateChanged?.call(state);

    if (state == AppLifecycleState.resumed) {
      widget.onResumed?.call();
    } else if (state == AppLifecycleState.paused) {
      widget.onPaused?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
