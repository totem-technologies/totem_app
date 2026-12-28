import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';

import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';

import '../../../../auth/controllers/auth_controller_mock.dart';
import '../../../../setup.dart';
import '../../controllers/core/session_controller_mock.dart';
import '../../session_test_fixtures.dart';

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository({this.items = const []});

  static const unreadCount = 3;
  List<ConversationSummarySchema> items;
  int totalUnreadCount = unreadCount;
  int calls = 0;

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    calls++;
    return ConversationPageSchema(
      count: items.length,
      items: items,
      totalUnreadCount: totalUnreadCount,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder findPendingBadge() {
  return find.byWidgetPredicate((widget) {
    if (widget is! Container) return false;
    final decoration = widget.decoration;
    if (decoration is! BoxDecoration) return false;
    return decoration.color == AppTheme.green &&
        decoration.shape == BoxShape.circle;
  });
}

ConversationSummarySchema _directConversation(MessageSchema message) {
  return ConversationSummarySchema(
    id: message.conversationId,
    peer: const PeerSchema(
      name: 'Peer',
      slug: 'peer',
      profileAvatarSeed: null,
      profileImage: null,
    ),
    lastMessage: message,
    latestActivityAt: message.sentAt,
    historyUpdatedAt: message.sentAt,
    isUnread: true,
    canSend: true,
  );
}

void main() {
  setUpAll(setupAppConfig);

  setUp(() {
    LeakTesting.settings = LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    );
  });

  Future<void> pumpWidget(
    WidgetTester tester, {
    required Widget child,
    List<Object?> overrides = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides.cast(),
          messageCacheProvider.overrideWithValue(
            MessageCache(SecureStorage(), enabled: false),
          ),
          userProfileProvider.overrideWith(
            (ref, slug) => Future.syncValue(
              PublicUserSchema(
                slug: Omittable(slug),
                name: Omittable(slug),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                dateCreated: DateTime(2024),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              // Production pins the bar to the bottom; without this the
              // scaffold stretches the bar and LayoutBuilder sees full width.
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'shows Direct unread and opens Direct independently of Everyone',
    (tester) async {
      final repository = _FakeMessagesRepository();
      await pumpWidget(
        tester,
        child: const ActionBarChatButton(),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ActionBarChatButton)),
        listen: false,
      );
      await tester.pumpAndSettle();
      await container.read(inboxUnreadProvider('account-a').notifier).refresh();
      await tester.pump();
      final callsBeforeIdle = repository.calls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));

      check(repository.calls).equals(callsBeforeIdle);

      check(tester.widgetList(findPendingBadge())).length.equals(1);
      check(
        container.read(sessionPresentationProvider).everyoneUnread,
      ).isFalse();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      await tester.tap(find.byType(ActionBarChatButton));
      await tester.pump();
      check(
        container.read(sessionPresentationProvider).directChatRequest,
      ).equals(1);
      check(container.read(sessionChatSelectedProvider)).isTrue();

      await tester.tap(find.byType(ActionBarChatButton));
      await tester.pump();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(tester.widgetList(findPendingBadge())).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('ignores a direct notification tapped after account switch', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
        ),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    await container.read(inboxUnreadProvider('account-a').notifier).refresh();
    final message = MessageSchema(
      id: 'message-a',
      conversationId: 'conversation-a',
      senderId: 'peer',
      text: 'Message for account A',
      sentAt: DateTime(2024),
      clientMessageId: 'client-message-a',
    );
    repository
      ..items = [_directConversation(message)]
      ..totalUnreadCount = 1;
    await container.read(inboxUnreadProvider('account-a').notifier).refresh();
    await tester.pump();

    final notificationTap = tester.widget<GestureDetector>(
      find.ancestor(
        of: find.text('Message for account A'),
        matching: find.byType(GestureDetector),
      ),
    );
    container.read(authControllerProvider.notifier).state =
        testAuthenticatedState(slug: 'account-b');
    await tester.pump();
    notificationTap.onTap!();
    await tester.pump();

    check(
      container.read(sessionPresentationProvider).panel,
    ).equals(SessionPanel.none);
    check(
      container
          .read(sessionDirectChatProvider('').notifier)
          .state
          .conversationId,
    ).isNull();
    check(
      container.read(sessionPresentationProvider).rememberedConversationId,
    ).isNull();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'seeds initial inbox silently and announces new direct messages',
    (tester) async {
      final oldMessage = MessageSchema(
        id: 'old-message',
        conversationId: 'conversation-1',
        senderId: 'peer',
        text: 'Old unread message',
        sentAt: DateTime(2024),
        clientMessageId: 'old-client-message',
      );
      final repository = _FakeMessagesRepository(
        items: [_directConversation(oldMessage)],
      );
      await pumpWidget(
        tester,
        child: const ActionBarChatButton(),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
          ),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ActionBarChatButton)),
        listen: false,
      );
      await container.read(inboxUnreadProvider('account-a').notifier).refresh();
      await tester.pump();
      check(
        tester.widgetList(find.text('Old unread message')),
      ).length.equals(0);

      final newMessage = MessageSchema(
        id: 'new-message',
        conversationId: 'conversation-1',
        senderId: 'peer',
        text: 'New direct message',
        sentAt: DateTime(2024, 1, 2),
        clientMessageId: 'new-client-message',
      );
      repository
        ..items = [_directConversation(newMessage)]
        ..totalUnreadCount = 1;
      await container.read(inboxUnreadProvider('account-a').notifier).refresh();
      await tester.pump();
      check(
        tester.widgetList(find.text('New direct message')),
      ).length.equals(1);
      final notificationTap = tester.widget<GestureDetector>(
        find.ancestor(
          of: find.text('New direct message'),
          matching: find.byType(GestureDetector),
        ),
      );
      notificationTap.onTap!();
      await tester.pump();
      check(
        container
            .read(sessionDirectChatProvider('').notifier)
            .state
            .conversationId,
      ).equals('conversation-1');
      check(
        container.read(sessionPresentationProvider).directChatMode,
      ).isTrue();
      check(
        container.read(sessionPresentationProvider).rememberedConversationId,
      ).equals('conversation-1');

      await tester.pump(const Duration(seconds: 10));
      final directChatSubscription = container.listen(
        sessionDirectChatProvider(''),
        (previous, next) {},
      );
      addTearDown(directChatSubscription.close);
      container
          .read(sessionDirectChatProvider('').notifier)
          .selectConversation('conversation-1');
      container.read(sessionPresentationProvider.notifier).openDirectChat();
      await tester.pump();
      final visibleMessage = MessageSchema(
        id: 'visible-message',
        conversationId: 'conversation-1',
        senderId: 'peer',
        text: 'Visible direct message',
        sentAt: DateTime(2024, 1, 3),
        clientMessageId: 'visible-client-message',
      );
      repository.items = [_directConversation(visibleMessage)];
      await container.read(inboxUnreadProvider('account-a').notifier).refresh();
      await tester.pump();
      check(
        tester.widgetList(find.text('Visible direct message')),
      ).length.equals(0);

      container.read(authControllerProvider.notifier).state =
          testAuthenticatedState(slug: 'account-b');
      await tester.pump();
      final accountBMessage = MessageSchema(
        id: 'account-b-existing',
        conversationId: 'conversation-1',
        senderId: 'peer',
        text: 'Account B old unread',
        sentAt: DateTime(2024, 1, 4),
        clientMessageId: 'account-b-existing-client',
      );
      repository.items = [_directConversation(accountBMessage)];
      await container.read(inboxUnreadProvider('account-b').notifier).refresh();
      await tester.pump();
      check(
        tester.widgetList(find.text('Account B old unread')),
      ).length.equals(0);

      final reusedMessageId = MessageSchema(
        id: 'new-message',
        conversationId: 'conversation-1',
        senderId: 'peer',
        text: 'Account B new message',
        sentAt: DateTime(2024, 1, 5),
        clientMessageId: 'account-b-new-client',
      );
      repository.items = [_directConversation(reusedMessageId)];
      await container.read(inboxUnreadProvider('account-b').notifier).refresh();
      await tester.pump();
      check(
        tester.widgetList(find.text('Account B new message')),
      ).length.equals(1);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows incoming Everyone unread and clears it when opened', (
    tester,
  ) async {
    final session = FakeSessionController();
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
        ),
        currentSessionProvider.overrideWith((ref) => session),
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    session
      ..addSessionChatMessage(
        const SessionChatMessage(
          message: 'Own message',
          timestamp: 0,
          id: 'own-message',
          sender: true,
          senderIdentity: 'account-a',
        ),
      )
      ..addSessionChatMessage(
        const SessionChatMessage(
          message: 'Everyone message',
          timestamp: 1,
          id: 'everyone-1',
          sender: false,
          senderIdentity: 'keeper-1',
        ),
      )
      ..addSessionChatMessage(
        const SessionChatMessage(
          message: 'Everyone duplicate',
          timestamp: 1,
          id: 'everyone-1',
          sender: false,
          senderIdentity: 'keeper-1',
        ),
      );
    await tester.pump();

    check(tester.widgetList(find.text('Own message'))).length.equals(0);
    check(tester.widgetList(find.text('Everyone message'))).length.equals(1);
    check(tester.widgetList(findPendingBadge())).length.equals(1);
    await tester.tap(find.byType(ActionBarChatButton));
    await tester.pump();

    check(container.read(sessionPresentationProvider).everyoneUnread).isFalse();
    check(tester.widgetList(findPendingBadge())).isEmpty();

    await tester.pump(const Duration(seconds: 10));
    session.addSessionChatMessage(
      const SessionChatMessage(
        message: 'Visible Everyone message',
        timestamp: 2,
        id: 'everyone-visible',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    );
    await tester.pump();
    check(
      tester.widgetList(find.text('Visible Everyone message')),
    ).length.equals(0);

    container.read(sessionPresentationProvider.notifier).openDirectChat();
    session.addSessionChatMessage(
      const SessionChatMessage(
        message: 'Another Everyone message',
        timestamp: 2,
        id: 'everyone-2',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    );
    await tester.pump();
    check(container.read(sessionPresentationProvider).everyoneUnread).isTrue();
    check(tester.widgetList(findPendingBadge())).length.equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('announces a new Everyone identity in a replacement list', (
    tester,
  ) async {
    var messages = const [
      SessionChatMessage(
        message: 'Hydrated history',
        timestamp: 1,
        id: 'hydrated-message',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    ];
    final session = FakeSessionController();
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
        ),
        currentSessionProvider.overrideWith((ref) => session),
        sessionMessagesProvider.overrideWith((ref) => messages),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    check(tester.widgetList(find.text('Hydrated history'))).length.equals(0);

    messages = const [
      SessionChatMessage(
        message: 'Replacement arrival',
        timestamp: 2,
        id: 'replacement-message',
        sender: false,
        senderIdentity: 'keeper-1',
      ),
    ];
    container.invalidate(sessionMessagesProvider);
    await tester.pump();
    check(tester.widgetList(find.text('Replacement arrival'))).length.equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('queues every incoming Everyone message', (tester) async {
    final session = FakeSessionController();
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(testAuthenticatedState(slug: 'account-a')),
        ),
        currentSessionProvider.overrideWith((ref) => session),
      ],
    );

    session
      ..addSessionChatMessage(
        const SessionChatMessage(
          message: 'First incoming',
          timestamp: 1,
          id: 'everyone-first',
          sender: false,
          senderIdentity: 'keeper-1',
        ),
      )
      ..addSessionChatMessage(
        const SessionChatMessage(
          message: 'Second incoming',
          timestamp: 2,
          id: 'everyone-second',
          sender: false,
          senderIdentity: 'keeper-1',
        ),
      );
    await tester.pump();
    check(tester.widgetList(find.text('First incoming'))).length.equals(1);
    check(tester.widgetList(find.text('Second incoming'))).length.equals(0);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    check(tester.widgetList(find.text('Second incoming'))).length.equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
