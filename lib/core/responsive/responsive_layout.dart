import 'package:flutter/material.dart';
import 'package:sms_mobile_gateway/core/responsive/breakpoints.dart';

/// Builder widget that renders different layouts for compact vs medium/expanded screens.
class ResponsiveLayout extends StatelessWidget {
  const ResponsiveLayout({
    super.key,
    required this.compact,
    this.medium,
    this.expanded,
  });

  final WidgetBuilder compact;
  final WidgetBuilder? medium;
  final WidgetBuilder? expanded;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= AppBreakpoints.expandedMin && expanded != null) {
          return expanded!(context);
        }
        if (constraints.maxWidth > AppBreakpoints.compactMax && medium != null) {
          return medium!(context);
        }
        return compact(context);
      },
    );
  }
}

/// A wrapper that constrains content to a readable maximum width on large tablet screens
class ResponsiveCenteredContent extends StatelessWidget {
  const ResponsiveCenteredContent({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.maxContentWidth,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}
