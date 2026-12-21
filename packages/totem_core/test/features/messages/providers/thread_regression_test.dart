import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _Repository implements MessagesRepository {
  List<Message> messages = [_message('initial')];
  Future<List<Message>> Function()? onRead;

  @override
  Future<({int count, List<Message> messages})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final result = await onRead?.call() ?? messages;
    return (count: result.length, messages: result);
  }

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => await onRead?.call() ?? messages;

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async => _message(text);

  @override
  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async => _message(text);

  @override
  Future<Message> deleteMessage(
    String conversationId,
    String messageId,
  ) async => _message(messageId);

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Message _message(String text) => Message(
  id: text,
  conversationId: 'conversation',
  senderId: 'sender',
  text: text,
  sentAt: DateTime(2024),
);

void main() {
  test(
    'late response from the previous account cannot replace current thread',
    () async {
      final repository = _Repository();
      final oldResponse = Completer<List<Message>>();
      repository.onRead = () => oldResponse.future;
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final oldLoad = container.read(provider.future);

      container.invalidate(provider);
      repository
        ..onRead = null
        ..messages = [_message('current account')];
      await container.read(provider.future);
      oldResponse.complete([_message('previous account')]);
      await oldLoad;

      check(
        container.read(provider).requireValue.single.text,
      ).equals('current account');
    },
  );

  test(
    '404 during refresh clears the previously loaded conversation',
    () async {
      final repository = _Repository();
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      repository.onRead = () async =>
          throw AppDataException('missing', code: 'HTTP_ERROR_404');

      await check(
        container.read(provider.notifier).refresh(),
      ).throws<AppDataException>();

      check(container.read(provider).requireValue).isEmpty();
    },
  );
}
