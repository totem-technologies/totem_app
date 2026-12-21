import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

class _MessagesRepository implements MessagesRepository {
  final edited = <String>[];
  final deleted = <String>[];

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => [
    Message(
      id: 'own-message',
      conversationId: conversationId,
      senderId: null,
      text: 'Earlier message',
      sentAt: DateTime(2024),
      isOwn: true,
    ),
  ];

  @override
  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => (messages: await getMessages(conversationId), count: 1);

  @override
  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    edited.add('$messageId:$text');
    return Message(
      id: messageId,
      conversationId: conversationId,
      senderId: null,
      text: text,
      sentAt: DateTime(2024),
      isOwn: true,
    );
  }

  @override
  Future<Message> deleteMessage(String conversationId, String messageId) async {
    deleted.add(messageId);
    return Message(
      id: messageId,
      conversationId: conversationId,
      senderId: null,
      text: null,
      sentAt: DateTime(2024),
      deletedAt: DateTime(2024),
      isOwn: true,
    );
  }

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) => throw StateError('Read-only thread must not send');

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('read-only history keeps own edit and delete actions available', (
    tester,
  ) async {
    final repository = _MessagesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: false,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();

    check(find.text('Earlier message').evaluate().length).equals(1);
    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
    ).isFalse();

    final history = find.text('Earlier message');
    await tester.ensureVisible(history);
    await tester.longPressAt(tester.getCenter(history));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      'Updated history',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    check(repository.edited).deepEquals(['own-message:Updated history']);
    final updatedHistory = find.text('Updated history');
    check(updatedHistory.evaluate().length).equals(1);
    await tester.ensureVisible(updatedHistory);
    await tester.longPressAt(tester.getCenter(updatedHistory));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    check(repository.deleted).deepEquals(['own-message']);
    check(find.text('Message deleted').evaluate().length).equals(1);
  });
}
