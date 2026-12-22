import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'session_direct_panel_provider.g.dart';

class SessionDirectPanelState {
  const SessionDirectPanelState({
    this.recipients,
    this.conversation,
    this.loadingRecipients = false,
    this.openingConversation = false,
  });

  final List<RecipientSchema>? recipients;
  final ConversationSummarySchema? conversation;
  final bool loadingRecipients;
  final bool openingConversation;

  SessionDirectPanelState copyWith({
    List<RecipientSchema>? recipients,
    ConversationSummarySchema? conversation,
    bool? loadingRecipients,
    bool? openingConversation,
    bool clearRecipients = false,
    bool clearConversation = false,
  }) => SessionDirectPanelState(
    recipients: clearRecipients ? null : recipients ?? this.recipients,
    conversation: clearConversation ? null : conversation ?? this.conversation,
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

  Future<void> selectConversation(String conversationId) async {
    if (state.openingConversation) return;
    state = state.copyWith(openingConversation: true);
    try {
      final conversation = await ref
          .read(messagesRepositoryProvider)
          .getConversation(conversationId);
      if (ref.mounted) state = state.copyWith(conversation: conversation);
    } finally {
      if (ref.mounted) state = state.copyWith(openingConversation: false);
    }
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
      if (ref.mounted) state = state.copyWith(conversation: conversation);
      return conversation;
    } finally {
      if (ref.mounted) state = state.copyWith(openingConversation: false);
    }
  }
}
