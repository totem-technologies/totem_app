import 'dart:async';

import 'package:checks/checks.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/keeper/repositories/keeper_repository.dart';
import 'package:totem_core/features/sessions/screens/keeper_profile_sheet.dart';
import 'package:totem_core/core/repositories/user_repository.dart';

import 'package:totem_core/shared/totem_icons.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import '../auth/controllers/auth_test_support.dart';
import 'package:totem_app/features/messages/screens/messages_screen.dart';
import 'package:totem_app/features/messages/screens/thread_screen.dart';

import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _FakeMessageCache extends MessageCache {
  _FakeMessageCache() : super(SecureStorage());

  @override
  Future<ConversationPageSchema?> readInbox(String account) =>
      Future.syncValue(null);

  @override
  Future<void> writeInbox(String account, ConversationPageSchema page) async {}

  @override
  Future<ConversationSummarySchema?> readConversation(
    String account,
    String id,
  ) => Future.syncValue(null);

  @override
  Future<void> writeConversation(
    String account,
    ConversationSummarySchema conversation,
  ) async {}

  @override
  Future<MessagePageSchema?> readMessages(
    String account,
    String id,
    int page,
  ) => Future.syncValue(null);

  @override
  Future<void> writeMessages(
    String account,
    String id,
    int page,
    MessagePageSchema data,
  ) async {}

  @override
  Future<void> clearAccount(String account) async {}
}

class _HeldMessageCache extends _FakeMessageCache {
  _HeldMessageCache(this.conversation, this.page);

  final ConversationSummarySchema? conversation;
  final MessagePageSchema? page;
  final conversationWrite = Completer<void>();
  final messagesWrite = Completer<void>();

  @override
  Future<ConversationSummarySchema?> readConversation(
    String account,
    String id,
  ) => Future.value(conversation);

  @override
  Future<MessagePageSchema?> readMessages(
    String account,
    String id,
    int pageNumber,
  ) => Future.value(page);

  @override
  Future<void> writeConversation(
    String account,
    ConversationSummarySchema value,
  ) => conversationWrite.future;

  @override
  Future<void> writeMessages(
    String account,
    String id,
    int pageNumber,
    MessagePageSchema value,
  ) => messagesWrite.future;
}

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository({this.failReads = false});

  bool failReads;
  int? failInboxPage;
  bool failNextSend = false;
  int? failNextSendStatus;
  final sent = <String>[];
  final edited = <String>[];
  final deleted = <String>[];
  final inboxPages = <int>[];
  Completer<ConversationPageSchema>? pendingInboxPage;
  int? pendingInboxPageNumber;
  int inboxCount = 1;
  int? inboxServerCount;
  Map<int, List<ConversationSummarySchema>>? inboxPageResults;
  String inboxAccount = 'Keeper';
  int conversationRequests = 0;
  Completer<ConversationSummarySchema>? pendingConversation;
  Completer<MessageSchema>? pendingSend;
  DateTime historyUpdatedAt = DateTime(2024);
  List<MessageSchema>? messagePageItems;

  final peer = PeerSchema(
    name: 'Keeper',
    slug: 'keeper',
    profileAvatarSeed: 'keeper-seed',
    profileImage: null,
  );

  MessageSchema message(
    String text, {
    bool isOwn = false,
    String? clientMessageId,
    DateTime? sentAt,
  }) => MessageSchema(
    id: text,
    conversationId: 'conversation',
    senderId: isOwn ? 'inbox-user' : 'keeper',
    text: text,
    sentAt: sentAt ?? DateTime(2024),
    clientMessageId: clientMessageId ?? text,
  );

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
    if (failReads) throw StateError('thread unavailable');
    final items = messagePageItems ?? [message('Earlier message')];
    return MessagePageSchema(count: items.length, items: items);
  }

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    sent.add(text);
    final pending = pendingSend;
    if (pending != null) {
      pendingSend = null;
      return pending.future;
    }
    if (failNextSendStatus case final status?) {
      failNextSendStatus = null;
      throw AppDataException('send failed', code: 'HTTP_ERROR_$status');
    }
    if (failNextSend) {
      failNextSend = false;
      throw StateError('send failed');
    }
    return message(text, isOwn: true, clientMessageId: clientMessageId);
  }

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) {
    inboxPages.add(page);
    if (failReads || page == failInboxPage) {
      throw StateError('inbox unavailable');
    }
    final pending = pendingInboxPage;
    if (pending != null && page == pendingInboxPageNumber) {
      pendingInboxPage = null;
      return pending.future;
    }
    final items =
        inboxPageResults?[page] ??
        List.generate(
          inboxCount,
          (index) => _inboxItem(
            'conversation-$inboxAccount-$page-$index',
            inboxAccount,
          ),
        );
    return Future.value(
      ConversationPageSchema(
        count: inboxServerCount ?? inboxCount,
        items: items,
        totalUnreadCount: 0,
      ),
    );
  }

  ConversationSummarySchema _inboxItem(String id, String name) =>
      ConversationSummarySchema(
        id: id,
        peer: PeerSchema(
          name: name,
          slug: name.toLowerCase(),
          profileAvatarSeed: 'keeper-seed',
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        historyUpdatedAt: historyUpdatedAt,
        isUnread: false,
        canSend: true,
      );

  @override
  Future<ConversationSummarySchema> openConversation(String recipientSlug) =>
      throw UnimplementedError();

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    edited.add('$messageId:$text');
    return message(
      text,
      isOwn: true,
      clientMessageId: messageId,
    ).copyWith(id: messageId, sentAt: DateTime.now());
  }

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) async {
    deleted.add(messageId);
    return message('', isOwn: true, clientMessageId: messageId).copyWith(
      id: messageId,
      text: null,
      deletedAt: Omittable(DateTime.now()),
      sentAt: DateTime.now(),
    );
  }

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  Future<ConversationSummarySchema> getConversation(String conversationId) {
    conversationRequests++;
    final pending = pendingConversation;
    if (pending != null) return pending.future;
    return Future.value(
      _inboxItem(
        conversationId,
        conversationRequests == 1 ? 'Keeper' : 'New keeper',
      ),
    );
  }
}

final class _TestMessageConversation extends MessageConversation {
  _TestMessageConversation(this.conversation);

  final ConversationSummarySchema conversation;

  @override
  Future<ConversationSummarySchema> build(String conversationId) async =>
      conversation;
}

final class _NoopMessageSync extends MessageSync {
  @override
  void build() {}

  @override
  void setVisibleConversation(String? conversationId) {}

  @override
  void clearVisibleConversation(String conversationId) {}
}

final class _SignedInAuthController extends AuthController {
  @override
  AuthState build() =>
      AuthState.authenticated(user: testUserSchema(slug: 'inbox-user'));

  void switchAccount(String? slug) {
    state = slug == null
        ? AuthState.unauthenticated()
        : AuthState.authenticated(user: testUserSchema(slug: slug));
  }

  void updateProfile() {
    state = AuthState.authenticated(
      user: testUserSchema(slug: user?.slug.value, name: 'Updated profile'),
    );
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

Future<ProviderContainer> _pumpThreadWithPeer(
  WidgetTester tester, {
  required String? peerSlug,
  required List<dynamic> profileOverrides,
}) async {
  final repository = _FakeMessagesRepository();
  final conversation = repository
      ._inboxItem('conversation', 'Keeper')
      .copyWith(
        peer: repository
            ._inboxItem('conversation', 'Keeper')
            .peer
            .copyWith(slug: () => peerSlug),
      );
  final container = ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(_SignedInAuthController.new),
      messageSyncProvider.overrideWith(_NoopMessageSync.new),
      messagesRepositoryProvider.overrideWithValue(repository),
      messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      messageConversationProvider(
        'conversation',
      ).overrideWith(() => _TestMessageConversation(conversation)),
      ...profileOverrides,
    ],
  );
  addTearDown(container.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: ThreadScreen(conversationId: 'conversation'),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('thread avatar opens the keeper profile sheet', (tester) async {
    var keeperLoads = 0;
    final profile = KeeperProfileSchema(
      user: PublicUserSchema(
        slug: const Omittable('keeper'),
        dateCreated: DateTime(2024),
        profileAvatarType: ProfileAvatarTypeEnum.td,
      ),
      circleCount: 0,
      monthJoined: '2024-01',
      bio: const Omittable(''),
    );
    await _pumpThreadWithPeer(
      tester,
      peerSlug: 'keeper',
      profileOverrides: [
        keeperProfileProvider('keeper').overrideWith((ref) async {
          keeperLoads++;
          return profile;
        }),
      ],
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    check(keeperLoads).equals(1);
    check(find.byType(KeeperProfileSheet).evaluate().isNotEmpty).isTrue();
  });

  for (final error in [
    const ApiError<dynamic, dynamic>(statusCode: 404),
    AppDataException('Not found', code: 'HTTP_ERROR_404'),
    AppNetworkException('Not found', code: 'HTTP_ERROR_404'),
  ]) {
    testWidgets('thread avatar opens staff participant for $error', (
      tester,
    ) async {
      final profile = PublicUserSchema(
        name: const Omittable('Staff participant'),
        isStaff: true,
        dateCreated: DateTime(2024),
        profileAvatarType: ProfileAvatarTypeEnum.td,
      );
      await _pumpThreadWithPeer(
        tester,
        peerSlug: 'participant',
        profileOverrides: [
          keeperProfileProvider('participant').overrideWith((ref) async {
            throw error;
          }),
          userProfileProvider(
            'participant',
          ).overrideWith((ref) async => profile),
        ],
      );

      await tester.tap(find.bySemanticsLabel('View Keeper profile'));
      await tester.pumpAndSettle();

      check(find.text('Staff participant').evaluate().isNotEmpty).isTrue();
      check(find.text('Sessions joined').evaluate().isNotEmpty).isTrue();
      check(find.text('Could not load profile.').evaluate().isEmpty).isTrue();
    });
  }

  testWidgets('profile lookup does not navigate after conversation changes', (
    tester,
  ) async {
    final pending = Completer<KeeperProfileSchema>();
    final profile = KeeperProfileSchema(
      user: PublicUserSchema(
        slug: const Omittable('keeper'),
        dateCreated: DateTime(2024),
        profileAvatarType: ProfileAvatarTypeEnum.td,
      ),
      circleCount: 0,
      monthJoined: '2024-01',
      bio: const Omittable(''),
    );
    final container = await _pumpThreadWithPeer(
      tester,
      peerSlug: 'keeper',
      profileOverrides: [
        keeperProfileProvider('keeper').overrideWith((ref) => pending.future),
      ],
    );

    await tester.tap(find.bySemanticsLabel('View Keeper profile'));
    await tester.pump();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ThreadScreen(conversationId: 'another-conversation'),
        ),
      ),
    );
    pending.complete(profile);
    await tester.pumpAndSettle();

    check(find.byType(KeeperProfileSheet).evaluate().isEmpty).isTrue();
  });

  testWidgets('profile lookup does not navigate when its route is covered', (
    tester,
  ) async {
    final pending = Completer<KeeperProfileSchema>();
    final profile = KeeperProfileSchema(
      user: PublicUserSchema(
        slug: const Omittable('keeper'),
        dateCreated: DateTime(2024),
        profileAvatarType: ProfileAvatarTypeEnum.td,
      ),
      circleCount: 0,
      monthJoined: '2024-01',
      bio: const Omittable(''),
    );
    await _pumpThreadWithPeer(
      tester,
      peerSlug: 'keeper',
      profileOverrides: [
        keeperProfileProvider('keeper').overrideWith((ref) => pending.future),
      ],
    );

    await tester.tap(find.bySemanticsLabel('View Keeper profile'));
    await tester.pump();
    final navigator = Navigator.of(tester.element(find.byType(ThreadScreen)));
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(builder: (_) => const Text('Covered route')),
      ),
    );
    await tester.pumpAndSettle();
    pending.complete(profile);
    await tester.pumpAndSettle();

    check(find.text('Covered route').evaluate().isNotEmpty).isTrue();
    check(find.byType(KeeperProfileSheet).evaluate().isEmpty).isTrue();
  });

  testWidgets('thread avatar shows retry feedback for non-404 errors', (
    tester,
  ) async {
    await _pumpThreadWithPeer(
      tester,
      peerSlug: 'keeper',
      profileOverrides: [
        keeperProfileProvider('keeper').overrideWith((ref) async {
          throw StateError('profile unavailable');
        }),
      ],
    );

    await tester.tap(find.bySemanticsLabel('View Keeper profile'));
    await tester.pump();

    check(find.text('Could not load profile.').evaluate().isNotEmpty).isTrue();
    check(find.text('Retry').evaluate().isNotEmpty).isTrue();
  });

  testWidgets('thread avatar is disabled when the peer has no slug', (
    tester,
  ) async {
    await _pumpThreadWithPeer(
      tester,
      peerSlug: null,
      profileOverrides: const [],
    );

    check(
      find.bySemanticsLabel('View Keeper profile').evaluate().isEmpty,
    ).isTrue();
  });
  testWidgets(
    'cached thread messages show while the conversation request is pending',
    (tester) async {
      final repository = _FakeMessagesRepository();
      final pendingConversation = Completer<ConversationSummarySchema>();
      repository.pendingConversation = pendingConversation;
      final cache = _HeldMessageCache(
        repository._inboxItem('conversation', 'Keeper'),
        MessagePageSchema(
          count: 1,
          items: [repository.message('Cached message')],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messageSyncProvider.overrideWith(_NoopMessageSync.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(() async {
        pendingConversation.complete(
          repository._inboxItem('conversation', 'Keeper'),
        );
        cache.conversationWrite.complete();
        cache.messagesWrite.complete();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ThreadScreen(conversationId: 'conversation'),
          ),
        ),
      );
      await tester.pump();

      check(find.text('Cached message').evaluate().isNotEmpty).isTrue();
      check(find.byType(CircularProgressIndicator).evaluate().isEmpty).isTrue();
    },
  );

  testWidgets('thread can navigate back while its server summary is pending', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    final pendingConversation = Completer<ConversationSummarySchema>();
    repository.pendingConversation = pendingConversation;
    final cache = _HeldMessageCache(
      null,
      MessagePageSchema(
        count: 1,
        items: [repository.message('Cached message')],
      ),
    );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messageSyncProvider.overrideWith(_NoopMessageSync.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(cache),
      ],
    );
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Home')),
        GoRoute(
          path: '/thread',
          builder: (_, _) => const ThreadScreen(
            conversationId: 'conversation',
            sessionSlug: 'session',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(router.dispose);
    addTearDown(() async {
      pendingConversation.complete(
        repository._inboxItem('conversation', 'Keeper'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    unawaited(router.push('/thread'));
    await tester.pump();
    await tester.pump();

    check(find.text('Cached message').evaluate().isNotEmpty).isTrue();
    check(find.text('⋮').evaluate().isNotEmpty).isTrue();
    await tester.tap(find.byType(TotemIcon).first);
    await tester.pump();

    check(find.text('Home').evaluate().isNotEmpty).isTrue();
    check(pendingConversation.isCompleted).isFalse();
  });

  test(
    'thread provider resolves server messages while cache writes are pending',
    () async {
      final repository = _FakeMessagesRepository()
        ..messagePageItems = [
          MessageSchema(
            id: 'server-message',
            conversationId: 'conversation',
            senderId: 'keeper',
            text: 'Server message',
            sentAt: DateTime(2024),
            clientMessageId: 'server-message',
          ),
        ];
      final cache = _HeldMessageCache(
        repository._inboxItem('conversation', 'Keeper'),
        null,
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);

      final messages = await container.read(
        threadProvider('conversation').future,
      );

      check(messages.single.text).equals('Server message');
      check(cache.conversationWrite.isCompleted).isFalse();
      check(cache.messagesWrite.isCompleted).isFalse();
      cache.conversationWrite.complete();
      cache.messagesWrite.complete();
    },
  );

  test(
    'thread provider prepends a sent message and preserves loaded history',
    () async {
      final repository = _FakeMessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_FakeMessageCache()),
        ],
      );
      addTearDown(container.dispose);

      final provider = threadProvider('conversation');
      final initial = await container.read(provider.future);
      check(initial.single.text).equals('Earlier message');

      await container.read(provider.notifier).send('A reply');

      final messages = container.read(provider).requireValue;
      check(
        messages.map((message) => message.text).toList(),
      ).deepEquals(['A reply', 'Earlier message']);
      check(repository.sent).deepEquals(['A reply']);
    },
  );

  test(
    'failed sends can retry while permanent initial failures are discarded',
    () async {
      final repository = _FakeMessagesRepository()..failNextSend = true;
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_FakeMessageCache()),
        ],
      );
      addTearDown(container.dispose);

      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);
      check(await notifier.send('Retry me')).isTrue();
      final id = notifier.pendingMessages.single.clientMessageId;
      check(notifier.pendingMessages.single.failed).isTrue();
      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.text)
            .toList(),
      ).deepEquals(['Earlier message']);

      await notifier.retry(id);
      check(notifier.pendingMessages).isEmpty();
      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.text)
            .toList(),
      ).deepEquals(['Retry me', 'Earlier message']);

      repository.failNextSendStatus = 422;
      check(await notifier.send('Keep this draft')).isFalse();
      check(notifier.pendingMessages).isEmpty();

      repository.failNextSend = true;
      check(await notifier.send('Retry permanently')).isTrue();
      final permanentId = notifier.pendingMessages.single.clientMessageId;
      repository.failNextSendStatus = 422;
      var retryFailed = false;
      try {
        await notifier.retry(permanentId);
      } on AppDataException {
        retryFailed = true;
      }
      check(retryFailed).isTrue();
      check(notifier.pendingMessages.single.permanentFailure).isTrue();
      await notifier.retry(permanentId);
      check(repository.sent).deepEquals([
        'Retry me',
        'Retry me',
        'Keep this draft',
        'Retry permanently',
        'Retry permanently',
      ]);
      check(
        notifier.pendingMessages.single.clientMessageId,
      ).equals(permanentId);
    },
  );

  testWidgets('initial inbox failure can be retried from the screen', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository(failReads: true);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    check(find.text('Could not load messages.').evaluate().isNotEmpty).isTrue();

    repository.failReads = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('pagination failure keeps loaded messages and can be retried', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository()
      ..inboxCount = 50
      ..inboxServerCount = 100
      ..failInboxPage = 2;
    repository.inboxPageResults = {
      1: List.generate(
        50,
        (index) => repository._inboxItem('loaded-$index', 'Loaded keeper'),
      ),
      2: [repository._inboxItem('next-page', 'Next keeper')],
    };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await tester.pump();
    await tester.pump();
    check(repository.inboxPages).deepEquals([1, 2]);
    check(find.text('Loaded keeper').evaluate().isNotEmpty).isTrue();
    check(
      find.text('Could not load more. Retry').evaluate().isNotEmpty,
    ).isTrue();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -100));
    await tester.pump();
    check(repository.inboxPages).deepEquals([1, 2]);

    repository.failInboxPage = null;
    await tester.tap(find.text('Could not load more. Retry'));
    await tester.pump();
    await tester.pump();
    check(repository.inboxPages).deepEquals([1, 2, 2]);
    check(find.text('Next keeper').evaluate().isNotEmpty).isTrue();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets(
    'refresh failure retries refresh without dropping loaded messages',
    (tester) async {
      final repository = _FakeMessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_FakeMessageCache()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: MessagesScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();
      check(tester.widgetList(find.text('Keeper'))).length.equals(1);

      repository.failReads = true;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
      check(tester.widgetList(find.text('Keeper'))).length.equals(1);
      check(
        find.text('Could not refresh messages. Retry').evaluate().isNotEmpty,
      ).isTrue();

      repository.failReads = false;
      await tester.tap(find.text('Could not refresh messages. Retry'));
      await tester.pump();
      await tester.pump();
      check(repository.inboxPages).deepEquals([1, 1, 1]);
      check(tester.widgetList(find.text('Keeper'))).length.equals(1);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
  );

  testWidgets('messages refresh keeps loaded content while fetching', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    final pending = Completer<ConversationPageSchema>();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);

    repository.pendingInboxPage = pending;
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);
    check(repository.inboxPages).deepEquals([1, 1]);

    pending.complete(
      const ConversationPageSchema(count: 0, items: [], totalUnreadCount: 0),
    );
    await refresh;
    await tester.pump();
    await tester.pump();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('overlapping full pages still allow loading the next page', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository()..inboxServerCount = 101;
    repository.inboxPageResults = {
      1: List.generate(
        50,
        (index) => repository._inboxItem('page-1-$index', 'Page 1'),
      ),
      2: [
        repository._inboxItem('page-1-49', 'Duplicate'),
        ...List.generate(
          49,
          (index) => repository._inboxItem('page-2-$index', 'Page 2'),
        ),
      ],
      3: [repository._inboxItem('page-3-final', 'Page 3')],
    };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    await tester.pump();
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Page 3'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    check(repository.inboxPages).deepEquals([1, 2, 3]);
    check(tester.widgetList(find.text('Page 3'))).length.equals(1);

    for (var refreshCount = 0; refreshCount < 2; refreshCount++) {
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
    }
    check(repository.inboxPages).deepEquals([1, 2, 3, 1, 2, 3, 1, 2, 3]);
  });

  testWidgets('account switch clears inbox and ignores an in-flight old page', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository()..inboxCount = 50;
    final auth = _SignedInAuthController();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper')).isNotEmpty).isTrue();

    final blockedPage = Completer<ConversationPageSchema>();
    repository
      ..pendingInboxPage = blockedPage
      ..pendingInboxPageNumber = 2
      ..inboxServerCount = 100
      ..inboxPageResults = {
        1: List.generate(
          50,
          (index) =>
              repository._inboxItem('new-before-switch-$index', 'Keeper'),
        ),
      };
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pump();
    check(repository.inboxPages).deepEquals([1, 1]);

    repository
      ..inboxAccount = 'New keeper'
      ..inboxCount = 1
      ..inboxPageResults = null;
    auth.switchAccount('second-account');
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(0);
    check(tester.widgetList(find.text('New keeper'))).length.equals(1);

    check(tester.widgetList(find.text('New keeper'))).length.equals(1);
    check(tester.widgetList(find.text('Keeper'))).length.equals(0);

    final requestsBeforeSignOut = repository.inboxPages.length;
    auth.switchAccount(null);
    await tester.pump();
    check(tester.widgetList(find.text('New keeper'))).length.equals(0);
    check(repository.inboxPages.length).equals(requestsBeforeSignOut);

    blockedPage.complete(
      ConversationPageSchema(
        count: 1,
        items: [
          ConversationSummarySchema(
            id: 'late-old-account',
            peer: repository.peer,
            lastMessage: null,
            latestActivityAt: DateTime(2024),
            historyUpdatedAt: DateTime(2024),
            isUnread: false,
            canSend: true,
          ),
        ],
        totalUnreadCount: 0,
      ),
    );
    await refresh;
    await tester.pump();
    check(tester.widgetList(find.text('New keeper'))).length.equals(0);
    check(tester.widgetList(find.text('Keeper'))).length.equals(0);
  });

  testWidgets('thread hides the previous account summary while reloading', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    final auth = _SignedInAuthController();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        messageSyncProvider.overrideWith(_NoopMessageSync.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(_FakeMessageCache()),
      ],
    );
    addTearDown(container.dispose);
    final conversationProvider = messageConversationProvider('conversation');
    final conversationSubscription = container.listen(
      conversationProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(conversationSubscription.close);
    check(
      (await container.read(conversationProvider.future)).peer.name,
    ).equals('Keeper');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: const ThreadScreen(conversationId: 'conversation'),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    await tester.pump();
    await container.read(threadProvider('conversation').future);
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);

    final pendingSend = Completer<MessageSchema>();
    repository.pendingSend = pendingSend;
    await tester.enterText(find.byType(TextField), 'Send through the UI');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-input-send')));
    await tester.pump();
    check(repository.sent).deepEquals(['Send through the UI']);
    check(tester.widgetList(find.text('Send through the UI'))).isNotEmpty();
    auth.updateProfile();
    await tester.pump();
    check(tester.widgetList(find.text('Send through the UI'))).isNotEmpty();
    pendingSend.complete(
      repository.message(
        'Send through the UI',
        isOwn: true,
        sentAt: DateTime.now(),
      ),
    );
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Send through the UI'))).isNotEmpty();

    final sentBubble = find.text('Send through the UI').first;
    await tester.ensureVisible(sentBubble);
    await tester.longPress(sentBubble);
    await tester.pump();
    check(find.text('Edit message').evaluate().isNotEmpty).isTrue();
    check(find.text('Delete message').evaluate().isNotEmpty).isTrue();
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.byType(TextFormField),
      ),
      'Edited through UI',
    );
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump();
    check(
      repository.edited,
    ).deepEquals(['Send through the UI:Edited through UI']);
    check(find.text('Edited through UI').evaluate().isNotEmpty).isTrue();

    await tester.longPress(find.text('Edited through UI').first);
    await tester.pump();
    await tester.tap(find.text('Delete message'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Delete'),
      ),
    );
    await tester.pump();
    await tester.pump();
    check(repository.deleted).deepEquals(['Send through the UI']);
    check(find.text('Edited through UI').evaluate().isEmpty).isTrue();

    repository
      ..historyUpdatedAt = DateTime(2025)
      ..messagePageItems = [
        repository.message('Updated history'),
        repository.message('Earlier message'),
        repository.message('Send through the UI', isOwn: true),
      ];
    await container.read(threadProvider('conversation').notifier).refresh();
    await tester.pump();
    check(tester.widgetList(find.text('Updated history'))).isNotEmpty();
    check(tester.widgetList(find.text('Send through the UI'))).isNotEmpty();

    await tester.enterText(find.byType(TextField), 'unsent draft');

    final sameAccountRefresh = Completer<ConversationSummarySchema>();
    repository.pendingConversation = sameAccountRefresh;
    container.invalidate(conversationProvider);
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);
    check(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
    ).equals('unsent draft');

    sameAccountRefresh.complete(
      repository._inboxItem('conversation', 'Keeper'),
    );
    await tester.pump();
    await tester.pump();

    final failedSameAccountRefresh = Completer<ConversationSummarySchema>();
    repository.pendingConversation = failedSameAccountRefresh;
    container.invalidate(conversationProvider);
    await tester.pump();
    failedSameAccountRefresh.completeError(AppNetworkException.timeout());
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Keeper'))).length.equals(1);
    check(tester.widgetList(find.text('Earlier message'))).isNotEmpty();

    final pendingConversation = Completer<ConversationSummarySchema>();
    repository.pendingConversation = pendingConversation;
    auth.switchAccount('second-account');
    await tester.pump();
    await tester.pump();

    check(tester.widgetList(find.text('Keeper'))).length.equals(0);
    check(tester.widgetList(find.text('Earlier message'))).length.equals(0);
    check(
      tester.widgetList(find.byType(CircularProgressIndicator)),
    ).isNotEmpty();

    pendingConversation.complete(
      repository._inboxItem('conversation', 'New keeper'),
    );
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('New keeper'))).length.equals(1);
    check(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
    ).equals('');
    await tester.enterText(find.byType(TextField), 'user B draft');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ThreadScreen(conversationId: 'other-conversation'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    check(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
    ).equals('');

    final deniedRefresh = Completer<ConversationSummarySchema>();
    repository.pendingConversation = deniedRefresh;
    final otherConversationProvider = messageConversationProvider(
      'other-conversation',
    );
    container.invalidate(otherConversationProvider);
    await tester.pump();
    deniedRefresh.completeError(StateError('404'));
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('New keeper'))).length.equals(0);
    check(
      tester.widgetList(find.text('Could not load conversation.')),
    ).isNotEmpty();

    final requestsBeforeRevocation = repository.conversationRequests;
    auth.switchAccount(null);
    await tester.pump();
    await tester.pump();
    check(repository.conversationRequests).equals(requestsBeforeRevocation);
    check(
      tester.widgetList(find.text('Could not load conversation.')),
    ).isNotEmpty();
    check(tester.widgetList(find.text('Earlier message'))).length.equals(0);
    check(tester.widgetList(find.text('New keeper'))).length.equals(0);
  });

  testWidgets('messages screen gives a recoverable error state', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository(failReads: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(_FakeMessageCache()),
        ],
        child: const MaterialApp(home: MessagesScreen()),
      ),
    );
    await tester.pump();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    check(
      tester.widgetList(find.text('Could not load messages.')),
    ).length.equals(1);
  });
}
