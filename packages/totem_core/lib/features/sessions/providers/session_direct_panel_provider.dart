import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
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
  Future<ConversationSummarySchema>? _openingConversation;

  @override
  SessionDirectPanelState build() {
    ref.listen(authControllerProvider, (previous, next) {
      if (previous?.user?.slug.value != next.user?.slug.value) {
        clearConversation();
      }
    });
    return const SessionDirectPanelState();
  }

  void clearConversation() {
    _openingConversation = null;
    state = state.copyWith(clearConversation: true, openingConversation: false);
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
