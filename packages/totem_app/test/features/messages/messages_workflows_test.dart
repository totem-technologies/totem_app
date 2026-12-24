import 'dart:async';

import 'package:checks/checks.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import '../auth/controllers/auth_test_support.dart';
import 'package:totem_app/features/messages/screens/messages_screen.dart';
import 'package:totem_app/features/messages/screens/thread_screen.dart';

import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository({this.failReads = false});

  bool failReads;
  bool failNextSend = false;
  int? failNextSendStatus;
  final sent = <String>[];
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
  }) => MessageSchema(
    id: text,
    conversationId: 'conversation',
    senderId: isOwn ? 'inbox-user' : 'keeper',
    text: text,
    sentAt: DateTime(2024),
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
    if (failReads) throw StateError('inbox unavailable');
    inboxPages.add(page);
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
  ) => throw UnimplementedError();

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) => throw UnimplementedError();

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

void main() {
  test(
    'thread provider prepends a sent message and preserves loaded history',
    () async {
      final repository = _FakeMessagesRepository();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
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

  testWidgets('messages refresh keeps loaded content while fetching', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    final pending = Completer<ConversationPageSchema>();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_SignedInAuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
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
        child: const MaterialApp(
          home: ThreadScreen(conversationId: 'conversation'),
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
      repository.message('Send through the UI', isOwn: true),
    );
    await tester.pump();
    await tester.pump();
    check(tester.widgetList(find.text('Send through the UI'))).isNotEmpty();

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
