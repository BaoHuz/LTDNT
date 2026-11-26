import 'package:flutter/material.dart';

class ResponsiveBreakpoints {
  static const double mobile = 650;
  static const double tablet = 1024;
  static const double desktop = 1440;

  static const double maxContentWidth = 1180;
  static const double maxFormWidth = 580;
  static const double maxDialogWidth = 500;
}

class Responsive extends StatelessWidget {
  final Widget mobile;
  final Widget? tablet;
  final Widget? desktop;

  const Responsive({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < ResponsiveBreakpoints.mobile;

  static bool isTablet(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= ResponsiveBreakpoints.mobile && w < ResponsiveBreakpoints.tablet;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= ResponsiveBreakpoints.tablet;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= ResponsiveBreakpoints.mobile;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;
  static double height(BuildContext context) => MediaQuery.sizeOf(context).height;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= ResponsiveBreakpoints.tablet && desktop != null) {
      return desktop!;
    }
    if (w >= ResponsiveBreakpoints.mobile && tablet != null) {
      return tablet!;
    }
    return mobile;
  }
}

class ResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  const ResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = ResponsiveBreakpoints.maxContentWidth,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final defaultPadding = EdgeInsets.symmetric(
      horizontal: w >= ResponsiveBreakpoints.tablet
          ? 24.0
          : (w >= ResponsiveBreakpoints.mobile
              ? 20.0
              : (w < 360 ? 12.0 : 16.0)),
      vertical: 16.0,
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? defaultPadding,
          child: child,
        ),
      ),
    );
  }
}
