import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

class _MessagesRepository implements MessagesRepository {
  bool failNextSend = true;
  Completer<void>? sendGate;
  final sent = <String>[];

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => const [];

  @override
  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final messages = await getMessages(
      conversationId,
      page: page,
      perPage: perPage,
    );
    return (messages: messages, count: messages.length);
  }

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    sent.add(text);
    await sendGate?.future;
    if (failNextSend) {
      failNextSend = false;
      throw StateError('offline');
    }
    return Message(
      id: 'sent',
      conversationId: conversationId,
      senderId: 'me',
      text: text,
      clientMessageId: clientMessageId,
      sentAt: DateTime(2024),
      isOwn: true,
    );
  }

  @override
  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async => throw UnimplementedError();

  @override
  Future<Message> deleteMessage(
    String conversationId,
    String messageId,
  ) async => throw UnimplementedError();

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('failed send clears the composer and retries only that message', (
    tester,
  ) async {
    final repository = _MessagesRepository()..sendGate = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: true,
            ),
          ),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextFormField), 'hello');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-input-send')));
    await tester.pump();

    check(repository.sent).deepEquals(['hello']);
    check(tester.widgetList(find.text('Sending…')).length).equals(1);
    check(tester.widgetList(find.text('Retry')).length).equals(0);

    repository.sendGate!.complete();
    await tester.pump();
    await tester.pump();
    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
    ).equals('');
    check(tester.widgetList(find.text('hello')).length).equals(1);
    check(tester.widgetList(find.text('Sending…')).length).equals(0);
    check(tester.widgetList(find.text('Retry')).length).equals(1);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();

    check(repository.sent).deepEquals(['hello', 'hello']);
    check(tester.widgetList(find.text('hello')).length).equals(1);
    check(tester.widgetList(find.text('Retry')).length).equals(0);
  });
}
