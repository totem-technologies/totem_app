import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'session_direct_chat_provider.g.dart';

class SessionDirectChatState {
  const SessionDirectChatState({
    this.conversationId,
    this.openingConversation = false,
    this.rememberedConversationId,
    this.rememberedAccountSlug,
  });

  final String? conversationId;
  final bool openingConversation;
  final String? rememberedConversationId;
  final String? rememberedAccountSlug;

  SessionDirectChatState copyWith({
    String? conversationId,
    bool? openingConversation,
    String? rememberedConversationId,
    String? rememberedAccountSlug,
    bool clearConversation = false,
    bool clearRememberedConversation = false,
  }) => SessionDirectChatState(
    conversationId: clearConversation
        ? null
        : conversationId ?? this.conversationId,
    openingConversation: openingConversation ?? this.openingConversation,
    rememberedConversationId: clearRememberedConversation
        ? null
        : rememberedConversationId ?? this.rememberedConversationId,
    rememberedAccountSlug: clearRememberedConversation
        ? null
        : rememberedAccountSlug ?? this.rememberedAccountSlug,
  );
}

@Riverpod(keepAlive: true)
class SessionDirectChat extends _$SessionDirectChat {
  Future<ConversationSummarySchema>? _openingConversation;

  @override
  SessionDirectChatState build(String sessionSlug) {
    ref.listen(authControllerProvider, (previous, next) {
      if (previous?.user?.slug.value != next.user?.slug.value) {
        _openingConversation = null;
        state = const SessionDirectChatState();
      }
    });
    return const SessionDirectChatState();
  }

  void rememberDirectConversation(String accountSlug, String conversationId) {
    state = state.copyWith(
      rememberedAccountSlug: accountSlug,
      rememberedConversationId: conversationId,
    );
  }

  void clearRememberedDirectConversation() {
    state = state.copyWith(clearRememberedConversation: true);
  }

  void clearConversation() {
    _openingConversation = null;
    state = state.copyWith(clearConversation: true, openingConversation: false);
  }

  void returnToPeople() {
    state = state.copyWith(clearConversation: true);
  }

  void selectConversation(String conversationId) {
    state = state.copyWith(conversationId: conversationId);
  }

  Future<ConversationSummarySchema> openConversation(String recipientSlug) {
    if (_openingConversation != null) {
      throw StateError('A direct conversation is already being opened.');
    }
    final accountSlug = ref.read(authControllerProvider).user?.slug.value;
    final request = ref
        .read(messagesRepositoryProvider)
        .openConversation(recipientSlug);
    _openingConversation = request;
    state = state.copyWith(openingConversation: true);
    return _completeOpening(request, accountSlug);
  }

  Future<ConversationSummarySchema> _completeOpening(
    Future<ConversationSummarySchema> request,
    String? accountSlug,
  ) async {
    try {
      final conversation = await request;
      if (!ref.mounted) return conversation;

      final currentAccount = ref.read(authControllerProvider).user?.slug.value;
      if (identical(_openingConversation, request) &&
          currentAccount == accountSlug) {
        state = state.copyWith(conversationId: conversation.id);
      }
      return conversation;
    } finally {
      if (ref.mounted && identical(_openingConversation, request)) {
        _openingConversation = null;
        state = state.copyWith(openingConversation: false);
      }
    }
  }
}
