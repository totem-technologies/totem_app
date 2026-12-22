import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';

part 'conversations_provider.g.dart';

@riverpod
List<ConversationSummarySchema> conversations(Ref ref) {
  final account = ref.watch(authControllerProvider).user?.slug.value;
  if (account == null) return const [];
  return ref.watch(inboxUnreadProvider(account)).items;
}
