import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

Future<T?> showResponsiveModal<T>({
  required BuildContext context,
  required WidgetBuilder bottomSheetBuilder,
  required WidgetBuilder largeScreenBuilder,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  bool showDragHandle = false,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  Color bottomSheetBackgroundColor = AppTheme.cream,
  Color dialogBackgroundColor = AppTheme.cream,
  Color? dialogBarrierColor,
  ShapeBorder? dialogShape,
  Clip dialogClipBehavior = Clip.none,
  AlignmentGeometry dialogAlignment = Alignment.center,
  EdgeInsetsGeometry dialogInsetPadding = const EdgeInsetsDirectional.all(24),
}) {
  assert(
    debugCheckHasDirectionality(context),
    'A Directionality widget is required to show a responsive modal.',
  );
  switch (ViewportResolver.getViewportKind(context)) {
    case ViewportKind.smallPortrait:
    case ViewportKind.smallLandscape:
      return showModalBottomSheet<T>(
        context: context,
        isScrollControlled: isScrollControlled,
        showDragHandle: showDragHandle,
        useSafeArea: useSafeArea,
        backgroundColor: bottomSheetBackgroundColor,
        useRootNavigator: useRootNavigator,
        routeSettings: routeSettings,
        clipBehavior: Clip.hardEdge,
        builder: bottomSheetBuilder,
      );
    case ViewportKind.mediumSmall:
    case ViewportKind.mediumPlus:
      return showDialog<T>(
        context: context,
        useRootNavigator: useRootNavigator,
        routeSettings: routeSettings,
        barrierColor: dialogBarrierColor,
        fullscreenDialog: true,
        useSafeArea: useSafeArea,
        builder: (context) => Dialog(
          alignment: dialogAlignment,
          constraints: const BoxConstraints(maxWidth: 600),
          insetPadding: dialogInsetPadding.resolve(Directionality.of(context)),
          backgroundColor: dialogBackgroundColor,
          clipBehavior: dialogClipBehavior,
          shape:
              dialogShape ??
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          child: largeScreenBuilder(context),
        ),
      );
  }
}
