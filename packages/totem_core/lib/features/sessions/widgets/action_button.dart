import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/widgets/session_control_breadcrumbs.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

typedef OnActionPerformed = AsyncValueGetter<bool>;

/// Standard pill action button for the pre-join Join card and the in-session
/// transition cards (Pass, Receive, Start). Same on every platform.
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
    this.breadcrumbControl,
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
  final String? breadcrumbControl;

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

    final control = widget.breadcrumbControl;
    final success = control == null
        ? await widget.onActionCompleted()
        : await SessionControlBreadcrumbs.run(
            control,
            widget.onActionCompleted,
          );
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
    final control = widget.breadcrumbControl;

    final radius = BorderRadius.circular(widget.height / 2);
    final onPressed = (!widget.enabled || effectiveLoading) ? null : _onPressed;
    final material = Material(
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
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 24),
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
                    style: (widget.labelStyle ?? SessionButtonStyle.heroLabel)
                        .copyWith(color: foregroundColor),
                  ),
          ),
        ),
      ),
    );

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
            child: control == null
                ? material
                : Listener(
                    onPointerDown: (_) => SessionControlBreadcrumbs.pointer(
                      control,
                      enabled: widget.enabled && !effectiveLoading,
                    ),
                    child: material,
                  ),
          ),
        ),
      ),
    );
  }
}
