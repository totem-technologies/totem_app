import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/features/sessions/models/session_emoji_reaction.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_reaction_buffer.dart';

export 'package:totem_core/features/sessions/models/session_emoji_reaction.dart';

part 'emoji_reactions_provider.g.dart';

final emojiReactionClockProvider = Provider<ValueGetter<DateTime>>(
  (ref) => DateTime.timestamp,
);

@Riverpod(dependencies: [currentSession, currentSessionRuntime])
class EmojiReactions extends _$EmojiReactions {
  late SessionReactionBuffer _buffer;
  @override
  List<SessionEmojiReaction> build() {
    final owned = ref.watch(currentSessionRuntimeProvider)?.reactionBuffer;
    final buffer = _buffer =
        owned ??
        SessionReactionBuffer(now: ref.read(emojiReactionClockProvider));
    void update() {
      if (ref.mounted) state = buffer.reactions;
    }

    buffer.addListener(update);
    ref.onDispose(() {
      buffer.removeListener(update);
      if (owned == null) buffer.dispose();
    });
    return buffer.reactions;
  }

  Future<bool> emitIncomingReaction(String identity, String emoji) =>
      _buffer.emitIncomingReaction(identity, emoji);

  void markDisplayed(SessionEmojiReaction reaction) {
    _buffer.markDisplayed(reaction);
  }

  void remove(SessionEmojiReaction reaction) {
    _buffer.remove(reaction);
  }

  void clear() {
    _buffer.clear();
  }
}

@Riverpod(dependencies: [EmojiReactions])
List<String> participantEmojis(Ref ref, String participantIdentity) {
  return ref.watch(
    emojiReactionsProvider.select(
      (reactions) => reactions
          .where((entry) => entry.userIdentity == participantIdentity)
          .map((e) => e.emoji)
          .toList(),
    ),
  );
}
