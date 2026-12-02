import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

const _minimumButtonWidth = 64.0;
const _buttonIconSize = 20.0;
const _buttonIconGap = 8.0;
const _buttonBorderWidth = 1.0;

/// Keeper's queue indicator. The host supplies the current waiting count and
/// opens the admission surface; this control never owns the queue.
class SessionWaitingQueueButton extends StatelessWidget {
  const SessionWaitingQueueButton({
    required this.count,
    super.key,
    this.label,
    this.onPressed,
    this.compact = false,
  });

  final int count;
  final String? label;
  final VoidCallback? onPressed;
  final bool compact;

  static double preferredWidth(BuildContext context, {required String label}) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: SessionButtonStyle.compactLabel),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final textWidth = painter.width;
    final padding = SessionButtonStyle.compactPadding
        .resolve(Directionality.of(context))
        .horizontal;
    painter.dispose();

    return math.max(
      _minimumButtonWidth,
      padding + _buttonIconSize + _buttonIconGap + textWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (count <= 0 && label == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: SessionButtonStyle.outlined(
        compact: compact,
        backgroundColor: AppTheme.cream,
        foregroundColor: AppTheme.slate,
        side: BorderSide(
          width: _buttonBorderWidth,
          color: AppTheme.slate.withValues(alpha: 0.2),
        ),
        // A status chip rather than an action, so it stays a pill.
        shape: const StadiumBorder(),
      ),
      icon: const Icon(Icons.people_outline, size: _buttonIconSize),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label ?? (count == 1 ? '1 person waiting' : '$count people waiting'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
