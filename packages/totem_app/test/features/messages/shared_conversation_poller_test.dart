import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/messages/shared_conversation_poller.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/models/message.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import '../auth/controllers/auth_test_support.dart';

class _AuthController extends AuthController {
  @override
  AuthState build() =>
      AuthState.authenticated(user: testUserSchema(slug: 'first-account'));

  void switchAccount(String slug) {
    state = AuthState.authenticated(user: testUserSchema(slug: slug));
  }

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
  final pendingRefresh = Completer<({List<Message> messages, int count})>();
  final readConversationIds = <String>[];
  int messagePageCalls = 0;

  @override
  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) {
    messagePageCalls++;
    if (messagePageCalls == 2) return pendingRefresh.future;
    return Future.value((messages: <Message>[], count: 0));
  }

  @override
  Future<void> markAsRead(String conversationId) async {
    readConversationIds.add(conversationId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'old refresh cannot mark the switched account conversation read',
    (tester) async {
      final auth = _AuthController();
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SharedConversationPoller(
              conversationId: 'conversation',
              child: SizedBox(),
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });

      await tester.pump();
      expect(repository.messagePageCalls, 2);

      auth.switchAccount('second-account');
      await tester.pump();
      repository.pendingRefresh.complete((messages: <Message>[], count: 0));
      await tester.pump();
      await tester.pump();

      expect(repository.readConversationIds, isEmpty);
    },
  );
}
