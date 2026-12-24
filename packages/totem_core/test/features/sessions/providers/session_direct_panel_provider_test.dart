import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/sessions/providers/session_direct_panel_provider.dart';

UserSchema _user(String slug) => UserSchema(
  isMessagingKeeper: false,
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  email: '$slug@test.com',
  dateCreated: DateTime(2024),
  name: const Omittable('Test User'),
  slug: Omittable(slug),
  isStaff: false,
);

class _MutableAuthController extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(user: _user('account-a'));

  void changeAccount(String slug) =>
      state = AuthState.authenticated(user: _user(slug));

  @override
  bool get isAuthenticated => state.status == AuthStatus.authenticated;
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
  final requests = <String, Completer<ConversationSummarySchema>>{};

  @override
  Future<ConversationSummarySchema> openConversation(String slug) =>
      requests.putIfAbsent(slug, Completer.new).future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ConversationSummarySchema _conversation(String id) => ConversationSummarySchema(
  id: id,
  peer: const PeerSchema(
    name: 'Peer',
    slug: 'peer',
    profileAvatarSeed: null,
    profileImage: null,
  ),
  lastMessage: null,
  latestActivityAt: null,
  historyUpdatedAt: DateTime(2024),
  isUnread: false,
  canSend: true,
);

void main() {
  test('selecting and clearing a conversation updates the selected ID', () {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_MutableAuthController.new),
      ],
    );
    addTearDown(container.dispose);
    final selectedIds = <String?>[];
    container.listen(sessionDirectPanelProvider, (previous, next) {
      selectedIds.add(next.conversationId);
    });

    container.read(sessionDirectPanelProvider.notifier)
      ..selectConversation('conversation-1')
      ..clearConversation();

    check(selectedIds).deepEquals(['conversation-1', null]);
  });

  test('a completed request after disposal does not access the ref', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_MutableAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final notifier = container.read(sessionDirectPanelProvider.notifier);
    final opening = notifier.openConversation('peer-a');

    container.dispose();
    repository.requests['peer-a']!.complete(_conversation('conversation-a'));

    final conversation = await opening;
    check(conversation.id).equals('conversation-a');
  });

  test(
    'an old account conversation request cannot replace the new account',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_MutableAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(sessionDirectPanelProvider.notifier);

      final openingA = notifier.openConversation('peer-a');
      (container.read(authControllerProvider.notifier)
              as _MutableAuthController)
          .changeAccount('account-b');
      final openingB = notifier.openConversation('peer-b');

      repository.requests['peer-b']!.complete(_conversation('conversation-b'));
      await openingB;
      repository.requests['peer-a']!.complete(_conversation('conversation-a'));
      await openingA;

      check(
        container.read(sessionDirectPanelProvider).conversationId,
      ).equals('conversation-b');
      check(
        container.read(sessionDirectPanelProvider).openingConversation,
      ).isFalse();
    },
  );
}
