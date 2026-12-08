import 'package:flutter/material.dart';

/// Standard responsive layout breakpoints
class AppBreakpoints {
  AppBreakpoints._();

  static const double compactMax = 599.0;
  static const double mediumMax = 839.0;
  static const double expandedMin = 840.0;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= compactMax;

  static bool isMedium(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width > compactMax && width <= mediumMax;
  }

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expandedMin;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  /// Max content width for wide/tablet cards to maintain optimal readability
  static const double maxContentWidth = 960.0;
}
