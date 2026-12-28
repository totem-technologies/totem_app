import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        PipelineOwner,
        RenderAbstractViewport,
        RenderProxyBox;
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// Sent / received bubble used by DMs and in-call session chat.
///
/// Own messages use the mauve fill + tail on the trailing corner; received
/// messages use a bordered cream card with the tail on the leading corner.
class MessageBubble extends StatefulWidget {
  const MessageBubble({
    required this.text,
    required this.timestamp,
    required this.isOwn,
    this.action,
    this.edited = false,
    this.deleted = false,
    this.actionOpen = false,
    this.actionSuppressed = false,
    this.onActionHoverChanged,
    this.onLongPress,
    this.onSecondaryTap,
    super.key,
  });

  final String text;
  final String timestamp;
  final bool isOwn;
  final Widget? action;
  final bool edited;
  final bool deleted;
  final bool actionOpen;
  final bool actionSuppressed;
  final ValueChanged<bool>? onActionHoverChanged;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  static const double _ownMaxWidthFactor = 0.84;
  static const double _receivedMaxWidthFactor = 0.86;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  static final _actionPattern = RegExp(
    r'https?://[^\s<]+|[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}|(?:\+?\d[\d\s().-]{5,}\d)',
    caseSensitive: false,
  );
  static final _trailingPunctuation = RegExp(r'[.,!?;:]+$');

  late List<_MessageAction> _actions;
  late List<TapGestureRecognizer> _recognizers;
  bool _hovered = false;
  bool _actionFocused = false;
  bool _hasTextSelection = false;

  @override
  void initState() {
    super.initState();
    _createRecognizers();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text && oldWidget.deleted == widget.deleted) {
      return;
    }
    _hasTextSelection = false;
    _disposeRecognizers();
    _createRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _createRecognizers() {
    _actions = widget.deleted ? [] : _actionsFor(widget.text);
    _recognizers = [
      for (final action in _actions)
        TapGestureRecognizer()..onTap = () => unawaited(launchUrl(action.uri)),
    ];
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
  }

  List<_MessageAction> _actionsFor(String text) {
    return [
      for (final match in _actionPattern.allMatches(text)) ?_actionFor(match),
    ];
  }

  _MessageAction? _actionFor(RegExpMatch match) {
    final rawText = match.group(0)!;
    var displayText = rawText.replaceFirst(_trailingPunctuation, '');
    if (displayText.toLowerCase().startsWith('http')) {
      const delimiters = {')': '(', ']': '[', '}': '{'};
      while (displayText.isNotEmpty) {
        final last = displayText[displayText.length - 1];
        final opening = delimiters[last];
        final unmatched =
            opening != null &&
            last.allMatches(displayText).length >
                opening.allMatches(displayText).length;
        if (!unmatched && !'''.,!?;:'"'''.contains(last)) break;
        displayText = displayText.substring(0, displayText.length - 1);
      }
    }
    if (displayText.isEmpty) return null;

    final uri = switch (displayText) {
      final value
          when RegExp('https?://', caseSensitive: false).hasMatch(value) =>
        Uri.tryParse(value),
      final value when value.contains('@') => Uri(
        scheme: 'mailto',
        path: value,
      ),
      final value => _phoneUri(value),
    };
    if (uri == null ||
        (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isEmpty) {
      return null;
    }

    return _MessageAction(start: match.start, text: displayText, uri: uri);
  }

  Uri? _phoneUri(String value) {
    final number = value.replaceAll(RegExp(r'[^+\d]'), '');
    final digitCount = number.replaceAll('+', '').length;
    return digitCount >= 7 ? Uri.parse('tel:$number') : null;
  }

  List<InlineSpan> _messageSpans() {
    final messageStyle = TextStyle(
      color: widget.deleted
          ? AppTheme.textMuted
          : widget.isOwn
          ? AppTheme.messagePurpleText
          : AppTheme.slate,
      fontSize: 16,
      height: 1.5,
      fontWeight: FontWeight.w400,
      fontStyle: widget.deleted ? FontStyle.italic : null,
    );
    final linkColor = widget.isOwn ? AppTheme.messagePurple : AppTheme.mauve;
    final linkStyle = messageStyle.copyWith(
      color: linkColor,
      decoration: TextDecoration.underline,
      decorationColor: linkColor,
    );
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (var index = 0; index < _actions.length; index++) {
      final action = _actions[index];
      if (action.start > cursor) {
        spans.add(
          TextSpan(
            text: widget.text.substring(cursor, action.start),
            style: messageStyle,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: action.text,
          style: linkStyle,
          // TODO(totem): Use LinkSpan when available
          // https://github.com/flutter/flutter/issues/91600
          recognizer: _recognizers[index],
          mouseCursor: SystemMouseCursors.click,
        ),
      );
      cursor = action.start + action.text.length;
    }

    if (cursor < widget.text.length) {
      spans.add(
        TextSpan(text: widget.text.substring(cursor), style: messageStyle),
      );
    }
    if (widget.deleted) {
      return [
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SelectionContainer.disabled(
            child: Text(widget.text, style: messageStyle),
          ),
        ),
      ];
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: widget.text, style: messageStyle));
    }
    if (widget.edited) {
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SelectionContainer.disabled(
            child: Text(
              ' (edited)',
              style: messageStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        ),
      );
    }
    return spans;
  }

  Widget _footer() {
    return Text(
      widget.timestamp,
      textAlign: TextAlign.end,
      style: TextStyle(
        color: widget.isOwn ? AppTheme.messagePurple : AppTheme.textMuted,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.isOwn
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxBubbleWidth =
              constraints.maxWidth *
              (widget.isOwn
                  ? MessageBubble._ownMaxWidthFactor
                  : MessageBubble._receivedMaxWidthFactor);

          final bubble = ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxBubbleWidth),
            child: IntrinsicWidth(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.isOwn
                      ? AppTheme.messagePurpleBg
                      : AppTheme.surfaceCard,
                  border: widget.isOwn
                      ? null
                      : Border.all(color: AppTheme.divider, width: 1),
                  borderRadius: widget.isOwn
                      ? const BorderRadius.only(
                          topLeft: Radius.circular(18),
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(18),
                          bottomRight: Radius.circular(4.5),
                        )
                      : const BorderRadius.only(
                          topLeft: Radius.circular(18),
                          topRight: Radius.circular(18),
                          bottomRight: Radius.circular(18),
                          bottomLeft: Radius.circular(5),
                        ),
                ),
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 14,
                    vertical: widget.isOwn ? 4.5 : 8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Keep selection scoped to one bubble. A chat-wide
                      // SelectionArea recomposites Safari HTML video views.
                      SelectionArea(
                        onSelectionChanged: (selection) {
                          _hasTextSelection =
                              selection?.plainText.isNotEmpty ?? false;
                        },
                        child: Text.rich(
                          TextSpan(children: _messageSpans()),
                          textWidthBasis: TextWidthBasis.longestLine,
                        ),
                      ),
                      SizedBox(height: widget.isOwn ? 11 : 5),
                      _footer(),
                    ],
                  ),
                ),
              ),
            ),
          );
          final action = widget.action;
          final onLongPress = widget.onLongPress;
          final onSecondaryTap = widget.onSecondaryTap;
          final pressableBubble = Semantics(
            onLongPress: onLongPress,
            child: Listener(
              onPointerDown: (event) {
                if (event.kind == PointerDeviceKind.mouse &&
                    (event.buttons & kSecondaryButton) != 0 &&
                    !_hasTextSelection) {
                  onSecondaryTap?.call();
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                child: onLongPress == null
                    ? bubble
                    : Stack(
                        children: [
                          bubble,
                          // Give touch long presses priority without blocking selection.
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              supportedDevices: const {
                                PointerDeviceKind.touch,
                                PointerDeviceKind.stylus,
                              },
                              excludeFromSemantics: true,
                              onLongPress: onLongPress,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
          if (action == null) return pressableBubble;
          final showAction =
              !widget.actionSuppressed &&
              (widget.actionOpen || _hovered || _actionFocused);
          return MouseRegion(
            onEnter: (event) {
              if (event.kind == PointerDeviceKind.mouse) {
                setState(() => _hovered = true);
                widget.onActionHoverChanged?.call(true);
              }
            },
            onExit: (event) {
              if (event.kind == PointerDeviceKind.mouse) {
                setState(() => _hovered = false);
                widget.onActionHoverChanged?.call(false);
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                _VisibleBubbleAction(
                  position: Scrollable.maybeOf(
                    context,
                    axis: Axis.vertical,
                  )?.position,
                  child: Focus(
                    onFocusChange: (focused) =>
                        setState(() => _actionFocused = focused),
                    child: IgnorePointer(
                      ignoring: !showAction,
                      child: AnimatedOpacity(
                        opacity: showAction ? 1 : 0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 120),
                        curve: Curves.easeOut,
                        child: action,
                      ),
                    ),
                  ),
                ),
                Flexible(child: pressableBubble),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VisibleBubbleAction extends SingleChildRenderObjectWidget {
  const _VisibleBubbleAction({required this.position, required super.child});

  final ScrollPosition? position;

  @override
  _RenderVisibleBubbleAction createRenderObject(BuildContext context) =>
      _RenderVisibleBubbleAction(position);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVisibleBubbleAction renderObject,
  ) {
    renderObject.updatePosition(position);
  }
}

class _RenderVisibleBubbleAction extends RenderProxyBox {
  _RenderVisibleBubbleAction(this._position);

  ScrollPosition? _position;
  void updatePosition(ScrollPosition? value) {
    if (identical(value, _position)) return;
    if (attached) _position?.removeListener(_onScroll);
    _position = value;
    if (attached) _position?.addListener(_onScroll);
    _onScroll();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(_onScroll);
  }

  @override
  void detach() {
    _position?.removeListener(_onScroll);
    super.detach();
  }

  void _onScroll() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  // The row has been positioned by the sliver when painting or mapping its
  // coordinates to the overlay. Use the same offset for paint and hit testing.
  Offset get _translation {
    final row = parent;
    if (row is! RenderBox || !row.hasSize || !hasSize) return Offset.zero;
    final viewport = RenderAbstractViewport.maybeOf(row);
    if (viewport == null) return Offset.zero;
    final bounds = Offset.zero & row.size;
    final visible = bounds.intersect(
      MatrixUtils.transformRect(
        viewport.getTransformTo(row),
        viewport.paintBounds,
      ),
    );
    final limit = (row.size.height - size.height) / 2;
    if (visible.isEmpty || !visible.isFinite || limit <= 0) return Offset.zero;
    return Offset(
      0,
      (visible.center.dy - bounds.center.dy).clamp(-limit, limit),
    );
  }

  @override
  Rect get paintBounds => super.paintBounds.shift(_translation);

  @override
  void paint(PaintingContext context, Offset offset) =>
      super.paint(context, offset + _translation);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: _translation,
        position: position,
        hitTest: (result, position) =>
            super.hitTest(result, position: position),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final offset = _translation;
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }
}

class _MessageAction {
  const _MessageAction({
    required this.start,
    required this.text,
    required this.uri,
  });

  final int start;
  final String text;
  final Uri uri;
}
