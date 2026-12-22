import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _Repository implements MessagesRepository {
  List<MessageSchema> messages = [_message('initial')];
  Future<List<MessageSchema>> Function()? onRead;
  int readCalls = 0;

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) => throw UnimplementedError();

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    readCalls++;
    final items = await onRead?.call() ?? messages;
    return MessagePageSchema(count: items.length, items: items);
  }

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async => _message(text);

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async => _message(text);

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) async => _message(messageId);

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MessageSchema _message(String text) => MessageSchema(
  id: text,
  conversationId: 'conversation',
  senderId: 'sender',
  text: text,
  sentAt: DateTime(2024),
  clientMessageId: text,
);

void main() {
  test(
    'late response from the previous account cannot replace current thread',
    () async {
      final repository = _Repository();
      final oldResponse = Completer<List<MessageSchema>>();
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
    '404 during initial load revokes the thread without publishing data',
    () async {
      final repository = _Repository()
        ..onRead = () async =>
            throw AppDataException('missing', code: 'HTTP_ERROR_404');
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final failed = Completer<Object>();
      final subscription = container.listen(provider, (_, state) {
        if (state.hasError) failed.complete(state.error!);
      });
      addTearDown(subscription.close);

      check(await failed.future).isA<AppDataException>();

      check(container.read(provider).hasError).isTrue();
      check(container.read(provider.notifier).isRevoked).isTrue();
      await container.read(provider.notifier).refresh();
      check(repository.readCalls).equals(1);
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
