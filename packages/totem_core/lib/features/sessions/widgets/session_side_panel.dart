import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

/// Width of the desktop panel column from the video-session design.
const double sessionSidePanelWidth = 412;

/// Docks the panel as a card over the room from this width up. Narrower, the
/// same card opens as a modal drawer over a dimmed room instead, because it
/// would hide most of the session.
const double sessionSidePanelDockMinWidth = 1100;

/// Gap between the panel card and the room's top, trailing and bottom edges.
const double sessionSidePanelInset = 12;

/// Matches the app's card radius.
const BorderRadius sessionSidePanelRadius = BorderRadius.all(
  Radius.circular(20),
);

const Duration sessionSidePanelDuration = Duration(milliseconds: 320);
const Duration sessionSidePanelReverseDuration = Duration(milliseconds: 260);
const Curve sessionSidePanelCurve = Curves.easeOutCubic;

/// Whether a video-session panel should dock as a card over the room.
bool shouldDockSessionSidePanel(BuildContext context) {
  final kind = ViewportResolver.getViewportKind(context);
  final isTabletOrDesktop =
      kind == ViewportKind.mediumSmall || kind == ViewportKind.mediumPlus;
  return isTabletOrDesktop &&
      MediaQuery.sizeOf(context).width >= sessionSidePanelDockMinWidth;
}

/// Selects [panel] as the room's side panel.
///
/// The room's `SessionPanels` host docks it on the right on wide layouts and
/// presents it with [showSessionPanelOverlay] elsewhere.
void openSessionPanel(BuildContext context, SessionPanel panel) {
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(sessionPresentationProvider.notifier).openPanel(panel);
}

/// Closes [panel] if it is still the room's selected panel.
///
/// Outside a live session the panel was pushed as a plain route, so this pops
/// it instead.
void closeSessionPanel(
  BuildContext context,
  WidgetRef ref,
  SessionPanel panel,
) {
  if (ref.read(currentSessionProvider) != null) {
    ref
        .read(sessionPresentationProvider.notifier)
        .closePanel(expectedPanel: panel);
    return;
  }
  Navigator.of(context).maybePop();
}

/// Presents a session panel on layouts where it does not dock: the trailing
/// drawer on tablets and narrow desktop windows, a bottom sheet on phones.
///
/// [builder] receives whether the panel is shown as a bottom sheet.
Future<void> showSessionPanelOverlay(
  BuildContext context, {
  required String routeName,
  required Widget Function(bool sheet) builder,
}) {
  final settings = RouteSettings(name: routeName);
  switch (ViewportResolver.getViewportKind(context)) {
    case ViewportKind.mediumSmall:
    case ViewportKind.mediumPlus:
      return showSessionSidePanelDrawer(
        sessionNavigatorContext(context),
        settings: settings,
        child: builder(false),
      );
    case ViewportKind.smallPortrait:
    case ViewportKind.smallLandscape:
      return showModalBottomSheet<void>(
        context: sessionNavigatorContext(context),
        useRootNavigator: false,
        routeSettings: settings,
        isScrollControlled: true,
        showDragHandle: false,
        useSafeArea: true,
        backgroundColor: AppTheme.cream,
        clipBehavior: Clip.hardEdge,
        builder: (_) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.heightOf(context) * 0.9,
          ),
          child: builder(true),
        ),
      );
  }
}

/// Opens a trailing panel above the room navigator on non-docked layouts.
Future<void> showSessionSidePanelDrawer(
  BuildContext context, {
  required RouteSettings settings,
  required Widget child,
}) {
  return Navigator.of(context, rootNavigator: false).push<void>(
    _SessionSidePanelDrawerRoute(
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      settings: settings,
      child: child,
    ),
  );
}

class _SessionSidePanelDrawerRoute extends RawDialogRoute<void> {
  _SessionSidePanelDrawerRoute({
    required String barrierLabel,
    required RouteSettings settings,
    required Widget child,
  }) : super(
         settings: settings,
         barrierLabel: barrierLabel,
         barrierDismissible: true,
         barrierColor: Colors.black26,
         transitionDuration: sessionSidePanelDuration,
         transitionBuilder: _holdChild,
         pageBuilder: (context, animation, secondaryAnimation) => Align(
           alignment: AlignmentDirectional.centerEnd,
           child: _slideFromTrailing(
             context: context,
             animation: animation,
             child: FadeTransition(
               opacity: animation.drive(
                 CurveTween(curve: sessionSidePanelCurve),
               ),
               child: _SessionSidePanelFrame(child: child),
             ),
           ),
         ),
       );

  static Widget _holdChild(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }

  @override
  Duration get reverseTransitionDuration => sessionSidePanelReverseDuration;
}

Widget _slideFromTrailing({
  required BuildContext context,
  required Animation<double> animation,
  required Widget child,
}) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  return SlideTransition(
    textDirection: Directionality.of(context),
    position: animation.drive(
      Tween<Offset>(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).chain(CurveTween(curve: sessionSidePanelCurve)),
    ),
    child: child,
  );
}

/// A floating card for a video-session panel over the room's trailing edge.
///
/// Place it directly in a [Stack] above the room content, under the room's
/// routes so dialogs, menus and their barriers cover it. It positions itself
/// against the stack's top, trailing and bottom edges and covers whatever is
/// beneath; only the card itself takes pointers, so the room stays usable
/// around it and through the gaps.
///
/// The card slides in from the trailing edge while fading in. While it closes
/// it ignores input and drops focus, handing focus back to whatever held it
/// before the panel opened.
class DockedSessionSidePanel extends StatefulWidget {
  const DockedSessionSidePanel({
    required this.open,
    required this.child,
    this.onDismiss,
    super.key,
  });

  final bool open;
  final Widget? child;

  /// Called for Escape while focus is inside the panel.
  final VoidCallback? onDismiss;

  @override
  State<DockedSessionSidePanel> createState() => _DockedSessionSidePanelState();
}

class _DockedSessionSidePanelState extends State<DockedSessionSidePanel>
    with SingleTickerProviderStateMixin {
  Widget? _activeChild;

  /// Holds focus for the panel's subtree without taking it itself, so it
  /// tells whether focus is inside the panel.
  final FocusNode _panelFocus = FocusNode(
    debugLabel: 'DockedSessionSidePanel',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Where focus goes back to once the panel closes.
  FocusNode? _returnFocus;

  late final AnimationController _controller;
  late final CurvedAnimation _progress;

  /// A full card width: the card starts just past the trailing edge.
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _activeChild = widget.child;
    // Created eagerly: a lazy controller first read after `open` flips would
    // start at its end value and skip the animation.
    _controller = AnimationController(
      vsync: this,
      duration: sessionSidePanelDuration,
      reverseDuration: sessionSidePanelReverseDuration,
      value: widget.open ? 1 : 0,
    )..addStatusListener(_handleStatus);
    _progress = CurvedAnimation(
      parent: _controller,
      curve: sessionSidePanelCurve,
    );
    _slide = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(_progress);
  }

  @override
  void didUpdateWidget(covariant DockedSessionSidePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.child != null &&
        (oldWidget.child != widget.child || !oldWidget.open)) {
      _activeChild = widget.child;
    }
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      _rememberReturnFocus();
    } else {
      _scheduleFocusReturn();
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  void _handleStatus(AnimationStatus status) {
    // Drop the card from the tree once it has slid away.
    if (status.isDismissed && mounted) setState(() {});
  }

  bool _isInsidePanel(FocusNode node) =>
      node == _panelFocus || node.ancestors.contains(_panelFocus);

  void _rememberReturnFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && !_isInsidePanel(focus)) _returnFocus = focus;
  }

  void _scheduleFocusReturn() {
    if (!_panelFocus.hasFocus) return;
    final target = _returnFocus;
    _returnFocus = null;
    // After this frame: the closing card's ExcludeFocus unfocuses its
    // descendants during the rebuild, which would override an earlier
    // request.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target == null || target.context == null) return;
      if (target.canRequestFocus) target.requestFocus();
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = _activeChild;
    final Widget card;
    if (child == null || _controller.isDismissed) {
      card = const SizedBox.shrink();
    } else {
      final closing = !widget.open;
      card = IgnorePointer(
        ignoring: closing,
        child: ExcludeFocus(
          excluding: closing,
          child: ExcludeSemantics(
            excluding: closing,
            // Transitions repaint the recorded card layer instead of
            // rebuilding it each frame.
            child: SlideTransition(
              position: _slide,
              textDirection: Directionality.of(context),
              child: FadeTransition(
                opacity: _progress,
                child: _FloatingSessionSidePanelCard(
                  focusNode: _panelFocus,
                  onDismiss: widget.onDismiss,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return PositionedDirectional(top: 0, end: 0, bottom: 0, child: card);
  }
}

/// The rounded, shadowed card inset from the room's top, trailing and bottom
/// edges and clear of the system bars.
class _FloatingSessionSidePanelCard extends StatelessWidget {
  const _FloatingSessionSidePanelCard({
    required this.focusNode,
    required this.onDismiss,
    required this.child,
  });

  final FocusNode focusNode;
  final VoidCallback? onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _SessionSidePanelFrame(
      // Read after the room, and Tab finishes the panel before moving on.
      // Not modal: the session stays usable.
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        sortKey: const OrdinalSortKey(1),
        child: FocusTraversalGroup(
          child: Focus(
            focusNode: focusNode,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): ?onDismiss,
              },
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel's card: inset from the top, trailing and bottom edges, with
/// rounded corners and a soft shadow. Shared by the docked card and the drawer.
///
/// On a screen too narrow for [sessionSidePanelWidth] it keeps the same inset
/// on the leading edge too. Expects a bounded height from its parent.
class _SessionSidePanelFrame extends StatelessWidget {
  const _SessionSidePanelFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final endPadding = switch (Directionality.of(context)) {
      TextDirection.ltr => media.padding.right,
      TextDirection.rtl => media.padding.left,
    };
    final startPadding = switch (Directionality.of(context)) {
      TextDirection.ltr => media.padding.left,
      TextDirection.rtl => media.padding.right,
    };
    final bottomGap = media.padding.bottom + sessionSidePanelInset;
    final width = math
        .max(
          0,
          math.min(
            sessionSidePanelWidth,
            media.size.width -
                startPadding -
                endPadding -
                2 * sessionSidePanelInset,
          ),
        )
        .toDouble();
    return Padding(
      padding: EdgeInsetsDirectional.only(
        top: media.padding.top + sessionSidePanelInset,
        end: endPadding + sessionSidePanelInset,
        bottom: bottomGap,
      ),
      // The card already clears the system bars, and its bottom sits
      // [bottomGap] above where an on-screen keyboard starts.
      child: MediaQuery(
        data: media
            .removePadding(
              removeLeft: true,
              removeTop: true,
              removeRight: true,
              removeBottom: true,
            )
            .copyWith(
              viewInsets: media.viewInsets.copyWith(
                bottom: math.max(0, media.viewInsets.bottom - bottomGap),
              ),
            ),
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              borderRadius: sessionSidePanelRadius,
              boxShadow: AppTheme.sessionFloatingPanelShadow,
            ),
            // A Material ancestor for the panel's ink and text fields.
            child: Material(
              color: AppTheme.cream,
              borderRadius: sessionSidePanelRadius,
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: width,
                height: double.infinity,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
