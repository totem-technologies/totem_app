import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/presentation/session_device_effects.dart';
import 'package:totem_core/features/sessions/presentation/session_environment_effects.dart';
import 'package:totem_core/features/sessions/presentation/session_status_effects.dart';
import 'package:totem_core/features/sessions/providers/emoji_reactions_provider.dart';
import 'package:totem_core/features/sessions/providers/session_cues_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/emoji_bar.dart';
import 'package:totem_core/shared/utils.dart';
import 'package:totem_core/shared/widgets/notifications.dart';

/// One notification queue preserves precedence across independent effect owners.
class SessionPresentationEffects extends ConsumerStatefulWidget {
  const SessionPresentationEffects({
    required this.now,
    required this.child,
    super.key,
  });
  final ValueGetter<DateTime> now;
  final Widget child;
  @override
  ConsumerState<SessionPresentationEffects> createState() =>
      _SessionPresentationEffectsState();
}

class _SessionPresentationEffectsState
    extends ConsumerState<SessionPresentationEffects> {
  final _notifications = NotificationController();
  @override
  void dispose() {
    _notifications.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(currentSessionProvider);
    ref.listen(currentSessionProvider, (previous, next) {
      if (!identical(previous, next)) {
        _notifications.dismissAll(immediate: true);
      }
    });
    final cues = ref.read(sessionCuesServiceProvider);
    ref.listen(resolveCurrentScreenProvider, (previous, next) {
      if (previous != RoomScreen.receiving && next == RoomScreen.receiving) {
        cues.playTotemReceivedCue();
      }
    });
    ref.listen(roomStatusProvider, (previous, next) {
      if ((previous == RoomStatus.waitingRoom && next == RoomStatus.active) ||
          (previous == RoomStatus.active && next == RoomStatus.ended)) {
        cues.playSessionTransitionCue();
      }
    });
    return SessionReactionPresentation(
      child: SessionStatusEffects(
        key: ObjectKey(session),
        notifications: _notifications,
        now: widget.now,
        child: SessionDeviceEffects(
          notifications: _notifications,
          child: SessionEnvironmentEffects(
            notifications: _notifications,
            child: SessionActionFeedbackEffects(
              notifications: _notifications,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class SessionReactionPresentation extends ConsumerStatefulWidget {
  const SessionReactionPresentation({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SessionReactionPresentation> createState() =>
      _SessionReactionPresentationState();
}

class _SessionReactionPresentationState
    extends ConsumerState<SessionReactionPresentation> {
  final _pendingReactions =
      <SessionEmojiReaction, void Function(SessionEmojiReaction)>{};

  @override
  void dispose() {
    final pending = Map.of(_pendingReactions);
    _pendingReactions.clear();
    scheduleMicrotask(() {
      for (final entry in pending.entries) {
        entry.value(entry.key);
      }
    });
    super.dispose();
  }

  Future<void> _displayReaction(
    SessionEmojiReaction reaction,
    bool listening,
  ) async {
    final reactions = ref.read(emojiReactionsProvider.notifier);
    if (isAppHidden()) {
      reactions.remove(reaction);
      return;
    }

    reactions.markDisplayed(reaction);
    _pendingReactions[reaction] = reactions.remove;
    try {
      await Future.wait([
        presentEmojiReaction(
          context,
          reaction.emoji,
          overlayKey: emojiReactionOverlayKey,
          isInListeningTurnScreen: listening,
        ),
        Future<void>.delayed(const Duration(seconds: 4)),
      ]);
    } finally {
      _pendingReactions.remove(reaction);
      if (mounted) reactions.remove(reaction);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(emojiReactionsProvider, (_, next) {
      if (!mounted) return;
      final listening =
          ref.read(resolveCurrentScreenProvider) == RoomScreen.listening;
      for (final reaction in next.where((reaction) => !reaction.displayed)) {
        unawaited(_displayReaction(reaction, listening));
      }
    });
    return widget.child;
  }
}
