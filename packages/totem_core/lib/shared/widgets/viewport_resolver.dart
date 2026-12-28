import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum ViewportKind {
  smallPortrait,
  smallLandscape,
  mediumSmall,
  mediumPlus;

  /// Phone-sized: shortest side of 600dp or less, in either orientation.
  bool get isSmall => this == smallPortrait || this == smallLandscape;

  /// Tablet or desktop: shortest side over 600dp.
  bool get isTablet => !isSmall;

  bool get isLarge =>
      this == smallLandscape || this == mediumPlus || this == mediumSmall;
}

extension ViewportBuildContext on BuildContext {
  ViewportKind get viewportKind => ViewportResolver.getViewportKind(this);

  /// True on tablets and larger screens (shortest side > 600dp), false on
  /// phones in both portrait and landscape.
  bool get isTabletLayout => viewportKind.isTablet;

  /// True on tablets and larger screens in landscape orientation.
  bool get isTabletLandscape =>
      isTabletLayout && MediaQuery.orientationOf(this) == Orientation.landscape;

  /// Horizontal inset that centers content at [maxWidth] on tablets; 0 on
  /// phones.
  double centeredInset(double maxWidth) => isTabletLayout
      ? math.max(0, (MediaQuery.sizeOf(this).width - maxWidth) / 2)
      : 0;
}

typedef ViewportResolverBuilder =
    Widget Function(BuildContext context, ViewportKind viewportKind);

class ViewportResolver extends StatelessWidget {
  const ViewportResolver({required this.builder, super.key});

  final ViewportResolverBuilder builder;

  static ViewportKind getViewportKind(BuildContext context) {
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;

    if (shortestSide <= 600) {
      final orientation = MediaQuery.orientationOf(context);
      return switch (orientation) {
        Orientation.portrait => ViewportKind.smallPortrait,
        Orientation.landscape => ViewportKind.smallLandscape,
      };
    } else if (shortestSide <= 900) {
      return ViewportKind.mediumSmall;
    } else {
      return ViewportKind.mediumPlus;
    }
  }

  @override
  Widget build(BuildContext context) {
    return builder(context, getViewportKind(context));
  }
}
