import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository(this.messages);

  final List<Message> messages;
  final requestedConversationIds = <String>[];

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? beforeId,
  }) async {
    requestedConversationIds.add(conversationId);
    return messages;
  }

  @override
  Future<List<Conversation>> getConversations() async => [];

  @override
  Future<Message> sendMessage(String conversationId, String text) {
    throw UnimplementedError();
  }

  @override
  Future<void> markAsRead(String conversationId) async {}
}

Message _message(String id) => Message(
  id: id,
  conversationId: 'conversation',
  senderId: 'sender',
  text: id,
  sentAt: DateTime(2024),
);

void main() {
  test(
    'an active thread reloads when its repository dependency changes',
    () async {
      final originalRepository = _FakeMessagesRepository([
        _message('original'),
      ]);
      final replacementRepository = _FakeMessagesRepository([
        _message('replacement'),
      ]);
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(originalRepository),
        ],
      );
      addTearDown(container.dispose);

      final provider = threadProvider('conversation');
      final subscription = container.listen(provider, (previous, next) {});
      addTearDown(subscription.close);

      check(
        (await container.read(provider.future)).single.id,
      ).equals('original');

      container.updateOverrides([
        messagesRepositoryProvider.overrideWithValue(replacementRepository),
      ]);

      check(
        (await container.read(provider.future)).single.id,
      ).equals('replacement');
      check(
        originalRepository.requestedConversationIds,
      ).deepEquals(['conversation']);
      check(
        replacementRepository.requestedConversationIds,
      ).deepEquals(['conversation']);
    },
  );
}
