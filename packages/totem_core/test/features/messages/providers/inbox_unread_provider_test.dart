import 'dart:async';

import 'package:checks/checks.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';

import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import '../../../auth/controllers/auth_controller_mock.dart';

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

  void emitSameAccount() => state = AuthState.authenticated(user: state.user!);
  void signOut() => state = AuthState.unauthenticated();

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

class _MessageCache implements MessageCache {
  ConversationPageSchema? inbox;
  ConversationPageSchema? writtenInbox;
  int clearCalls = 0;

  @override
  Future<ConversationPageSchema?> readInbox(String account) async => inbox;

  @override
  Future<void> clearAccount(String account) async {
    clearCalls++;
    inbox = null;
  }

  @override
  Future<void> writeInbox(String account, ConversationPageSchema page) async {
    writtenInbox = page;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MessagesRepository implements MessagesRepository {
  int requests = 0;
  final responses = [
    Completer<ConversationPageSchema>(),
    Completer<ConversationPageSchema>(),
    Completer<ConversationPageSchema>(),
  ];
  final secondRequestStarted = Completer<void>();

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) {
    final request = requests++;
    if (request == 1) secondRequestStarted.complete();
    return responses[request].future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'hydrates cached inbox while refreshing and replaces it with server data',
    () async {
      final repository = _MessagesRepository();
      final cache = _MessageCache()
        ..inbox = const ConversationPageSchema(
          count: 1,
          items: [],
          totalUnreadCount: 6,
        );
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
          authControllerProvider.overrideWith(
            () => FakeAuthController(
              AuthState.authenticated(user: _user('account-a')),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = inboxUnreadProvider('account-a');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final refresh = container.read(provider.notifier).refresh();

      await Future<void>.value();
      check(container.read(provider).totalUnreadCount).equals(6);
      check(container.read(provider).page).equals(1);
      check(container.read(provider).loadingMore).isTrue();

      repository.responses[0].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 7),
      );
      await refresh;
      check(container.read(provider).totalUnreadCount).equals(7);
      check(container.read(provider).loadingMore).isFalse();
      check(cache.writtenInbox?.totalUnreadCount).equals(7);
    },
  );

  test(
    'security refresh failure clears cached inbox and it does not reappear',
    () async {
      final repository = _MessagesRepository();
      final cache = _MessageCache()
        ..inbox = const ConversationPageSchema(
          count: 1,
          items: [],
          totalUnreadCount: 3,
        );
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
          authControllerProvider.overrideWith(
            () => FakeAuthController(
              AuthState.authenticated(user: _user('account-a')),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = inboxUnreadProvider('account-a');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final refresh = container.read(provider.notifier).refresh();
      await Future<void>.value();
      repository.responses[0].completeError(AppAuthException.unauthenticated());
      await refresh;

      check(cache.clearCalls).equals(1);
      check(cache.inbox).isNull();
      check(container.read(provider).items).isEmpty();
      check(container.read(provider).totalUnreadCount).equals(0);

      final retry = container.read(provider.notifier).refresh();
      await Future<void>.value();
      check(container.read(provider).items).isEmpty();
      repository.responses[1].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
      );
      await retry;
    },
  );

  test(
    'does not cache an inbox response that finishes after account cleanup',
    () async {
      final repository = _MessagesRepository();
      final cache = _MessageCache();
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
          authControllerProvider.overrideWith(_MutableAuthController.new),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        inboxUnreadProvider('account-a'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      final refresh = container
          .read(inboxUnreadProvider('account-a').notifier)
          .refresh();
      await Future<void>.value();

      (container.read(authControllerProvider.notifier)
              as _MutableAuthController)
          .signOut();
      await cache.clearAccount('account-a');
      repository.responses[0].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 3),
      );
      await refresh;

      check(cache.clearCalls).equals(1);
      check(cache.inbox).isNull();
      check(cache.writtenInbox).isNull();
    },
  );

  test(
    'coalesces concurrent refreshes and stores the server unread total',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_MessageCache()),
          authControllerProvider.overrideWith(
            () => FakeAuthController(
              AuthState.authenticated(user: _user('account-a')),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        inboxUnreadProvider('account-a'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(
        inboxUnreadProvider('account-a').notifier,
      );

      final firstRefresh = notifier.refresh();
      final secondRefresh = notifier.refresh();
      await Future<void>.value();
      check(repository.requests).equals(1);

      repository.responses[0].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 7),
      );
      await Future.wait([firstRefresh, secondRefresh]);

      check(
        container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
      ).equals(7);
    },
  );

  test(
    'repeated acknowledgements outside loaded items preserve server unread total',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messageCacheProvider.overrideWithValue(_MessageCache()),
          messagesRepositoryProvider.overrideWithValue(repository),
          authControllerProvider.overrideWith(
            () => FakeAuthController(
              AuthState.authenticated(user: _user('account-a')),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        inboxUnreadProvider('account-a'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(
        inboxUnreadProvider('account-a').notifier,
      );
      final refresh = notifier.refresh();
      repository.responses[0].complete(
        const ConversationPageSchema(
          count: 100,
          items: [],
          totalUnreadCount: 3,
        ),
      );
      await refresh;

      final firstAck = notifier.markRead('conversation-not-in-loaded-page');
      repository.responses[1].complete(
        const ConversationPageSchema(
          count: 100,
          items: [],
          totalUnreadCount: 2,
        ),
      );
      await firstAck;
      final repeatedAck = notifier.markRead('conversation-not-in-loaded-page');
      repository.responses[2].complete(
        const ConversationPageSchema(
          count: 100,
          items: [],
          totalUnreadCount: 2,
        ),
      );
      await repeatedAck;

      check(repository.requests).equals(3);
      check(
        container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
      ).equals(2);
    },
  );

  test('a failed inbox refresh can be retried successfully', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_MessageCache()),
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(user: _user('account-a')),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      inboxUnreadProvider('account-a'),
      (_, _) {},
    );
    addTearDown(subscription.close);
    final notifier = container.read(inboxUnreadProvider('account-a').notifier);

    final failedRefresh = notifier.refresh();
    repository.responses[0].completeError(StateError('temporary failure'));
    await failedRefresh;
    check(
      container.read(inboxUnreadProvider('account-a')).error,
    ).isA<StateError>();

    final retry = notifier.refresh();
    repository.responses[1].complete(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 5),
    );
    await retry;

    check(
      container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
    ).equals(5);
    check(container.read(inboxUnreadProvider('account-a')).error).isNull();
  });

  test('queues one forced refresh behind an in-flight request', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_MessageCache()),
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(user: _user('account-a')),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      inboxUnreadProvider('account-a'),
      (_, _) {},
    );
    addTearDown(subscription.close);
    final notifier = container.read(inboxUnreadProvider('account-a').notifier);

    final ordinaryRefresh = notifier.refresh();
    final notificationRefresh = notifier.refresh(force: true);
    await Future<void>.value();
    check(repository.requests).equals(1);

    repository.responses[0].complete(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 3),
    );
    await repository.secondRequestStarted.future;
    check(repository.requests).equals(2);
    repository.responses[1].complete(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 4),
    );
    await Future.wait([ordinaryRefresh, notificationRefresh]);

    check(
      container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
    ).equals(4);
  });

  test(
    'same-account reauthentication discards an old load without clearing the new refresh',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_MessageCache()),
          authControllerProvider.overrideWith(_MutableAuthController.new),
        ],
      );
      addTearDown(container.dispose);
      final provider = inboxUnreadProvider('account-a');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final oldRefresh = container.read(provider.notifier).refresh();
      await Future<void>.value();

      final auth =
          container.read(authControllerProvider.notifier)
              as _MutableAuthController;
      final signOut = auth.signOut;
      signOut();
      check(container.read(provider).totalUnreadCount).equals(0);
      auth.changeAccount('account-a');
      final notifier = container.read(provider.notifier);
      final newRefresh = notifier.refresh();
      await Future<void>.value();
      check(repository.requests).equals(2);

      repository.responses[0].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 9),
      );
      await oldRefresh;
      final followUpRefresh = notifier.refresh();
      check(repository.requests).equals(2);
      check(container.read(provider).totalUnreadCount).equals(0);

      repository.responses[1].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 4),
      );
      await Future.wait([newRefresh, followUpRefresh]);
      check(container.read(provider).totalUnreadCount).equals(4);
    },
  );

  test('same-account reauthentication discards a pending next page', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_MessageCache()),
        authControllerProvider.overrideWith(_MutableAuthController.new),
      ],
    );
    addTearDown(container.dispose);
    final provider = inboxUnreadProvider('account-a');
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    final notifier = container.read(provider.notifier);
    final initialLoad = notifier.refresh(clear: true);
    await Future<void>.value();
    repository.responses[0].complete(
      ConversationPageSchema(
        count: 100,
        items: List.generate(
          50,
          (index) => ConversationSummarySchema(
            id: 'page-one-$index',
            peer: PeerSchema(
              name: 'Peer $index',
              slug: 'peer-$index',
              profileAvatarSeed: 'seed',
              profileImage: null,
            ),
            lastMessage: null,
            latestActivityAt: DateTime(2024),
            historyUpdatedAt: DateTime(2024),
            isUnread: false,
            canSend: true,
          ),
        ),
        totalUnreadCount: 0,
      ),
    );
    await initialLoad;

    final loadMore = notifier.loadMore();
    final auth =
        container.read(authControllerProvider.notifier)
            as _MutableAuthController;
    final signOut = auth.signOut;
    signOut();
    check(container.read(provider).items).isEmpty();
    auth.changeAccount('account-a');
    check(container.read(provider).items).isEmpty();

    repository.responses[1].complete(
      const ConversationPageSchema(count: 100, items: [], totalUnreadCount: 9),
    );
    await loadMore;
    check(container.read(provider).items).length.equals(0);
  });

  test('ignores markRead calls after the provider is disposed', () async {
    final container = ProviderContainer(
      overrides: [
        messageCacheProvider.overrideWithValue(_MessageCache()),
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(user: _user('account-a')),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final provider = inboxUnreadProvider('account-a');
    final subscription = container.listen(provider, (_, _) {});
    final notifier = container.read(provider.notifier);

    subscription.close();
    await container.pump();
    await notifier.markRead('conversation');
  });

  test(
    'discards an inbox response after the authenticated account changes',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messageCacheProvider.overrideWithValue(_MessageCache()),
          messagesRepositoryProvider.overrideWithValue(repository),
          authControllerProvider.overrideWith(_MutableAuthController.new),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        inboxUnreadProvider('account-a'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      final refresh = container
          .read(inboxUnreadProvider('account-a').notifier)
          .refresh();
      await Future<void>.value();

      (container.read(authControllerProvider.notifier)
              as _MutableAuthController)
          .changeAccount('account-b');
      repository.responses[0].complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 9),
      );
      await refresh;

      check(
        container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
      ).equals(0);
    },
  );
}
