import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

part 'session_chat_provider.g.dart';

/// Read-only projection; messages live only in SessionChatService.
@riverpod
Stream<List<SessionChatMessage>> sessionChatMessages(
  Ref ref,
  SessionController session,
) {
  return ref.watch(sessionRuntimeProvider(session)).chat!.messageSnapshots;
}

/// Unread thread snapshots from the chat service owned by [session].
@riverpod
Stream<List<String?>> sessionChatUnreadSnapshots(
  Ref ref,
  SessionController session,
) {
  return ref.watch(sessionRuntimeProvider(session)).chat!.unreadSnapshots;
}
