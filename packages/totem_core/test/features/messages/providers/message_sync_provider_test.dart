import 'dart:async';

import 'package:checks/checks.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';

import 'package:totem_core/features/messages/providers/message_sync_provider.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import '../../../auth/controllers/auth_controller_mock.dart';

UserSchema _user({String slug = 'account-a'}) => UserSchema(
  isMessagingKeeper: false,
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  email: 'test@example.com',
  dateCreated: DateTime(2024),
  name: const Omittable('Test User'),
  slug: Omittable(slug),
  isStaff: false,
);

class _SessionScopeSignal extends ConsumerStatefulWidget {
  const _SessionScopeSignal({required this.onSync});

  final ValueChanged<MessageSync> onSync;

  @override
  ConsumerState<_SessionScopeSignal> createState() =>
      _SessionScopeSignalState();
}

class _SessionScopeSignalState extends ConsumerState<_SessionScopeSignal> {
  late final MessageSync _messageSync;

  @override
  void initState() {
    super.initState();
    _messageSync = ref.read(messageSyncProvider.notifier);
    widget.onSync(_messageSync);
    _messageSync.setSessionActive(true);
  }

  @override
  void dispose() {
    _messageSync.setSessionActive(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _MutableAuthController extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(user: _user());

  void switchAccount() =>
      state = AuthState.authenticated(user: _user(slug: 'account-b'));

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
  _MessagesRepository({this.holdFirst = false});

  final bool holdFirst;
  int inboxRequests = 0;
  int threadRequests = 0;
  int readAcknowledgements = 0;
  final firstResponse = Completer<ConversationPageSchema>();
  final firstRequestStarted = Completer<void>();
  final secondRequest = Completer<void>();
  final heldThreadRefresh = Completer<MessagePageSchema>();
  final threadRefreshStarted = Completer<void>();
  bool holdThreadRefresh = false;
  int failInboxRequests = 0;
  int conversationReads = 0;
  bool inboxConversationUnread = false;
  bool conversationUnread = false;
  int conversationRevision = 2;
  int? changeRevisionOnRead;
  bool _revisionAdvanced = false;

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async {
    final read = ++conversationReads;
    if (changeRevisionOnRead == read) {
      _revisionAdvanced = true;
      conversationRevision++;
    }
    return ConversationSummarySchema(
      id: conversationId,
      peer: const PeerSchema(
        name: 'Peer',
        slug: 'peer',
        profileAvatarSeed: null,
        profileImage: null,
      ),
      lastMessage: null,
      latestActivityAt: null,
      historyUpdatedAt: DateTime(
        2024,
        1,
        _revisionAdvanced ? conversationRevision : (read == 1 ? 1 : 2),
      ),
      isUnread: conversationUnread,
      canSend: true,
    );
  }

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) {
    inboxRequests++;
    if (failInboxRequests > 0) {
      failInboxRequests--;
      return Future.error(StateError('temporary inbox failure'));
    }
    if (inboxRequests == 1) firstRequestStarted.complete();
    if (holdFirst && inboxRequests == 1) return firstResponse.future;
    if (inboxRequests == 2) secondRequest.complete();
    return Future.syncValue(
      ConversationPageSchema(
        count: inboxConversationUnread ? 1 : 0,
        items: inboxConversationUnread
            ? [
                ConversationSummarySchema(
                  id: 'conversation',
                  peer: const PeerSchema(
                    name: 'Peer',
                    slug: 'peer',
                    profileAvatarSeed: null,
                    profileImage: null,
                  ),
                  lastMessage: null,
                  latestActivityAt: null,
                  historyUpdatedAt: DateTime(2024),
                  isUnread: true,
                  canSend: true,
                ),
              ]
            : const [],
        totalUnreadCount: inboxConversationUnread ? 1 : 0,
      ),
    );
  }

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) {
    threadRequests++;
    if (holdThreadRefresh && threadRequests == 2) {
      threadRefreshStarted.complete();
      return heldThreadRefresh.future;
    }
    return Future.syncValue(
      MessagePageSchema(count: 1, items: [_message(conversationId)]),
    );
  }

  @override
  Future<void> markAsRead(String conversationId) async {
    readAcknowledgements++;
    conversationUnread = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MessageSchema _message(String conversationId) => MessageSchema(
  id: 'message-$conversationId',
  conversationId: conversationId,
  senderId: 'sender',
  text: 'message',
  sentAt: DateTime(2024),
  clientMessageId: 'message-$conversationId',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messageCacheOverride = messageCacheProvider.overrideWithValue(
    MessageCache(SecureStorage(), enabled: false),
  );

  test('starts foreground sync without periodic refreshes', () {
    fakeAsync((async) {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      check(
        container.read(authControllerProvider).status,
      ).equals(AuthStatus.authenticated);
      container
          .read(messageSyncProvider.notifier)
          .didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(1);

      async
        ..elapse(const Duration(seconds: 60))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);

      subscription.close();
      container.dispose();
      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);
    });
  });

  testWidgets(
    'nested session entry and exit reconcile through root sync without polling',
    (tester) async {
      final repository = _MessagesRepository();
      final root = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(root.dispose);
      final rootSubscription = root.listen(messageSyncProvider, (_, _) {});
      addTearDown(rootSubscription.close);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
      root
          .read(messageSyncProvider.notifier)
          .didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      check(repository.inboxRequests).equals(1);

      MessageSync? nestedSync;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: root,
          child: ProviderScope(
            overrides: [sessionScopeProvider.overrideWithValue(null)],
            child: _SessionScopeSignal(onSync: (sync) => nestedSync = sync),
          ),
        ),
      );
      check(
        identical(nestedSync, root.read(messageSyncProvider.notifier)),
      ).isTrue();
      await tester.pump();
      check(repository.inboxRequests).equals(2);

      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      check(repository.inboxRequests).equals(2);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      check(repository.inboxRequests).equals(2);
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      check(repository.inboxRequests).equals(3);
    },
  );

  test('does not continue sync after disposal during inbox refresh', () async {
    final repository = _MessagesRepository(holdFirst: true);
    final container = ProviderContainer(
      overrides: [
        messageCacheOverride,
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final subscription = container.listen(messageSyncProvider, (_, _) {});
    final refresh = container.read(messageSyncProvider.notifier).refresh();

    await repository.firstRequestStarted.future;
    subscription.close();
    container.dispose();
    repository.firstResponse.complete(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
    );

    await refresh;

    check(repository.conversationReads).equals(0);
    check(repository.readAcknowledgements).equals(0);
  });

  test('stops retrying after the bounded retry budget is exhausted', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 100;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true)
        ..setVisibleConversation('conversation');
      async.flushMicrotasks();

      check(repository.inboxRequests).equals(1);
      check(repository.threadRequests).equals(0);
      check(repository.readAcknowledgements).equals(0);

      async
        ..elapse(const Duration(seconds: 1))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);
      check(repository.threadRequests).equals(0);
      check(repository.readAcknowledgements).equals(0);

      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(6);
      check(repository.threadRequests).equals(0);
      check(repository.readAcknowledgements).equals(0);

      repository.failInboxRequests = 1;
      notifier.refresh();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(7);
      async
        ..elapse(const Duration(seconds: 1))
        ..flushMicrotasks();
      check(repository.inboxRequests).isGreaterThan(7);

      subscription.close();
      container.dispose();
    });
  });

  test('session events sync while hidden and defer read acknowledgment', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..conversationUnread = true;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true)
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..setVisibleConversation('conversation');
      async.flushMicrotasks();
      final requestsBeforeEvent = repository.inboxRequests;

      notifier.refreshFromSessionEvent();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(requestsBeforeEvent + 1);
      check(repository.threadRequests).isGreaterThan(0);
      check(repository.readAcknowledgements).equals(0);

      notifier.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      check(repository.readAcknowledgements).equals(1);
      subscription.close();
      container.dispose();
    });
  });

  test('session-event permission is consumed when no thread is visible', () {
    fakeAsync((async) {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true)
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..refreshFromSessionEvent();

      async.flushMicrotasks();
      final inboxRequestsAfterEvent = repository.inboxRequests;
      check(inboxRequestsAfterEvent).equals(1);

      notifier.refresh();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(inboxRequestsAfterEvent);

      subscription.close();
      container.dispose();
    });
  });

  test('hidden session-event refreshes keep bounded retries', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 100;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      container.read(messageSyncProvider.notifier)
        ..setSessionActive(true)
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..refreshFromSessionEvent();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(1);
      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(6);

      subscription.close();
      container.dispose();
    });
  });

  test('session exit cancels a hidden session-event retry', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 1;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true);
      async.flushMicrotasks();
      notifier.didChangeAppLifecycleState(AppLifecycleState.paused);
      repository.failInboxRequests = 1;

      notifier.refreshFromSessionEvent();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(2);
      notifier.setSessionActive(false);
      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(2);

      subscription.close();
      container.dispose();
    });
  });

  test('session exit preserves a pending hidden notification retry', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 1;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true);
      async.flushMicrotasks();
      notifier.didChangeAppLifecycleState(AppLifecycleState.paused);
      repository.failInboxRequests = 1;

      notifier.refreshFromNotification();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(2);
      notifier.setSessionActive(false);
      async
        ..elapse(const Duration(seconds: 1))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(3);

      subscription.close();
      container.dispose();
    });
  });

  test('backgrounding cancels a pending retry until foreground resumes', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 1;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier);
      container.read(messageSyncProvider.notifier).setSessionActive(true);
      async.flushMicrotasks();
      notifier.didChangeAppLifecycleState(AppLifecycleState.paused);
      check(repository.inboxRequests).equals(1);
      async
        ..elapse(const Duration(seconds: 10))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(1);

      notifier.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(2);
      subscription.close();
      container.dispose();
    });
  });

  test('successful inbox-only sync resets retry backoff', () {
    fakeAsync((async) {
      final repository = _MessagesRepository()..failInboxRequests = 1;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier);
      container.read(messageSyncProvider.notifier).setSessionActive(true);
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 1))
        ..flushMicrotasks();
      final requestsAfterRecovery = repository.inboxRequests;

      repository.failInboxRequests = 1;
      notifier.refresh();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(requestsAfterRecovery + 1);
      async
        ..elapse(const Duration(seconds: 1))
        ..flushMicrotasks();

      check(repository.inboxRequests).equals(requestsAfterRecovery + 2);
      subscription.close();
      container.dispose();
    });
  });

  test(
    'notification reconciliation runs in-session without starting polling',
    () {
      fakeAsync((async) {
        final repository = _MessagesRepository();
        final container = ProviderContainer(
          overrides: [
            messageCacheOverride,
            authControllerProvider.overrideWith(
              () => FakeAuthController(AuthState.authenticated(user: _user())),
            ),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
        );
        final subscription = container.listen(messageSyncProvider, (_, _) {});
        final notifier = container.read(messageSyncProvider.notifier);
        async.flushMicrotasks();
        notifier.setSessionActive(true);
        async.flushMicrotasks();
        final beforeNotification = repository.inboxRequests;

        notifier.refreshFromNotification();
        async.flushMicrotasks();
        check(repository.inboxRequests).equals(beforeNotification + 1);

        async
          ..elapse(const Duration(minutes: 2))
          ..flushMicrotasks();
        check(repository.inboxRequests).equals(beforeNotification + 1);

        subscription.close();
        container.dispose();
      });
    },
  );

  test('notification refresh resets the foreground polling interval', () {
    fakeAsync((async) {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      final notifier = container.read(messageSyncProvider.notifier);
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(1);

      async.elapse(const Duration(seconds: 30));
      notifier.refreshFromNotification();
      async.flushMicrotasks();
      check(repository.inboxRequests).equals(2);

      async
        ..elapse(const Duration(minutes: 2))
        ..flushMicrotasks();
      check(repository.inboxRequests).equals(4);

      subscription.close();
      container.dispose();
    });
  });

  test(
    'refreshes the visible conversation and acknowledges it as read',
    () async {
      final repository = _MessagesRepository()..conversationUnread = true;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(messageSyncProvider.notifier);

      await (notifier..setVisibleConversation('conversation')).refresh();

      check(repository.threadRequests).isGreaterThan(1);
      check(repository.readAcknowledgements).isGreaterThan(0);
    },
  );

  test(
    'acknowledges absent inbox metadata and later unread while visible',
    () async {
      final repository = _MessagesRepository()..conversationUnread = true;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(messageSyncProvider.notifier);

      await (notifier..setVisibleConversation('conversation')).refresh();
      check(repository.readAcknowledgements).equals(1);

      repository.conversationUnread = true;
      await notifier.refresh();

      check(repository.threadRequests).isGreaterThan(0);
      check(repository.readAcknowledgements).equals(2);
      check(repository.inboxRequests).isGreaterThan(0);
    },
  );

  test(
    'uses the verified thread summary without requesting conversation detail',
    () async {
      final repository = _MessagesRepository()..conversationUnread = true;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);

      final notifier = container.read(messageSyncProvider.notifier);
      await (notifier..setVisibleConversation('conversation')).refresh();

      check(repository.conversationReads).equals(3);
      check(repository.readAcknowledgements).equals(1);
    },
  );

  test(
    'account switch prevents refreshing the previously visible thread',
    () async {
      final repository = _MessagesRepository(holdFirst: true);
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(_MutableAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(messageSyncProvider.notifier)
        ..setSessionActive(true)
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..setVisibleConversation('conversation');
      final refresh = notifier.refreshFromSessionEvent();

      await repository.firstRequestStarted.future;
      (container.read(authControllerProvider.notifier)
              as _MutableAuthController)
          .switchAccount();
      repository.firstResponse.complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
      );
      await refresh;

      check(repository.inboxRequests).equals(1);
      check(repository.threadRequests).equals(0);
      check(repository.readAcknowledgements).equals(0);
    },
  );

  test('does not acknowledge a thread cleared during its refresh', () async {
    final repository = _MessagesRepository()..holdThreadRefresh = true;
    final container = ProviderContainer(
      overrides: [
        messageCacheOverride,
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(messageSyncProvider, (_, _) {});
    addTearDown(subscription.close);
    final notifier = container.read(messageSyncProvider.notifier);
    final refresh = (notifier..setVisibleConversation('conversation'))
        .refresh();

    await repository.threadRefreshStarted.future;
    notifier.clearVisibleConversation('conversation');
    repository.heldThreadRefresh.complete(
      MessagePageSchema(count: 1, items: [_message('conversation')]),
    );
    await refresh;

    check(repository.readAcknowledgements).equals(0);
  });

  test(
    'waits for the outstanding visible-thread refresh before completing',
    () async {
      final repository = _MessagesRepository()
        ..holdThreadRefresh = true
        ..conversationUnread = true;
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(messageSyncProvider.notifier);
      var refreshCompleted = false;
      final refresh = (notifier..setVisibleConversation('conversation'))
          .refresh()
          .then((_) => refreshCompleted = true);

      await repository.threadRefreshStarted.future;
      check(refreshCompleted).isFalse();
      repository.heldThreadRefresh.complete(
        MessagePageSchema(count: 1, items: [_message('conversation')]),
      );
      await refresh;

      check(refreshCompleted).isTrue();
      check(repository.readAcknowledgements).isGreaterThan(0);
    },
  );

  test(
    'coalesces explicit refresh triggers while a refresh is outstanding',
    () async {
      final repository = _MessagesRepository(holdFirst: true);
      final container = ProviderContainer(
        overrides: [
          messageCacheOverride,
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(messageSyncProvider, (_, _) {});
      addTearDown(subscription.close);

      final notifier = container.read(messageSyncProvider.notifier);
      await repository.firstRequestStarted.future;
      var firstCompleted = false;
      var coalescedCompleted = false;
      final firstRefresh = notifier.refresh().then(
        (_) => firstCompleted = true,
      );
      final coalescedRefresh = notifier.refresh().then(
        (_) => coalescedCompleted = true,
      );
      check(repository.inboxRequests).equals(1);
      check(firstCompleted).isFalse();
      check(coalescedCompleted).isFalse();

      repository.firstResponse.complete(
        const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
      );
      await repository.secondRequest.future;
      await Future.wait([firstRefresh, coalescedRefresh]);
      check(firstCompleted).isTrue();
      check(coalescedCompleted).isTrue();
      check(repository.inboxRequests).equals(2);
    },
  );
}
