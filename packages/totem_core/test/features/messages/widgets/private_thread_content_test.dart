import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import '../messages_repository_fake.dart';

class _AuthController extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(
    user: UserSchema(
      isMessagingKeeper: false,
      profileAvatarType: ProfileAvatarTypeEnum.td,
      circleCount: 0,
      email: 'me@example.com',
      dateCreated: DateTime(2024),
      slug: const Omittable('me'),
    ),
  );

  @override
  bool get isAuthenticated => true;
  @override
  UserSchema? get user => state.user;
  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();
  @override
  Future<void> checkExistingAuth() async {}
  @override
  Future<void> deleteAccount() async {}
  @override
  Future<void> logout() async {}
}

void main() {
  testWidgets('failed send clears the composer and retries only that message', (
    tester,
  ) async {
    final sendGate = Completer<void>();
    var failNextSend = true;
    final repository = FakeMessagesRepository()
      ..onSend = (conversationId, text, clientMessageId) async {
        await sendGate.future;
        if (failNextSend) {
          failNextSend = false;
          throw StateError('offline');
        }
        return MessageSchema(
          id: 'sent',
          conversationId: conversationId,
          senderId: 'me',
          text: text,
          clientMessageId: clientMessageId ?? text,
          sentAt: DateTime(2024),
        );
      };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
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

    check(
      repository.sent.map((message) => message.text).toList(),
    ).deepEquals(['hello']);
    check(tester.widgetList(find.text('Sending…')).length).equals(1);
    check(tester.widgetList(find.text('Retry')).length).equals(0);

    sendGate.complete();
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

    check(
      repository.sent.map((message) => message.text).toList(),
    ).deepEquals(['hello', 'hello']);
    check(tester.widgetList(find.text('hello')).length).equals(1);
    check(tester.widgetList(find.text('Retry')).length).equals(0);
  });

  testWidgets('read-only history keeps own edit and delete actions available', (
    tester,
  ) async {
    final repository = FakeMessagesRepository()
      ..onRead = (conversationId, _) async => MessagePageSchema(
        count: 1,
        items: [
          MessageSchema(
            id: 'own-message',
            clientMessageId: 'own-message',
            conversationId: conversationId,
            senderId: 'me',
            text: 'Earlier message',
            sentAt: DateTime(2024),
          ),
        ],
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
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
