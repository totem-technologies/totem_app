import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../messages_repository_fake.dart';

class _EmptySecureStorage extends SecureStorage {
  @override
  Future<String?> read({required String key}) async => null;

  @override
  Future<void> write({required String key, required String value}) async {}

  @override
  Future<void> delete({required String key}) async {}
}

class _MessageCache extends MessageCache {
  _MessageCache() : super(SecureStorage(), enabled: false);

  final conversations = <String, ConversationSummarySchema>{};
  final pages = <String, MessagePageSchema>{};
  final clearedAccounts = <String>[];

  String _key(String account, String id) => '$account:$id';

  @override
  Future<ConversationSummarySchema?> readConversation(
    String account,
    String id,
  ) => Future.syncValue(conversations[_key(account, id)]);

  @override
  Future<void> writeConversation(
    String account,
    ConversationSummarySchema conversation,
  ) async => conversations[_key(account, conversation.id)] = conversation;

  @override
  Future<MessagePageSchema?> readMessages(
    String account,
    String id,
    int page,
  ) => Future.syncValue(pages['${_key(account, id)}:$page']);

  @override
  Future<void> writeMessages(
    String account,
    String id,
    int page,
    MessagePageSchema data,
  ) async => pages['${_key(account, id)}:$page'] = data;

  @override
  Future<void> clearAccount(String account) async {
    clearedAccounts.add(account);
    conversations.removeWhere((key, _) => key.startsWith('$account:'));
    pages.removeWhere((key, _) => key.startsWith('$account:'));
  }
}

class _MessagesRepository implements MessagesRepository {
  List<MessageSchema> messages = [_message('original')];
  final pages = <int, List<MessageSchema>>{};
  MessageSchema? editResult;
  MessageSchema? deleteResult;
  Future<MessageSchema> Function(String text)? onEdit;
  Future<MessageSchema> Function()? onDelete;
  Object? sendError;
  Completer<MessageSchema>? sendResult;
  Completer<void>? sendGate;
  final sent =
      <({String text, String? clientMessageId, String? sessionSlug})>[];
  int reads = 0;
  int mutationCalls = 0;
  int inboxReads = 0;
  int conversationReads = 0;
  int totalCount = 1000;
  DateTime historyUpdatedAt = DateTime(2024);
  bool canSend = true;
  Object? conversationError;
  final requestedPages = <int>[];
  Future<void> Function(int page, int read)? beforeRead;
  Future<MessagePageSchema> Function(int page, int read)? readPage;
  Future<void> Function(int read)? beforeConversationRead;
  Future<void> Function()? beforeMarkAsRead;

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) {
    inboxReads++;
    return Future.syncValue(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
    );
  }

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) => throw UnimplementedError();

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async {
    await beforeConversationRead?.call(++conversationReads);
    final error = conversationError;
    if (error is Exception) throw error;
    if (error is Error) throw error;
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
      historyUpdatedAt: historyUpdatedAt,
      isUnread: false,
      canSend: canSend,
    );
  }

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    reads++;
    requestedPages.add(page);
    await beforeRead?.call(page, reads);
    return await readPage?.call(page, reads) ??
        MessagePageSchema(count: totalCount, items: pages[page] ?? messages);
  }

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    sent.add((
      text: text,
      clientMessageId: clientMessageId,
      sessionSlug: sessionSlug,
    ));
    if (sendGate case final gate?) await gate.future;
    if (sendError case final error?) await Future<MessageSchema>.error(error);
    if (sendResult case final result?) return await result.future;
    return _message(
      text,
      id: 'sent-$clientMessageId',
    ).copyWith(clientMessageId: clientMessageId);
  }

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) {
    mutationCalls++;
    return onEdit?.call(text) ?? Future.syncValue(editResult!);
  }

  @override
  Future<MessageSchema> deleteMessage(String conversationId, String messageId) {
    mutationCalls++;
    return onDelete?.call() ?? Future.syncValue(deleteResult!);
  }

  @override
  Future<void> markAsRead(String conversationId) async {
    await beforeMarkAsRead?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UserSchema _user({String slug = 'me'}) => UserSchema(
  isMessagingKeeper: false,
  email: 'me@example.com',
  slug: Omittable(slug),
  name: const Omittable('Me'),
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  dateCreated: DateTime(2024),
);

class _SwitchingAuthController extends AuthController {
  _SwitchingAuthController(this._user);

  UserSchema _user;

  @override
  AuthState build() => AuthState.authenticated(user: _user);

  void switchAccount(UserSchema user) {
    _user = user;
    state = AuthState.authenticated(user: user);
  }

  @override
  bool get isAuthenticated => true;

  @override
  UserSchema get user => _user;

  @override
  Stream<AuthState> get authStateChanges => const Stream<AuthState>.empty();

  @override
  Future<void> logout() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> checkExistingAuth() async {}
}

MessageSchema _message(
  String? text, {
  String id = 'message',
  String? clientMessageId,
  bool isOwn = false,
  String senderId = 'sender',
  DateTime? sentAt,
}) => MessageSchema(
  id: id,
  conversationId: 'conversation',
  senderId: isOwn ? 'me' : senderId,
  text: text,
  clientMessageId: clientMessageId ?? id,
  sentAt: sentAt ?? DateTime(2024),
);

void main() {
  test('conversation summary emits cache before server verification', () async {
    final cache = _MessageCache();
    final cached = await _MessagesRepository().getConversation('conversation');
    cache.conversations['me:conversation'] = cached;
    final repository = _MessagesRepository();
    final serverGate = Completer<void>();
    final serverStarted = Completer<void>();
    repository.beforeConversationRead = (_) async {
      serverStarted.complete();
      await serverGate.future;
    };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    final cachedEmission = Completer<bool>();
    final serverEmission = Completer<bool>();
    final subscription = container.listen(
      messageConversationProvider('conversation'),
      (_, value) {
        if (!value.hasValue) return;
        final canSend = value.requireValue.canSend;
        if (!cachedEmission.isCompleted) cachedEmission.complete(canSend);
        if (canSend && !serverEmission.isCompleted) {
          serverEmission.complete(canSend);
        }
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    await serverStarted.future;
    check(await cachedEmission.future).equals(false);
    serverGate.complete();
    check(await serverEmission.future).equals(true);
  });

  test(
    'offline conversation metadata falls back without send permission',
    () async {
      final cache = _MessageCache();
      cache.conversations['me:conversation'] = await _MessagesRepository()
          .getConversation('conversation');
      final repository = _MessagesRepository()
        ..conversationError = AppNetworkException.noConnection();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);

      final summary = await container.read(
        messageConversationProvider('conversation').future,
      );

      check(summary.canSend).equals(false);
    },
  );

  test(
    'conversation cache does not hide non-network server failures',
    () async {
      final cache = _MessageCache();
      cache.conversations['me:conversation'] = await _MessagesRepository()
          .getConversation('conversation');
      final repository = _MessagesRepository()
        ..conversationError = StateError('unexpected failure');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);
      final failed = Completer<void>();
      final subscription = container.listen(
        messageConversationProvider('conversation'),
        (_, value) {
          if (value.hasError && !failed.isCompleted) failed.complete();
        },
        fireImmediately: true,
      );
      addTearDown(subscription.close);

      await failed.future;
      check(cache.clearedAccounts).isEmpty();
    },
  );

  test('conversation revocation clears cached account data', () async {
    final cache = _MessageCache();
    final cached = await _MessagesRepository().getConversation('conversation');
    cache.conversations['me:conversation'] = cached;
    final repository = _MessagesRepository()
      ..conversationError = AppAuthException('Revoked', code: 'FORBIDDEN');
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    final revoked = Completer<void>();
    final subscription = container.listen(
      messageConversationProvider('conversation'),
      (_, value) {
        if (value.hasError && !revoked.isCompleted) revoked.complete();
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    await revoked.future;
    check(cache.clearedAccounts).deepEquals(['me']);
    check(cache.conversations).isEmpty();
  });

  test(
    'offline history is shown and refreshed from the server on reconnect',
    () async {
      final cache = _MessageCache();
      final cachedConversation = await _MessagesRepository().getConversation(
        'conversation',
      );
      cache
        ..pages['me:conversation:1'] = MessagePageSchema(
          count: 1,
          items: [_message('cached history')],
        )
        ..conversations['me:conversation'] = ConversationSummarySchema(
          id: cachedConversation.id,
          peer: cachedConversation.peer,
          lastMessage: cachedConversation.lastMessage,
          latestActivityAt: cachedConversation.latestActivityAt,
          historyUpdatedAt: DateTime(2023),
          isUnread: cachedConversation.isUnread,
          canSend: cachedConversation.canSend,
        );
      final repository = _MessagesRepository()
        ..conversationError = AppNetworkException.noConnection();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);

      check(
        (await container.read(
          threadProvider('conversation').future,
        )).single.text,
      ).equals('cached history');
      final thread = container.read(threadProvider('conversation').notifier);
      check(thread.canSend).equals(false);
      check(await thread.acknowledgeRead()).equals(false);

      repository
        ..conversationError = null
        ..messages = [_message('server history')];
      await container.read(threadProvider('conversation').notifier).refresh();
      check(
        container.read(threadProvider('conversation')).requireValue.single.text,
      ).equals('server history');
    },
  );

  test(
    'confirmed send survives an offline thread restart in a bounded page',
    () async {
      final cache = _MessageCache();
      final repository = _MessagesRepository()
        ..messages = [
          for (var index = 0; index < 50; index++)
            _message('history $index', id: 'history-$index'),
        ];
      final firstContainer = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      final firstThread = threadProvider('conversation');
      await firstContainer.read(firstThread.future);
      repository.sendGate = Completer<void>();
      final sending = firstContainer
          .read(firstThread.notifier)
          .send('confirmed reply');
      check(
        cache.pages['me:conversation:1']!.items.any(
          (message) => message.text == 'confirmed reply',
        ),
      ).isFalse();
      repository.sendGate!.complete();
      check(await sending).isTrue();
      check(
        firstContainer.read(firstThread.notifier).pendingMessages,
      ).isEmpty();
      check(
        firstContainer.read(firstThread.notifier).pendingMessages,
      ).isEmpty();
      firstContainer.dispose();

      final offlineRepository = _MessagesRepository()
        ..conversationError = AppNetworkException.noConnection();
      final offlineContainer = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(offlineRepository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(offlineContainer.dispose);
      final restartedThread = threadProvider('conversation');
      final restarted = await offlineContainer.read(restartedThread.future);
      final cachedPage = cache.pages['me:conversation:1']!;

      check(restarted.first.text).equals('confirmed reply');
      check(restarted.length).equals(50);
      check(cachedPage.items.length).equals(50);
      check(cachedPage.count).equals(1001);
      check(cachedPage.items.first.text).equals('confirmed reply');
    },
  );

  test('cached older page remains readable when offline', () async {
    final cache = _MessageCache();
    cache.pages['me:conversation:2'] = MessagePageSchema(
      count: 2,
      items: [_message('cached older', id: 'older', sentAt: DateTime(2023))],
    );
    final repository = _MessagesRepository()
      ..totalCount = 2
      ..messages = [_message('latest', id: 'latest')]
      ..readPage = (page, _) => page == 2
          ? Future.error(AppNetworkException.noConnection())
          : Future.syncValue(
              MessagePageSchema(
                count: 2,
                items: [_message('latest', id: 'latest')],
              ),
            );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    final thread = threadProvider('conversation');
    await container.read(thread.future);

    await container.read(thread.notifier).loadMore();

    check(
      container.read(thread).requireValue.map((message) => message.text),
    ).deepEquals(['latest', 'cached older']);
  });

  test('server page replaces stale items from its cached page', () async {
    final cache = _MessageCache();
    cache.pages['me:conversation:2'] = MessagePageSchema(
      count: 3,
      items: [
        _message('stale moved message', id: 'moved', sentAt: DateTime(2023)),
        _message('cached edit', id: 'edited', sentAt: DateTime(2023)),
      ],
    );
    final repository = _MessagesRepository()
      ..totalCount = 3
      ..messages = [_message('latest', id: 'latest')]
      ..readPage = (page, _) => Future.syncValue(
        MessagePageSchema(
          count: 3,
          items: page == 1
              ? [_message('latest', id: 'latest')]
              : [
                  _message('server edit', id: 'edited', sentAt: DateTime(2023)),
                  _message(
                    'newer page message',
                    id: 'newer',
                    sentAt: DateTime(2023),
                  ),
                ],
        ),
      );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    final thread = threadProvider('conversation');
    await container.read(thread.future);

    await container.read(thread.notifier).loadMore();

    final messages = container.read(thread).requireValue;
    check(
      messages.map((message) => message.id).toSet(),
    ).deepEquals({'latest', 'edited', 'newer'});
    check(
      messages.singleWhere((message) => message.id == 'edited').text,
    ).equals('server edit');
  });

  test('successful edits and deletes reconcile cached message pages', () async {
    final cache = _MessageCache();
    final ownMessage = _message(
      'original',
      id: 'own',
      isOwn: true,
      sentAt: DateTime.now(),
    );
    final deleted = ownMessage.copyWith(
      deletedAt: Omittable(DateTime.now()),
      text: () => null,
    );
    final repository = _MessagesRepository()
      ..messages = [ownMessage]
      ..editResult = ownMessage.copyWith(text: () => 'edited')
      ..deleteResult = deleted;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);
    final thread = threadProvider('conversation');
    await container.read(thread.future);
    final notifier = container.read(thread.notifier);

    await notifier.edit('own', 'edited');
    check(cache.pages['me:conversation:1']!.items.single.text).equals('edited');
    await notifier.delete('own');
    check(
      cache.pages['me:conversation:1']!.items.single.deletedAt.value,
    ).isNotNull();
  });

  test(
    'initial history revision is read before the first message page',
    () async {
      final conversationGate = Completer<void>();
      final conversationStarted = Completer<void>();
      final repository = _MessagesRepository()
        ..beforeConversationRead = (read) async {
          if (read == 1) {
            conversationStarted.complete();
            await conversationGate.future;
          }
        };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');

      final initialLoad = container.read(provider.future);
      await conversationStarted.future;
      check(repository.reads).equals(0);
      check(repository.requestedPages).isEmpty();

      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [_message('revision-consistent history')];
      conversationGate.complete();
      await initialLoad;

      check(
        container.read(provider).requireValue.single.text,
      ).equals('revision-consistent history');
      check(repository.conversationReads).equals(1);
      check(repository.requestedPages).deepEquals([1]);

      await container.read(provider.notifier).refresh();
      check(repository.reads).equals(1);
    },
  );

  test('failed refresh keeps the loaded message history', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _SwitchingAuthController(_user()),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    repository.conversationError = Exception('refresh failed');
    try {
      await container.read(provider.notifier).refresh();
    } on Exception {
      // A failed refresh must not discard the already-loaded history.
    }
    check(container.read(provider).value?.single.text).equals('original');
  });

  test('acknowledgeRead rejects completion from a previous account', () async {
    final markGate = Completer<void>();
    final markStarted = Completer<void>();
    final repository = _MessagesRepository()
      ..beforeMarkAsRead = () async {
        markStarted.complete();
        await markGate.future;
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _SwitchingAuthController(_user()),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final acknowledging = container.read(provider.notifier).acknowledgeRead();
    await markStarted.future;

    (container.read(authControllerProvider.notifier)
            as _SwitchingAuthController)
        .switchAccount(_user(slug: 'current'));
    await container.read(provider.future);
    markGate.complete();

    check(await acknowledging).isFalse();
  });

  test(
    'account switch rebuilds thread and discards previous account load',
    () async {
      final repository = _MessagesRepository();
      final previousAccountPage = Completer<MessagePageSchema>();
      repository.readPage = (page, read) => read == 1
          ? previousAccountPage.future
          : Future.syncValue(
              MessagePageSchema(
                count: 1,
                items: [_message('current account', senderId: 'current')],
              ),
            );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SwitchingAuthController(_user()),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final previousLoad = container.read(provider.future);

      (container.read(authControllerProvider.notifier)
              as _SwitchingAuthController)
          .switchAccount(_user(slug: 'current'));
      await container.read(provider.future);
      previousAccountPage.complete(
        MessagePageSchema(
          count: 1,
          items: [_message('previous account', senderId: 'me')],
        ),
      );
      await previousLoad;

      check(
        container.read(provider).requireValue.single.text,
      ).equals('current account');
      check(repository.reads).equals(2);
    },
  );

  test('late send failure cannot mutate a reinitialized thread', () async {
    final revalidationGate = Completer<void>();
    final revalidationStarted = Completer<void>();
    final repository = _MessagesRepository()
      ..sendError = AppAuthException('forbidden', code: 'FORBIDDEN')
      ..beforeConversationRead = (read) async {
        if (read == 2) {
          revalidationStarted.complete();
          await revalidationGate.future;
        }
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _SwitchingAuthController(_user()),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final sending = container.read(provider.notifier).send('old account');
    await revalidationStarted.future;

    (container.read(authControllerProvider.notifier)
            as _SwitchingAuthController)
        .switchAccount(_user(slug: 'current'));
    await container.read(provider.future);
    revalidationGate.complete();

    check(await sending).isFalse();
    check(container.read(provider.notifier).pendingMessages).isEmpty();
    check(container.read(provider).requireValue.single.text).equals('original');
  });

  test('concurrent refresh callers await the active refresh', () async {
    final gate = Completer<void>();
    final refreshStarted = Completer<void>();
    final repository = _MessagesRepository()
      ..beforeConversationRead = (read) async {
        if (read == 2) {
          refreshStarted.complete();
          await gate.future;
        }
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);

    repository
      ..historyUpdatedAt = DateTime(2025)
      ..messages = [_message('refreshed')];
    final notifier = container.read(provider.notifier);
    final firstRefresh = notifier.refresh();
    final secondRefresh = notifier.refresh();
    var secondCompleted = false;
    secondRefresh.then((_) => secondCompleted = true);

    await refreshStarted.future;
    check(repository.conversationReads).equals(2);
    check(secondCompleted).isFalse();

    gate.complete();
    final summaries = await Future.wait([firstRefresh, secondRefresh]);
    check(summaries.first?.id).equals('conversation');
    check(identical(summaries.first, summaries.last)).isTrue();
    check(secondCompleted).isTrue();
    check(
      container.read(provider).requireValue.single.text,
    ).equals('refreshed');
  });

  test(
    'refresh returns null if thread is revoked during reconciliation',
    () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      final repository = _MessagesRepository()
        ..beforeConversationRead = (read) async {
          if (read == 2) {
            started.complete();
            await gate.future;
          }
        };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final refreshing = notifier.refresh();
      await started.future;
      notifier.clear();
      gate.complete();

      check(await refreshing).isNull();
      check(container.read(provider).requireValue).isEmpty();
    },
  );

  test('concurrent loadMore callers share the active page request', () async {
    final gate = Completer<void>();
    final loadStarted = Completer<void>();
    final repository = _MessagesRepository()
      ..beforeRead = (page, read) async {
        if (read == 2) {
          loadStarted.complete();
          await gate.future;
        }
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final firstLoad = notifier.loadMore();
    await loadStarted.future;
    final secondLoad = notifier.loadMore();
    check(repository.reads).equals(2);

    gate.complete();
    await Future.wait([firstLoad, secondLoad]);
    check(repository.reads).equals(2);
  });

  test(
    'refresh waits for an active page load before invalidating pagination',
    () async {
      final gate = Completer<void>();
      final loadStarted = Completer<void>();
      final repository = _MessagesRepository()
        ..beforeRead = (_, read) async {
          if (read == 2) {
            loadStarted.complete();
            await gate.future;
          }
        };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final loadingMore = notifier.loadMore();
      await loadStarted.future;
      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [_message('refreshed')];
      final refreshing = notifier.refresh();
      gate.complete();
      await Future.wait([loadingMore, refreshing]);

      check(repository.requestedPages).deepEquals([1, 2, 1, 2, 3]);
      check(
        container.read(provider).requireValue.single.text,
      ).equals('refreshed');
    },
  );

  test('loadMore waits for refresh before choosing its page', () async {
    final gate = Completer<void>();
    final refreshStarted = Completer<void>();
    final repository = _MessagesRepository()
      ..beforeConversationRead = (read) async {
        if (read == 2) {
          refreshStarted.complete();
          await gate.future;
        }
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    repository.historyUpdatedAt = DateTime(2025);
    final refreshing = notifier.refresh();
    await refreshStarted.future;
    final loadingMore = notifier.loadMore();
    check(repository.reads).equals(1);
    gate.complete();
    await Future.wait([refreshing, loadingMore]);

    check(repository.requestedPages).deepEquals([1, 1, 2, 2]);
    check(container.read(provider).requireValue.last.id).equals('message');
  });

  test(
    'refresh updates conversation authorization without a history revision',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      repository.canSend = false;
      await container.read(provider.notifier).refresh();

      check(container.read(provider.notifier).canSend).equals(false);
      check(repository.reads).equals(1);
    },
  );

  test(
    'refresh bounds retries when history changes during reconciliation',
    () async {
      final repository = _MessagesRepository();
      repository.beforeConversationRead = (read) async {
        if (read > 1) repository.historyUpdatedAt = DateTime(2024, 1, read);
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      repository.historyUpdatedAt = DateTime(2025);
      await check(
        container.read(provider.notifier).refresh(),
      ).throws<StateError>();

      check(repository.conversationReads).equals(7);
      check(
        container.read(provider).requireValue.single.text,
      ).equals('original');
    },
  );

  test(
    'loadMore requested during refresh completes after a revision retry',
    () async {
      final repository = _MessagesRepository();
      repository.beforeConversationRead = (read) async {
        if (read == 3) repository.historyUpdatedAt = DateTime(2026);
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      repository.historyUpdatedAt = DateTime(2025);
      final notifier = container.read(provider.notifier);

      final refreshing = notifier.refresh();
      final loadingMore = notifier.loadMore();
      await Future.wait([refreshing, loadingMore]);

      check(repository.requestedPages.last).equals(2);
    },
  );

  test(
    'thread reconciliations keep newest-first chronological order',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message(
            'older',
            id: 'older',
            isOwn: true,
            sentAt: DateTime.now().subtract(const Duration(minutes: 3)),
          ),
          _message(
            'newer',
            id: 'newer',
            sentAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
          _message(
            'middle',
            id: 'middle',
            sentAt: DateTime.now().subtract(const Duration(minutes: 2)),
          ),
        ];
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newer', 'middle', 'older']);

      repository.editResult = _message(
        'moved to newest',
        id: 'older',
        sentAt: DateTime.now(),
      );
      await container.read(provider.notifier).edit('older', 'moved to newest');

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['older', 'newer', 'middle']);
    },
  );

  test('refresh and edit replace messages with the same id', () async {
    final repository = _MessagesRepository()
      ..messages = [_message('original', isOwn: true, sentAt: DateTime.now())];
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);

    repository
      ..historyUpdatedAt = DateTime(2025)
      ..messages = [_message('refreshed', isOwn: true, sentAt: DateTime.now())];
    await container.read(provider.notifier).refresh();
    check(
      container.read(provider).requireValue.single.text,
    ).equals('refreshed');

    repository.editResult = _message('edited');
    await container.read(provider.notifier).edit('message', 'edited');
    check(container.read(provider).requireValue.single.text).equals('edited');
  });

  test(
    'delete updates the matching message while retaining other messages',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('first', id: 'first', isOwn: true, sentAt: DateTime.now()),
          _message('second', id: 'second'),
        ];
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      repository.deleteResult = _message(
        null,
        id: 'first',
      ).copyWith(deletedAt: Omittable(DateTime(2025)));

      await container.read(provider.notifier).delete('first');

      final messages = container.read(provider).requireValue;
      check(
        messages.map((message) => message.id).toList(),
      ).deepEquals(['first', 'second']);
      check(messages.first.deletedAt.value).equals(DateTime(2025));
    },
  );

  test('edit and delete reject old and future-dated own messages', () async {
    final repository = _MessagesRepository()
      ..messages = [
        _message(
          'old',
          id: 'old',
          isOwn: true,
          sentAt: DateTime.now().subtract(const Duration(minutes: 11)),
        ),
        _message(
          'future',
          id: 'future',
          isOwn: true,
          sentAt: DateTime.now().add(const Duration(seconds: 1)),
        ),
        _message('other', id: 'other'),
        _message(
          'deleted',
          id: 'deleted',
          isOwn: true,
        ).copyWith(deletedAt: Omittable(DateTime.now())),
      ];
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    await check(notifier.edit('old', 'edited')).throws<StateError>();
    await check(notifier.delete('old')).throws<StateError>();
    await check(notifier.edit('future', 'edited')).throws<StateError>();
    await check(notifier.delete('future')).throws<StateError>();
    await check(notifier.edit('other', 'edited')).throws<StateError>();
    await check(notifier.delete('other')).throws<StateError>();
    await check(notifier.edit('deleted', 'edited')).throws<StateError>();
    await check(notifier.delete('deleted')).throws<StateError>();
    await check(notifier.edit('missing', 'edited')).throws<StateError>();
    await check(notifier.delete('missing')).throws<StateError>();

    check(repository.mutationCalls).equals(0);
  });

  test(
    'unchanged history revision skips history requests and preserves pagination',
    () async {
      final repository = _MessagesRepository()
        ..pages.addAll({
          1: [_message('newest', id: 'newest'), _message('one', id: 'one')],
          2: [_message('two', id: 'two'), _message('three', id: 'three')],
          3: [_message('three', id: 'three')],
          4: [_message('four', id: 'four')],
        });
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();

      repository.pages
        ..[1] = [_message('newest', id: 'newest'), _message('one', id: 'one')]
        ..[2] = [_message('one', id: 'one'), _message('two', id: 'two')]
        ..[3] = [_message('three', id: 'three')]
        ..[4] = [_message('four', id: 'four')];
      await container.read(provider.notifier).refresh();

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newest', 'one', 'two', 'three']);
      check(repository.reads).equals(2);
      await container.read(provider.notifier).loadMore();
      check(repository.requestedPages.last).equals(3);
      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newest', 'one', 'two', 'three']);
    },
  );

  test(
    'refresh discards pages when history changes during pagination',
    () async {
      final repository = _MessagesRepository();
      repository.beforeConversationRead = (read) async {
        if (read == 3) repository.historyUpdatedAt = DateTime(2026);
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [_message('refreshed')];
      final notifier = container.read(provider.notifier);
      await notifier.refresh();
      check(
        container.read(provider).requireValue.single.text,
      ).equals('refreshed');
    },
  );

  test('edit and delete 404 reload shifted page boundaries', () async {
    List<MessageSchema> originalRange(int start, int end) => [
      for (var index = start; index <= end; index++)
        _message(
          'old-$index',
          id: 'old-$index',
          isOwn: index == 99,
          sentAt: DateTime.now().subtract(Duration(seconds: index)),
        ),
    ];

    for (final operation in ['edit', 'delete']) {
      final repository = _MessagesRepository()
        ..totalCount = 101
        ..pages.addAll({
          1: originalRange(0, 49),
          2: originalRange(50, 99),
          3: [
            _message(
              'old-99',
              id: 'old-99',
              isOwn: true,
              sentAt: DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ],
        });
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      try {
        final inboxSubscription = container.listen(
          inboxUnreadProvider('me'),
          (_, _) {},
          fireImmediately: true,
        );
        final provider = threadProvider('conversation');
        await container.read(provider.future);
        await container.read(provider.notifier).loadMore();

        repository
          ..historyUpdatedAt = DateTime(2025)
          ..pages[1] = [
            _message(
              'new',
              id: 'new',
              sentAt: DateTime.now().add(const Duration(seconds: 1)),
            ),
            ...originalRange(0, 48),
          ]
          ..pages[2] = originalRange(49, 98)
          ..pages[3] = [
            _message(
              'old-99',
              id: 'old-99',
              isOwn: true,
              sentAt: DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ];
        final notifier = container.read(provider.notifier);
        repository
          ..onEdit = (_) {
            return Future<MessageSchema>.error(
              AppDataException('message not found', code: 'HTTP_ERROR_404'),
            );
          }
          ..onDelete = () {
            return Future<MessageSchema>.error(
              AppDataException('message not found', code: 'HTTP_ERROR_404'),
            );
          };
        final mutation = operation == 'edit'
            ? notifier.edit('old-99', 'edited')
            : notifier.delete('old-99');
        await check(mutation).throws<AppDataException>();

        final messages = container.read(provider).requireValue;
        check(notifier.isRevoked).isFalse();
        check(messages).length.equals(101);
        check(messages.first.id).equals('new');
        check(messages.last.id).equals('old-99');
        check(repository.requestedPages).deepEquals([1, 2, 1, 2, 3]);
        check(repository.inboxReads).equals(1);
        inboxSubscription.close();
      } finally {
        container.dispose();
      }
    }
  });

  test(
    'refresh retains boundary after many arrivals and oldest deletion',
    () async {
      DateTime recent(int index) =>
          DateTime(2025).subtract(Duration(minutes: index));
      DateTime old(int index) =>
          DateTime(2024).subtract(Duration(minutes: index));
      List<MessageSchema> initialRange(int start, int end) => [
        for (var index = start; index <= end; index++)
          _message(
            'old-$index',
            id: 'old-$index',
            isOwn: index == 99,
            sentAt: index == 99
                ? DateTime.now().subtract(const Duration(minutes: 1))
                : old(index),
          ),
      ];
      final repository = _MessagesRepository()
        ..totalCount = 100
        ..pages.addAll({1: initialRange(0, 49), 2: initialRange(50, 99)});
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();

      final revised = [
        for (var index = 0; index < 65; index++)
          _message('new-$index', id: 'new-$index', sentAt: recent(index)),
        ...initialRange(0, 98),
        _message('old-100', id: 'old-100', sentAt: old(100)),
      ];
      repository
        ..historyUpdatedAt = DateTime(2025, 1)
        ..totalCount = revised.length;
      repository.pages
        ..clear()
        ..addAll({
          for (var page = 1; page <= 4; page++)
            page: revised.skip((page - 1) * 50).take(50).toList(),
        });
      repository.onEdit = (_) =>
          throw AppDataException('message not found', code: 'HTTP_ERROR_404');

      await check(
        container.read(provider.notifier).edit('old-99', 'edited'),
      ).throws<AppDataException>();

      final messages = container.read(provider).requireValue;
      check(messages).length.equals(165);
      check(messages.first.id).equals('new-0');
      check(messages.last.id).equals('old-100');
      check(repository.requestedPages.sublist(2)).deepEquals([1, 2, 3, 4]);
    },
  );

  test(
    'history revision reloads loaded pages to avoid shifted-page gaps',
    () async {
      List<MessageSchema> range(String prefix, int start) => [
        for (var index = start; index < start + 50; index++)
          _message(
            '$prefix-$index',
            id: '$prefix-$index',
            sentAt: DateTime(2024).subtract(Duration(minutes: index)),
          ),
      ];
      final repository = _MessagesRepository()
        ..pages.addAll({1: range('old', 0), 2: range('old', 50)});
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();

      repository
        ..totalCount = 1100
        ..historyUpdatedAt = DateTime(2025);
      repository.pages.addAll({
        1: range('new', 0),
        2: range('new', 50),
        3: range('new', 100),
        4: range('new', 150),
      });
      await container.read(provider.notifier).refresh();

      final messages = container.read(provider).requireValue;
      check(messages).length.equals(150);
      check(messages.first.id).equals('new-0');
      check(messages.last.id).equals('new-149');
      check(repository.requestedPages.sublist(2)).deepEquals([1, 2, 3]);
      await container.read(provider.notifier).loadMore();
      check(repository.requestedPages.last).equals(4);
      check(container.read(provider).requireValue.last.id).equals('new-199');
    },
  );

  test('edit completed during refresh wins over stale history', () async {
    final repository = _MessagesRepository()
      ..messages = [_message('original', isOwn: true, sentAt: DateTime.now())];
    final refreshGate = Completer<void>();
    repository.beforeConversationRead = (read) async {
      if (read == 2) await refreshGate.future;
    };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final refresh = notifier.refresh();
    repository.editResult = _message('edited');
    await notifier.edit('message', 'edited');
    refreshGate.complete();
    await refresh;

    check(container.read(provider).requireValue.single.text).equals('edited');

    repository
      ..historyUpdatedAt = DateTime(2025)
      ..messages = [_message('new remote edit')];
    await notifier.refresh();
    check(
      container.read(provider).requireValue.single.text,
    ).equals('new remote edit');
  });

  test(
    'delete completed during refresh is not undone by stale history',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('original', isOwn: true, sentAt: DateTime.now()),
        ];
      final refreshGate = Completer<void>();
      repository.beforeConversationRead = (read) async {
        if (read == 2) await refreshGate.future;
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final refresh = notifier.refresh();
      repository.deleteResult = _message(
        null,
      ).copyWith(deletedAt: Omittable(DateTime(2025)));
      await notifier.delete('message');
      refreshGate.complete();
      await refresh;

      final deleted = container.read(provider).requireValue.single;
      check(deleted.text).isNull();
      check(deleted.deletedAt.value).equals(DateTime(2025));

      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [_message('later remote version')];
      await notifier.refresh();
      check(
        container.read(provider).requireValue.single.text,
      ).equals('later remote version');
    },
  );

  test(
    'message 404 revalidates the conversation and reloads history',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('original', isOwn: true, sentAt: DateTime.now()),
        ];
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      repository.onEdit = (_) =>
          throw AppDataException('message not found', code: 'HTTP_ERROR_404');
      await container.read(provider.future);
      repository
        ..canSend = false
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [
          _message('current history', isOwn: true, sentAt: DateTime.now()),
        ];

      await check(
        container.read(provider.notifier).edit('message', 'edited'),
      ).throws<AppDataException>();

      check(container.read(provider.notifier).isRevoked).isFalse();
      check(container.read(provider.notifier).canSend).equals(false);
      check(
        container.read(provider.notifier).historyUpdatedAt,
      ).equals(DateTime(2025));
      check(
        container.read(provider).requireValue.single.text,
      ).equals('current history');
      check(repository.requestedPages).deepEquals([1, 1, 2]);
      check(repository.inboxReads).equals(1);
    },
  );

  test(
    'failed 404 revalidation revokes without refreshing unread inbox',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('original', isOwn: true, sentAt: DateTime.now()),
        ];
      Future<MessageSchema> onEdit(String _) => Future<MessageSchema>.error(
        AppDataException('message missing', code: 'HTTP_ERROR_404'),
      );
      repository.onEdit = onEdit;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final inboxSubscription = container.listen(
        inboxUnreadProvider('me'),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(inboxSubscription.close);
      final provider = threadProvider('conversation');
      final threadSubscription = container.listen(
        provider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(threadSubscription.close);
      await container.read(provider.future);
      repository.conversationError = AppDataException(
        'conversation missing',
        code: 'HTTP_ERROR_404',
      );

      await check(
        container.read(provider.notifier).edit('message', 'edited'),
      ).throws<AppDataException>();

      check(container.read(provider.notifier).isRevoked).isTrue();
      check(repository.inboxReads).equals(0);
    },
  );

  test(
    'message mutations serialize so stale edits cannot undo deletion',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('original', isOwn: true, sentAt: DateTime.now()),
        ];
      final firstEdit = Completer<MessageSchema>();
      final firstEditStarted = Completer<void>();
      final mutationOrder = <String>[];
      repository
        ..onEdit = (text) {
          mutationOrder.add('edit:$text');
          if (text == 'first') firstEditStarted.complete();
          if (text == 'first') return firstEdit.future;
          return Future.syncValue(
            _message(text, isOwn: true, sentAt: DateTime.now()),
          );
        }
        ..onDelete = () {
          mutationOrder.add('delete');
          return Future.syncValue(
            _message(
              null,
              isOwn: true,
              sentAt: DateTime.now(),
            ).copyWith(deletedAt: Omittable(DateTime(2025))),
          );
        };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final first = notifier.edit('message', 'first');
      final second = notifier.edit('message', 'second');
      final deletion = notifier.delete('message');
      await firstEditStarted.future;
      check(mutationOrder).deepEquals(['edit:first']);

      firstEdit.complete(
        _message('first', isOwn: true, sentAt: DateTime.now()),
      );
      await first;
      await second;
      await deletion;

      check(mutationOrder).deepEquals(['edit:first', 'edit:second', 'delete']);
      final message = container.read(provider).requireValue.single;
      check(message.text).isNull();
      check(message.deletedAt.value).equals(DateTime(2025));
    },
  );

  test(
    'failed send does not overwrite a server-confirmed message after refresh',
    () async {
      final sendGate = Completer<void>();
      final repository = _MessagesRepository()
        ..sendError = StateError('offline')
        ..sendGate = sendGate;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final sending = notifier.send('confirmed');
      final clientMessageId = repository.sent.single.clientMessageId!;
      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [
          _message(
            'confirmed',
            id: 'server-message',
            clientMessageId: clientMessageId,
            isOwn: true,
          ),
          _message('original'),
        ];
      await notifier.refresh();

      sendGate.complete();
      check(await sending).isTrue();

      check(container.read(provider.notifier).pendingMessages).isEmpty();
    },
  );

  test(
    'history confirms a failed send by client id and current sender',
    () async {
      final repository = _MessagesRepository()
        ..sendError = StateError('offline');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      check(await notifier.send('persisted')).isTrue();
      final clientMessageId = repository.sent.single.clientMessageId!;
      check(notifier.pendingMessages).length.equals(1);

      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [
          _message(
            'persisted',
            id: 'server-message',
            clientMessageId: clientMessageId,
            isOwn: true,
          ),
          _message('original'),
        ];
      await notifier.refresh();

      check(notifier.pendingMessages).isEmpty();
      check(
        container.read(provider).requireValue.first.id,
      ).equals('server-message');
    },
  );

  test('pending send added during refresh survives reconciliation', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final refreshGate = Completer<void>();
    repository.beforeConversationRead = (read) async {
      if (read == 2) await refreshGate.future;
    };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final refresh = notifier.refresh();
    check(await notifier.send('queued')).isTrue();
    refreshGate.complete();
    await refresh;

    check(
      container.read(provider.notifier).pendingMessages.single.text,
    ).equals('queued');
    check(
      container.read(provider.notifier).pendingMessages.single.failed,
    ).isTrue();
  });

  test(
    'rebuild releases a refresh lock held by the previous account',
    () async {
      final repository = _MessagesRepository();
      final refreshGate = Completer<void>();
      repository.beforeConversationRead = (read) async {
        if (read == 2) await refreshGate.future;
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      final oldRefresh = container.read(provider.notifier).refresh();
      container.invalidate(provider);
      await container.read(provider.future);
      await container.read(provider.notifier).refresh();
      refreshGate.complete();
      await oldRefresh;

      check(repository.reads).equals(2);
    },
  );

  test(
    'stale initial page cannot overwrite active generation counters',
    () async {
      final repository = _MessagesRepository()..totalCount = 1;
      final initialGate = Completer<void>();
      repository.beforeRead = (_, read) async {
        if (read == 1) await initialGate.future;
      };
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final staleInitial = container.read(provider.future);
      repository.totalCount = 1000;
      container.invalidate(provider);
      await container.read(provider.future);

      initialGate.complete();
      await staleInitial;
      await container.read(provider.notifier).loadMore();

      check(repository.requestedPages.last).equals(2);
    },
  );

  test(
    'late send response does not overwrite canonical refreshed message',
    () async {
      final repository = _MessagesRepository()
        ..sendResult = Completer<MessageSchema>();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final sending = notifier.send('original outgoing text');
      final sendingPending = container
          .read(provider.notifier)
          .pendingMessages
          .single;
      final canonical = _message(
        null,
        id: 'server-message',
        clientMessageId: sendingPending.clientMessageId,
        isOwn: true,
        senderId: 'me',
      ).copyWith(deletedAt: Omittable(DateTime(2025)));
      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [canonical, _message('original')];
      await notifier.refresh();
      repository.sendResult!.complete(
        _message(
          'original outgoing text',
          id: 'server-message',
          clientMessageId: sendingPending.clientMessageId,
          isOwn: true,
          senderId: 'me',
        ),
      );
      check(await sending).isTrue();

      final message = container.read(provider).requireValue.first;
      check(message.id).equals('server-message');
      check(message.text).isNull();
      check(message.deletedAt.value).equals(DateTime(2025));
    },
  );

  test(
    'does not deduplicate another sender with a matching client id',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message(
            'own',
            id: 'own',
            clientMessageId: 'same-client-id',
            isOwn: true,
            senderId: 'me',
          ),
          _message(
            'remote',
            id: 'remote',
            clientMessageId: 'same-client-id',
            senderId: 'someone-else',
          ),
        ];
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      repository.historyUpdatedAt = DateTime(2025);
      await container.read(provider.notifier).refresh();

      check(container.read(provider).requireValue).length.equals(2);
    },
  );

  test(
    'peer message with a pending client id does not confirm or remove failed send',
    () async {
      final repository = _MessagesRepository()
        ..sendError = StateError('offline');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      check(await notifier.send('outgoing')).isTrue();
      final clientMessageId = repository.sent.single.clientMessageId!;
      repository
        ..historyUpdatedAt = DateTime(2025)
        ..messages = [
          _message(
            'peer collision',
            id: 'peer-message',
            clientMessageId: clientMessageId,
            senderId: 'peer',
          ),
          _message('original'),
        ];
      await notifier.refresh();

      check(notifier.pendingMessages).length.equals(1);
      check(notifier.pendingMessages.single.failed).isTrue();
      check(
        container.read(provider).requireValue.map((message) => message.id),
      ).deepEquals(['peer-message', 'message']);
    },
  );

  test(
    'refresh preserves loaded history when page one no longer includes it',
    () async {
      final repository = _MessagesRepository()
        ..pages.addAll({
          1: [
            _message('newest', id: 'newest'),
            _message('middle', id: 'middle'),
          ],
          2: [_message('deleted', id: 'deleted')],
        });
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();
      repository.historyUpdatedAt = DateTime(2025);
      repository.pages
        ..[1] = [
          _message('newest', id: 'newest'),
          _message('middle', id: 'middle'),
        ]
        ..[2] = [];

      await container.read(provider.notifier).refresh();

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newest', 'middle']);
    },
  );

  test(
    'send authentication failures revoke while permission failures revalidate',
    () async {
      for (final statusCode in [401, 403]) {
        final repository = _MessagesRepository()
          ..sendError = statusCode == 401
              ? AppAuthException(
                  'authentication failed',
                  code: 'UNAUTHENTICATED',
                )
              : AppAuthException('forbidden', code: 'FORBIDDEN');
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(
              () => FakeAuthController(AuthState.authenticated(user: _user())),
            ),
            messagesRepositoryProvider.overrideWithValue(repository),
            secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
          ],
        );
        try {
          final provider = threadProvider('conversation');
          await container.read(provider.future);
          final notifier = container.read(provider.notifier);
          check(await notifier.send('reply')).equals(statusCode == 403);
          check(notifier.isRevoked).equals(statusCode == 401);
          check(
            notifier.pendingMessages,
          ).length.equals(statusCode == 401 ? 0 : 1);
        } finally {
          container.dispose();
        }
      }
    },
  );

  test(
    'send errors distinguish permanent, unavailable, and rate-limited',
    () async {
      final cases = <({Object error, bool permanent})>[
        (
          error: const ApiError<String, String>(
            statusCode: 400,
            error: 'invalid',
          ),
          permanent: true,
        ),
        (
          error: AppDataException('invalid', code: 'HTTP_ERROR_400'),
          permanent: true,
        ),
        (
          error: const ApiError<String, String>(
            statusCode: 429,
            error: 'rate limited',
          ),
          permanent: false,
        ),
        (
          error: AppDataException('rate limited', code: 'HTTP_ERROR_429'),
          permanent: false,
        ),
        (
          error: AppNetworkException('invalid', code: 'HTTP_ERROR_400'),
          permanent: true,
        ),
        (
          error: AppNetworkException('unavailable', code: 'SERVER_ERROR_503'),
          permanent: false,
        ),
        (error: AppNetworkException.serverError(400), permanent: true),
        (error: AppNetworkException.serverError(503), permanent: false),
      ];

      for (final testCase in cases) {
        final repository = _MessagesRepository()..sendError = testCase.error;
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(
              () => FakeAuthController(AuthState.authenticated(user: _user())),
            ),
            messagesRepositoryProvider.overrideWithValue(repository),
            secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
          ],
        );
        try {
          final provider = threadProvider('conversation');
          await container.read(provider.future);
          final notifier = container.read(provider.notifier);
          final sentOrRetained = await notifier.send('reply');
          check(sentOrRetained).equals(!testCase.permanent);
          check(notifier.isRevoked).isFalse();
          if (testCase.permanent) {
            check(notifier.pendingMessages).isEmpty();
          } else {
            check(notifier.pendingMessages.single.failed).isTrue();
          }
        } finally {
          container.dispose();
        }
      }
    },
  );

  test('retry shares an active send for the same client id', () async {
    final sendGate = Completer<void>();
    final repository = _MessagesRepository()..sendGate = sendGate;
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final sending = notifier.send('reply');
    final clientMessageId = notifier.pendingMessages.single.clientMessageId;
    final retrying = notifier.retry(clientMessageId);
    check(repository.sent).length.equals(1);

    sendGate.complete();
    await Future.wait([sending, retrying]);
    check(repository.sent).length.equals(1);
    check(notifier.pendingMessages).isEmpty();
  });

  test('validates text and removes permanent send failures', () async {
    final repository = _MessagesRepository()
      ..sendError = AppDataException('invalid message', code: 'HTTP_ERROR_400');
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    await check(notifier.send('   ')).throws<ArgumentError>();
    await check(
      notifier.send(List.filled(4001, 'x').join()),
    ).throws<ArgumentError>();
    check(repository.sent).isEmpty();

    repository.sendError = null;
    await notifier.send(List.filled(4000, '😀').join());
    check(repository.sent).length.equals(1);
    await check(
      notifier.send(List.filled(4001, '😀').join()),
    ).throws<ArgumentError>();
    repository.sendError = AppDataException(
      'invalid message',
      code: 'HTTP_ERROR_400',
    );
    check(await notifier.send('invalid')).isFalse();
    check(notifier.pendingMessages).isEmpty();
    check(container.read(provider).hasValue).isTrue();
    check(repository.sent).length.equals(2);
  });

  test('retry reuses the failed send client id', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);

    check(await container.read(provider.notifier).send('reply')).isTrue();
    final firstClientId = repository.sent.single.clientMessageId;
    repository.sendError = null;
    await container.read(provider.notifier).retry();

    check(
      repository.sent.map((call) => call.clientMessageId).toList(),
    ).deepEquals([firstClientId, firstClientId]);
    check(
      container
          .read(provider)
          .requireValue
          .map((message) => message.text)
          .toList(),
    ).deepEquals(['reply', 'original']);
    check(container.read(provider).requireValue).length.equals(2);
    check(container.read(provider.notifier).pendingMessages).isEmpty();
  });

  test('sends optimistically and keeps independent retry ids', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.authenticated(user: _user())),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
        secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
      ],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    check(await notifier.send('first', sessionSlug: 'room')).isTrue();
    check(await notifier.send('second')).isTrue();
    final failed = notifier.pendingMessages;
    check(failed).length.equals(2);
    check(failed.every((message) => message.failed)).isTrue();

    repository.sendError = null;
    final firstId = repository.sent.first.clientMessageId!;
    await notifier.retry(firstId);
    final retried = repository.sent.last;
    check(retried.clientMessageId).equals(firstId);
    check(retried.sessionSlug).equals('room');
    check(
      container
          .read(provider)
          .requireValue
          .where((message) => message.text == 'first'),
    ).length.equals(1);
  });

  test(
    'revoked thread clears messages and ignores subsequent operations',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      container.read(provider.notifier).clear();
      check(container.read(provider.notifier).isRevoked).isTrue();

      await container.read(provider.notifier).refresh();
      await container.read(provider.notifier).retry();
      await container.read(provider.notifier).edit('message', 'ignored');
      await container.read(provider.notifier).delete('message');
      await container.read(provider.notifier).acknowledgeRead();
      await check(
        container.read(provider.notifier).send('blocked'),
      ).throws<StateError>();

      check(container.read(provider).requireValue).isEmpty();
      check(repository.reads).equals(1);
      check(repository.sent).isEmpty();
    },
  );

  test(
    'late response from the previous account cannot replace current thread',
    () async {
      final repository = FakeMessagesRepository();
      final oldResponse = Completer<MessagePageSchema>();
      repository.onRead = (_, _) => oldResponse.future;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final oldLoad = container.read(provider.future);

      container.invalidate(provider);
      repository.onRead = (_, _) async =>
          MessagePageSchema(count: 1, items: [_message('current account')]);
      await container.read(provider.future);
      oldResponse.complete(
        MessagePageSchema(count: 1, items: [_message('previous account')]),
      );
      await oldLoad;

      check(
        container.read(provider).requireValue.single.text,
      ).equals('current account');
    },
  );

  test(
    '404 during initial load revokes the thread without publishing data',
    () async {
      final repository = FakeMessagesRepository()
        ..onRead = (_, _) async =>
            throw AppDataException('missing', code: 'HTTP_ERROR_404');
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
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
      check(repository.reads).equals(1);
    },
  );

  test(
    '404 during refresh clears the previously loaded conversation',
    () async {
      final repository = FakeMessagesRepository()
        ..onRead = (_, _) async =>
            MessagePageSchema(count: 1, items: [_message('initial')]);
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.authenticated(user: _user())),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
          secureStorageProvider.overrideWithValue(_EmptySecureStorage()),
        ],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      repository.onConversation = (_) async =>
          throw AppDataException('missing', code: 'HTTP_ERROR_404');

      await check(
        container.read(provider.notifier).refresh(),
      ).throws<AppDataException>();
      check(container.read(provider).requireValue).isEmpty();
    },
  );
}
