import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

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

class _MessagesRepository implements MessagesRepository {
  final edited = <String>[];
  final deleted = <String>[];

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
  }) async => MessagePageSchema(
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

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    edited.add('$messageId:$text');
    return MessageSchema(
      id: messageId,
      clientMessageId: messageId,
      conversationId: conversationId,
      senderId: 'me',
      text: text,
      sentAt: DateTime(2024),
    );
  }

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) async {
    deleted.add(messageId);
    return MessageSchema(
      id: messageId,
      clientMessageId: messageId,
      conversationId: conversationId,
      senderId: 'me',
      text: null,
      sentAt: DateTime(2024),
      deletedAt: Omittable(DateTime(2024)),
    );
  }

  @override
  Future<MessageSchema> sendMessage(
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
