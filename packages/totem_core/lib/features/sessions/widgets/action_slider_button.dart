import 'dart:math' as math;
import 'dart:ui';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

typedef OnActionPerformed = AsyncValueGetter<bool>;

/// Stroke chevron for the ActionSlider thumb, sized to the handle.
const _sliderChevron = '''
<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
<path d="M9.5 6.5L15.5 12L9.5 17.5" stroke="#262F37" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

class ActionSliderButton extends StatefulWidget {
  const ActionSliderButton({
    required this.text,
    required this.onActionCompleted,
    this.keepLoadingOnSuccess = false,
    this.isLoading,
    this.backgroundColor,
    this.focusNode,
    this.autofocus = true,
    this.enabled = true,
    this.height = 50,
    this.labelStyle,
    super.key,
  });

  final String text;
  final OnActionPerformed onActionCompleted;
  final bool keepLoadingOnSuccess;
  final bool? isLoading;
  final Color? backgroundColor;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;

  /// Track height. Transition cards pass 48 on phones and 44 on larger
  /// viewports to match the action bar; Join uses 52.
  final double height;

  /// Overrides the label text style; the color is always white.
  final TextStyle? labelStyle;

  @override
  State<ActionSliderButton> createState() => _ActionSliderButtonState();
}

class _ActionSliderButtonState extends State<ActionSliderButton> {
  // Platform check is stable — unlike mouseIsConnected, it doesn't flicker
  // when the pointer leaves the browser window.
  bool get _isDesktop =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  @override
  Widget build(BuildContext context) {
    if (!_isDesktop) {
      // Touch variant intentionally does not auto-focus on enable —
      // the slider uses CallbackShortcuts for Space which works
      // globally, and stealing focus would disrupt on-screen keyboards.
      return ActionSlider(
        text: widget.text,
        onActionCompleted: widget.onActionCompleted,
        keepLoadingOnSuccess: widget.keepLoadingOnSuccess,
        isLoading: widget.isLoading,
        backgroundColor: widget.backgroundColor,
        autofocus: widget.autofocus,
        enabled: widget.enabled,
        height: widget.height,
        labelStyle: widget.labelStyle,
      );
    }

    return ActionButton(
      text: widget.text,
      onActionCompleted: widget.onActionCompleted,
      keepLoadingOnSuccess: widget.keepLoadingOnSuccess,
      isLoading: widget.isLoading,
      backgroundColor: widget.backgroundColor,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      height: widget.height,
      labelStyle: widget.labelStyle,
    );
  }
}

/// Click-to-activate action button, used by the pre-join Join card on every
/// platform and by the in-session transition cards on desktop.
class ActionButton extends StatefulWidget {
  const ActionButton({
    required this.text,
    required this.onActionCompleted,
    this.keepLoadingOnSuccess = false,
    this.isLoading,
    this.backgroundColor,
    this.focusNode,
    this.autofocus = true,
    this.enabled = true,
    this.height = 50,
    this.labelStyle,
    super.key,
  });

  final String text;
  final OnActionPerformed onActionCompleted;
  final bool keepLoadingOnSuccess;
  final bool? isLoading;
  final Color? backgroundColor;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;

  /// Track height. Transition cards pass 48 on phones and 44 on larger
  /// viewports to match the action bar; Join uses 52.
  final double height;

  /// Overrides the label text style; the color is always white.
  final TextStyle? labelStyle;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  var _isLoading = false;
  FocusNode? _internalNode;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _internalNode = FocusNode();
    }
  }

  @override
  void dispose() {
    _internalNode?.dispose();
    super.dispose();
  }

  Future<void> _onPressed() async {
    if (!widget.enabled || widget.isLoading == true || _isLoading) return;

    setState(() {
      _isLoading = true;
    });

    final success = await widget.onActionCompleted();
    if (!mounted) return;

    setState(() {
      _isLoading = success && widget.keepLoadingOnSuccess;
    });
  }

  @override
  void didUpdateWidget(covariant ActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoading != widget.isLoading && widget.isLoading != null) {
      _isLoading = widget.isLoading!;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      if (oldWidget.focusNode == null && widget.focusNode != null) {
        // Caller started providing a node — drop ours.
        _internalNode?.dispose();
        _internalNode = null;
      } else if (oldWidget.focusNode != null && widget.focusNode == null) {
        // Caller stopped providing a node — create ours.
        _internalNode = FocusNode();
      }
    }
    if (!oldWidget.enabled && widget.enabled && widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _effectiveFocusNode.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backgroundColor = widget.backgroundColor ?? AppTheme.mauve;
    const foregroundColor = AppTheme.white;
    final effectiveLoading = widget.isLoading ?? _isLoading;

    final radius = BorderRadius.circular(widget.height / 2);
    final onPressed = (!widget.enabled || effectiveLoading) ? null : _onPressed;

    // Flat mauve fill (DecoratedBox) plus light overlays. Desktop/web focus
    // mode otherwise paints a dark traditional focus ring that reads as a
    // black border on the CTA.
    // Dim like the touch slider's disabled track so a disabled Join reads the
    // same on every platform.
    return Opacity(
      opacity: widget.enabled ? 1.0 : 0.5,
      child: SizedBox(
        height: widget.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: radius,
          ),
          child: Theme(
            data: theme.copyWith(
              focusColor: AppTheme.white.withValues(alpha: 0.28),
              hoverColor: AppTheme.white.withValues(alpha: 0.10),
              highlightColor: Colors.transparent,
              splashColor: AppTheme.white.withValues(alpha: 0.14),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                autofocus: widget.autofocus,
                focusNode: _effectiveFocusNode,
                onTap: onPressed,
                borderRadius: radius,
                overlayColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.pressed)) {
                    return AppTheme.white.withValues(alpha: 0.14);
                  }
                  if (states.contains(WidgetState.hovered)) {
                    return AppTheme.white.withValues(alpha: 0.10);
                  }
                  if (states.contains(WidgetState.focused)) {
                    return AppTheme.white.withValues(alpha: 0.08);
                  }
                  return Colors.transparent;
                }),
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 24,
                  ),
                  child: Center(
                    child: effectiveLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                              strokeCap: StrokeCap.round,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                foregroundColor,
                              ),
                            ),
                          )
                        : AutoSizeText(
                            widget.text,
                            maxLines: 1,
                            style:
                                (widget.labelStyle ??
                                        SessionButtonStyle.heroLabel)
                                    .copyWith(color: foregroundColor),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
class ActionSlider extends StatefulWidget {
  const ActionSlider({
    required this.text,
    required this.onActionCompleted,
    this.keepLoadingOnSuccess = false,
    this.isLoading,
    this.backgroundColor,
    this.autofocus = true,
    this.enabled = true,
    this.height = 50,
    this.labelStyle,
    super.key,
  });

  final String text;
  final OnActionPerformed onActionCompleted;
  final bool keepLoadingOnSuccess;
  final bool? isLoading;
  final Color? backgroundColor;
  final bool autofocus;
  final bool enabled;

  /// Track height. Transition cards pass 48 on phones and 44 on larger
  /// viewports to match the action bar; Join uses 52.
  final double height;

  /// Overrides the label text style; the color is always white.
  final TextStyle? labelStyle;

  @visibleForTesting
  static const thumbKey = Key('action_slider_thumb');

  @visibleForTesting
  static const labelKey = Key('action_slider_label');

  @override
  State<ActionSlider> createState() => ActionSliderState();
}

@visibleForTesting
class ActionSliderState extends State<ActionSlider> {
  var _dragPosition = 0.0;
  var _isCompleted = false;
  var _isLoading = false;
  double maxSlideDistance = 0.0;

  Future<void> _onPanUpdate(
    DragUpdateDetails details,
    double maxSlideDistance,
  ) async {
    if (_isCompleted || _isLoading || !widget.enabled) return;

    setState(() {
      _dragPosition += details.delta.dx;
      _dragPosition = math.max(0, math.min(_dragPosition, maxSlideDistance));

      final progress = _dragPosition / maxSlideDistance;
      if (progress >= 0.95) {
        _isCompleted = true;
        _isLoading = true;
        _dragPosition = maxSlideDistance;
      }
    });

    if (_isLoading) {
      _completeAction(maxSlideDistance);
    }
  }

  void _onPanEnd(DragEndDetails details, double maxSlideDistance) {
    if (_isCompleted || _isLoading || !widget.enabled) return;

    final progress = _dragPosition / maxSlideDistance;
    final velocity = details.velocity.pixelsPerSecond.dx;

    // If user slides fast enough to the right or is close to completion,
    // complete the action
    if (progress >= 0.85 || (progress > 0.5 && velocity > 500)) {
      setState(() {
        _dragPosition = maxSlideDistance;
        _isCompleted = true;
        _isLoading = true;
      });
      _completeAction(maxSlideDistance);
    } else {
      if (mounted) {
        setState(() {
          _dragPosition = 0.0;
        });
      }
    }
  }

  void _completeAction(double maxSlideDistance) async {
    final success = await widget.onActionCompleted();
    _isCompleted = success;
    _dragPosition = success ? maxSlideDistance : 0.0;
    _isLoading = success && widget.keepLoadingOnSuccess;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ActionSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoading != widget.isLoading) {
      _isLoading = widget.isLoading ?? false;
      if (_isLoading) {
        _dragPosition = maxSlideDistance;
        _isCompleted = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth;
        assert(trackWidth > 0, 'ActionSlider must have a positive width');
        assert(trackWidth.isFinite, 'ActionSlider width must be finite');

        const padding = 4.0;
        final thumbSize = widget.height - (padding * 2);
        maxSlideDistance = trackWidth - thumbSize - (padding * 2);
        final progress = widget.isLoading == true
            ? 1
            : clampDouble(math.min(_dragPosition / maxSlideDistance, 1), 0, 1);

        final backgroundColor = widget.backgroundColor ?? AppTheme.mauve;
        const foregroundColor = AppTheme.white;

        final textStyle = widget.labelStyle ?? SessionButtonStyle.heroLabel;

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.space): () {
              if (widget.enabled &&
                  !_isCompleted &&
                  !_isLoading &&
                  widget.isLoading != true) {
                setState(() {
                  _dragPosition = maxSlideDistance;
                  _isCompleted = true;
                  _isLoading = true;
                });
                FocusManager.instance.primaryFocus?.unfocus();
                _completeAction(maxSlideDistance);
              }
            },
          },
          child: Focus(
            autofocus: widget.autofocus,
            child: GestureDetector(
              onPanUpdate: widget.enabled
                  ? (details) => _onPanUpdate(details, maxSlideDistance)
                  : null,
              onPanEnd: widget.enabled
                  ? (details) => _onPanEnd(details, maxSlideDistance)
                  : null,
              child: Opacity(
                opacity: widget.enabled ? 1.0 : 0.5,
                child: SizedBox(
                  height: widget.height,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      borderRadius: BorderRadius.circular(widget.height / 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(widget.height / 2),
                      child: Stack(
                        alignment: AlignmentDirectional.center,
                        children: [
                          Positioned.fill(
                            child: CustomSingleChildLayout(
                              delegate: _SliderLabelLayout(
                                thumbEnd: thumbSize + padding * 2,
                                endInset: padding * 2,
                              ),
                              child: AutoSizeText(
                                widget.text,
                                key: ActionSlider.labelKey,
                                style: textStyle.copyWith(
                                  color: foregroundColor.withValues(
                                    alpha: 1.0 - progress,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            left: padding + _dragPosition,
                            top: padding,
                            width: thumbSize,
                            height: thumbSize,
                            child: DecoratedBox(
                              key: ActionSlider.thumbKey,
                              decoration: const BoxDecoration(
                                color: foregroundColor,
                                shape: BoxShape.circle,
                                // Soft white halo covers dark AA fringe on mauve.
                                boxShadow: [
                                  BoxShadow(
                                    color: foregroundColor,
                                    blurRadius: 0.6,
                                    spreadRadius: 0.15,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: widget.isLoading == true || _isLoading
                                    ? SizedBox(
                                        width: 22,
                                        height: 22,
                                        child:
                                            CircularProgressIndicator.adaptive(
                                              strokeWidth: 1.5,
                                              strokeCap: StrokeCap.round,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                    backgroundColor,
                                                  ),
                                            ),
                                      )
                                    : TotemIcon(
                                        _sliderChevron,
                                        size: 18,
                                        color: backgroundColor,
                                        fillColor: true,
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Centers the slider label on the whole track, shifting it right only as far
/// as needed to clear the resting thumb. The label may use all the width right
/// of the thumb before it shrinks.
class _SliderLabelLayout extends SingleChildLayoutDelegate {
  const _SliderLabelLayout({required this.thumbEnd, required this.endInset});

  /// Distance from the track's left edge to the resting thumb's right edge.
  final double thumbEnd;
  final double endInset;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(0.0, constraints.maxWidth - thumbEnd - endInset);
    return BoxConstraints(maxWidth: maxWidth, maxHeight: constraints.maxHeight);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final centered = (size.width - childSize.width) / 2;
    final maxLeft = math.max(thumbEnd, size.width - endInset - childSize.width);
    return Offset(
      clampDouble(centered, thumbEnd, maxLeft),
      (size.height - childSize.height) / 2,
    );
  }

  @override
  bool shouldRelayout(_SliderLabelLayout oldDelegate) =>
      thumbEnd != oldDelegate.thumbEnd || endInset != oldDelegate.endInset;
}
