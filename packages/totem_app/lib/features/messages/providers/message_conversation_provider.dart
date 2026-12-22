import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'message_conversation_provider.g.dart';

@riverpod
Future<ConversationSummarySchema> messageConversation(
  Ref ref,
  String conversationId,
) => ref.read(messagesRepositoryProvider).getConversation(conversationId);
