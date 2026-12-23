import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'session_direct_panel_provider.g.dart';

class SessionDirectPanelState {
  const SessionDirectPanelState({
    this.conversationId,
    this.openingConversation = false,
  });

  final String? conversationId;
  final bool openingConversation;

  SessionDirectPanelState copyWith({
    String? conversationId,
    bool? openingConversation,
    bool clearConversation = false,
  }) => SessionDirectPanelState(
    conversationId: clearConversation
        ? null
        : conversationId ?? this.conversationId,
    openingConversation: openingConversation ?? this.openingConversation,
  );
}

@riverpod
class SessionDirectPanel extends _$SessionDirectPanel {
  @override
  SessionDirectPanelState build() => const SessionDirectPanelState();

  void clearConversation() {
    state = state.copyWith(clearConversation: true);
  }

  void selectConversation(String conversationId) {
    state = state.copyWith(conversationId: conversationId);
  }

  Future<ConversationSummarySchema> openConversation(
    String recipientSlug,
  ) async {
    if (state.openingConversation) {
      throw StateError('A direct conversation is already being opened.');
    }
    state = state.copyWith(openingConversation: true);
    try {
      final conversation = await ref
          .read(messagesRepositoryProvider)
          .openConversation(recipientSlug);
      if (ref.mounted) state = state.copyWith(conversationId: conversation.id);
      return conversation;
    } finally {
      if (ref.mounted) state = state.copyWith(openingConversation: false);
    }
  }
}
