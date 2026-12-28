import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'message_conversation_provider.g.dart';

@riverpod
class MessageConversation extends _$MessageConversation {
  String? _loadedAccount;

  @override
  Future<ConversationSummarySchema> build(String conversationId) async {
    final auth = ref.watch(
      authControllerProvider.select(
        (value) => (
          authenticated: value.status == AuthStatus.authenticated,
          account: value.user?.slug.value,
        ),
      ),
    );
    final account = auth.account;
    if (_loadedAccount != null && _loadedAccount != account) {
      state = const AsyncLoading();
    }
    _loadedAccount = account;
    if (!auth.authenticated || account == null) {
      throw StateError('Authentication is required to load a conversation.');
    }

    final inboxItem = ref.watch(
      inboxUnreadProvider(account).select(
        (inbox) => inbox.items
            .where((conversation) => conversation.id == conversationId)
            .firstOrNull,
      ),
    );
    final cache = ref.read(messageCacheProvider);
    final cached =
        inboxItem ?? await cache.readConversation(account, conversationId);
    if (cached != null && _isCurrentAccount(account)) {
      state = AsyncData(_withoutSendPermission(cached));
      if (inboxItem != null) {
        unawaited(
          cache
              .writeConversation(account, inboxItem)
              .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        );
      }
    }
    if (!_isCurrentAccount(account)) {
      throw StateError(
        'Authentication changed while loading the conversation.',
      );
    }

    try {
      final conversation = await ref
          .read(messagesRepositoryProvider)
          .getConversation(conversationId);
      if (!_isCurrentAccount(account)) {
        throw StateError(
          'Authentication changed while loading the conversation.',
        );
      }
      unawaited(
        cache
            .writeConversation(account, conversation)
            .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      );
      return conversation;
    } catch (error) {
      if (_isConversationRevocation(error)) {
        await cache.clearAccount(account);
        rethrow;
      }
      if (cached != null &&
          _isNetworkFailure(error) &&
          _isCurrentAccount(account)) {
        return _withoutSendPermission(cached);
      }
      rethrow;
    }
  }

  bool _isCurrentAccount(String account) =>
      ref.mounted &&
      ref.read(authControllerProvider).user?.slug.value == account;
}

ConversationSummarySchema _withoutSendPermission(
  ConversationSummarySchema conversation,
) => ConversationSummarySchema(
  id: conversation.id,
  peer: conversation.peer,
  lastMessage: conversation.lastMessage,
  latestActivityAt: conversation.latestActivityAt,
  historyUpdatedAt: conversation.historyUpdatedAt,
  isUnread: conversation.isUnread,
  canSend: false,
);

bool _isNetworkFailure(Object error) => switch (error) {
  AppNetworkException(code: null) => true,
  AppNetworkException(code: 'NO_CONNECTION' || 'TIMEOUT' || 'NETWORK_ERROR') =>
    true,
  _ => false,
};

bool _isConversationRevocation(Object error) => switch (error) {
  AppAuthException(
    code: 'UNAUTHENTICATED' || 'FORBIDDEN' || 'FORBIDDEN (403)',
  ) =>
    true,
  AppDataException(
    code: 'HTTP_ERROR_401' || 'HTTP_ERROR_403' || 'HTTP_ERROR_404',
  ) =>
    true,
  AppNetworkException(
    code: 'HTTP_ERROR_401' || 'HTTP_ERROR_403' || 'HTTP_ERROR_404',
  ) =>
    true,
  ApiError<dynamic, dynamic>(statusCode: 401 || 403 || 404) => true,
  _ => false,
};
