import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';

import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'message_conversation_provider.g.dart';

@riverpod
Future<ConversationSummarySchema> messageConversation(
  Ref ref,
  String conversationId,
) async {
  final auth = ref.watch(
    authControllerProvider.select(
      (value) => (
        authenticated: value.status == AuthStatus.authenticated,
        account: value.user?.slug.value,
      ),
    ),
  );
  final account = auth.account;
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
  if (inboxItem != null) return inboxItem;

  return await ref
      .read(messagesRepositoryProvider)
      .getConversation(conversationId);
}
