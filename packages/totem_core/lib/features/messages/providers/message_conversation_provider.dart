import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';

import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'message_conversation_provider.g.dart';

@riverpod
Future<ConversationSummarySchema> messageConversation(
  Ref ref,
  String conversationId,
) async {
  ref.watch(authControllerProvider);
  final inboxItem = ref
      .watch(conversationsProvider)
      .where((conversation) => conversation.id == conversationId)
      .firstOrNull;
  if (inboxItem != null) return inboxItem;

  return await ref
      .read(messagesRepositoryProvider)
      .getConversation(conversationId);
}
