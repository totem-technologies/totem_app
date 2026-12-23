import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'session_direct_panel_provider.g.dart';

class SessionDirectPanelState {
  const SessionDirectPanelState({
    this.recipients,
    this.conversationId,
    this.loadingRecipients = false,
    this.openingConversation = false,
  });

  final List<RecipientSchema>? recipients;
  final String? conversationId;
  final bool loadingRecipients;
  final bool openingConversation;

  SessionDirectPanelState copyWith({
    List<RecipientSchema>? recipients,
    String? conversationId,
    bool? loadingRecipients,
    bool? openingConversation,
    bool clearRecipients = false,
    bool clearConversation = false,
  }) => SessionDirectPanelState(
    recipients: clearRecipients ? null : recipients ?? this.recipients,
    conversationId: clearConversation
        ? null
        : conversationId ?? this.conversationId,
    loadingRecipients: loadingRecipients ?? this.loadingRecipients,
    openingConversation: openingConversation ?? this.openingConversation,
  );
}

@riverpod
class SessionDirectPanel extends _$SessionDirectPanel {
  @override
  SessionDirectPanelState build() => const SessionDirectPanelState();

  Future<void> loadRecipients() async {
    if (state.loadingRecipients) return;
    state = state.copyWith(loadingRecipients: true);
    try {
      final page = await ref.read(messagesRepositoryProvider).getRecipients();
      if (ref.mounted) state = state.copyWith(recipients: page.items);
    } finally {
      if (ref.mounted) state = state.copyWith(loadingRecipients: false);
    }
  }

  void clearRecipients() {
    state = state.copyWith(clearRecipients: true);
  }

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
