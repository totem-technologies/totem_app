import 'package:flutter/widgets.dart';

enum ViewportKind {
  smallPortrait,
  smallLandscape,
  mediumSmall,
  mediumPlus;

  /// Phone-sized: shortest side of 600dp or less, in either orientation.
  bool get isSmall => this == smallPortrait || this == smallLandscape;

  bool get isLarge =>
      this == smallLandscape || this == mediumPlus || this == mediumSmall;
}

typedef ViewportResolverBuilder =
    Widget Function(BuildContext context, ViewportKind viewportKind);

class ViewportResolver extends StatelessWidget {
  const ViewportResolver({required this.builder, super.key});

  final ViewportResolverBuilder builder;

  static ViewportKind getViewportKind(BuildContext context) =>
      classify(MediaQuery.sizeOf(context), MediaQuery.orientationOf(context));

  static ViewportKind classify(Size size, Orientation orientation) {
    final shortestSide = size.shortestSide;

    if (shortestSide <= 600) {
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
