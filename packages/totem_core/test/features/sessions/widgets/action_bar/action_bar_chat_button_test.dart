import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';

import '../../../../auth/controllers/auth_controller_mock.dart';
import '../../../../setup.dart';
import '../../media/test_participants.dart';
import '../../session_test_fixtures.dart';

class _FakeMessagesRepository implements MessagesRepository {
  int calls = 0;

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    calls++;
    return const ConversationPageSchema(
      count: 0,
      items: [],
      totalUnreadCount: 3,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SessionDetailSchema _messagingSessionEvent({
  bool canMessageKeeper = true,
  bool canMessageParticipants = false,
}) => SessionDetailSchema(
  slug: 'session-1',
  title: 'Session',
  space: MobileSpaceDetailSchema(
    slug: 'space-1',
    title: 'Space',
    imageLink: null,
    shortDescription: '',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      slug: const Omittable('keeper-1'),
      name: const Omittable('Keeper'),
    ),
    category: null,
    subscribers: 0,
    recurring: null,
    price: 0,
    nextEvents: const [],
  ),
  content: '',
  seatsLeft: 0,
  duration: 60,
  start: DateTime(2024),
  attending: true,
  open: true,
  started: true,
  cancelled: false,
  joinable: true,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: false,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
  canMessageKeeper: canMessageKeeper,
  canMessageParticipants: canMessageParticipants,
);

class _TestMessagesNotifier extends Notifier<List<SessionChatMessage>> {
  @override
  List<SessionChatMessage> build() => const [];

  void set(SessionChatMessage message) {
    if (!state.contains(message)) state = [...state, message];
  }

  void remove(SessionChatMessage message) =>
      state = state.where((entry) => entry != message).toList();
}

final _testMessagesProvider =
    NotifierProvider<_TestMessagesNotifier, List<SessionChatMessage>>(
      _TestMessagesNotifier.new,
    );

Finder findPendingBadge() {
  return find.byWidgetPredicate((widget) {
    if (widget is! Container) return false;
    final decoration = widget.decoration;
    if (decoration is! BoxDecoration) return false;
    return decoration.color == AppTheme.green &&
        decoration.shape == BoxShape.circle;
  });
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

  testWidgets('polls server unread count while the chat panel is closed', (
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
        sessionMessagesProvider.overrideWith((ref) => const []),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith(
          (ref) => _messagingSessionEvent(),
        ),
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));

    check(repository.calls).equals(2);
    check(
      container.read(inboxUnreadProvider('account-a')).totalUnreadCount,
    ).equals(3);
    check(tester.widgetList(findPendingBadge())).length.equals(1);
    check(container.read(sessionChatSelectedProvider)).isFalse();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('polls when either server messaging capability is enabled', (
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
        sessionMessagesProvider.overrideWith((ref) => const []),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith(
          (ref) => _messagingSessionEvent(
            canMessageKeeper: false,
            canMessageParticipants: true,
          ),
        ),
      ],
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    check(repository.calls).equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'unsending unread messages clears only the matching notification and unread state',
    (tester) async {
      await pumpWidget(
        tester,
        child: const ActionBarChatButton(),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
          sessionMessagesProvider.overrideWith(
            (ref) => ref.watch(_testMessagesProvider),
          ),
          isCurrentUserKeeperProvider.overrideWith((ref) => false),
          currentSessionEventProvider.overrideWith((ref) => null),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ActionBarChatButton)),
      );
      final messages = container.read(_testMessagesProvider.notifier);
      const first = SessionChatMessage(
        id: 'first',
        message: 'Earlier message',
        timestamp: 1,
        sender: false,
      );
      const second = SessionChatMessage(
        id: 'second',
        message: 'Unsent message',
        timestamp: 2,
        sender: false,
      );
      messages.set(first);
      await tester.pump();
      messages.set(second);
      await tester.pump();
      messages.remove(second);
      await tester.pumpAndSettle();
      check(find.text('Unsent message').evaluate()).isEmpty();
      check(find.text('Earlier message').evaluate()).isEmpty();
      check(container.read(sessionChatUnreadThreadsProvider)).contains(null);
      messages.remove(first);
      await tester.pump();
      check(container.read(sessionChatUnreadThreadsProvider)).isEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows pending badge and opens chat via the shared flag', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(_testMessagesProvider.notifier)
        .set(
          const SessionChatMessage(
            id: 'msg-1',
            sender: false,
            message: 'hello from chat',
            timestamp: 1,
          ),
        );

    await tester.pump();

    check(tester.widgetList(findPendingBadge())).length.equals(1);
    check(
      tester.widgetList(find.text('New message from Keeper')),
    ).length.equals(1);
    check(tester.widgetList(find.text('hello from chat'))).length.equals(1);

    await tester.tap(find.bySemanticsLabel('Chat'));
    await tester.pump();

    // Button only toggles the shared flag; the room screen presents chat.
    check(container.read(sessionChatSelectedProvider)).isTrue();
    check(
      tester.widgetList(find.textContaining('New message')),
    ).length.equals(0);

    // Unread clears when the open panel marks the thread read.
    container.read(sessionChatUnreadThreadsProvider.notifier).markRead(null);
    await tester.pump();
    check(tester.widgetList(findPendingBadge())).length.equals(0);
  });

  testWidgets(
    'tapping an Everyone notification opens group history and clears unread',
    (tester) async {
      const message = SessionChatMessage(
        id: 'group-history',
        sender: false,
        message: 'A message for everyone',
        timestamp: 1,
      );
      await pumpWidget(
        tester,
        child: SizedBox(
          height: 500,
          child: Consumer(
            builder: (context, ref, child) => Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (ref.watch(sessionChatSelectedProvider))
                  const Expanded(child: SessionChatPanel(embedded: true)),
                const ActionBarChatButton(),
              ],
            ),
          ),
        ),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(testAuthenticatedState(slug: 'lucas')),
          ),
          sessionMessagesProvider.overrideWith(
            (ref) => ref.watch(_testMessagesProvider),
          ),
          sessionParticipantsProvider.overrideWith(
            (ref) => [
              testParticipant('keeper-1', name: 'Heather'),
              testParticipant('lucas', name: 'Lucas'),
            ],
          ),
          keeperIdentityProvider.overrideWith((ref) => 'keeper-1'),
          isCurrentUserKeeperProvider.overrideWith((ref) => false),
          currentSessionEventProvider.overrideWith((ref) => null),
        ],
      );

      try {
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ActionBarChatButton)),
          listen: false,
        );
        await tester.pump();
        check(
          container.read(sessionChatThreadTargetProvider),
        ).equals('keeper-1');
        container.read(_testMessagesProvider.notifier).set(message);
        await tester.pump();
        check(
          container.read(sessionChatUnreadThreadsProvider).contains(null),
        ).isTrue();
        check(tester.widgetList(findPendingBadge())).length.equals(1);

        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('A message for everyone'));
        await tester.pump();
        await tester.pump();

        check(container.read(sessionChatSelectedProvider)).isTrue();
        check(container.read(sessionChatThreadTargetProvider)).isNull();
        check(
          tester.widgetList(
            find.descendant(
              of: find.byType(SessionChatPanel),
              matching: find.text('A message for everyone'),
            ),
          ),
        ).length.equals(1);
        check(
          container.read(sessionChatUnreadThreadsProvider).contains(null),
        ).isFalse();
        check(tester.widgetList(findPendingBadge())).isEmpty();
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    },
  );

  testWidgets('does not show popup for identical message instance', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    const message = SessionChatMessage(
      id: 'msg-2',
      sender: false,
      message: 'same instance',
      timestamp: 2,
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(_testMessagesProvider.notifier).set(message);
    await tester.pump();
    container.read(_testMessagesProvider.notifier).set(message);
    await tester.pump();

    check(
      tester.widgetList(find.textContaining('New message')),
    ).length.equals(1);
  });

  testWidgets('does not show popup while chat is open', (tester) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.chat);
    await tester.pump();

    container
        .read(_testMessagesProvider.notifier)
        .set(
          const SessionChatMessage(
            id: 'msg-3',
            sender: false,
            message: 'while-open',
            timestamp: 3,
          ),
        );
    await tester.pump();

    check(tester.widgetList(find.text('New message'))).length.equals(0);
    check(tester.widgetList(findPendingBadge())).length.equals(0);
  });

  testWidgets('announces a message from a thread that is not on screen', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => true),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    // Keeper is reading Everyone with chat marked open...
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.chat);
    await tester.pump();

    // ...when a private support request arrives on another thread.
    container
        .read(_testMessagesProvider.notifier)
        .set(
          SessionChatMessage(
            id: 'msg-dm',
            sender: false,
            message: 'I am struggling',
            timestamp: 4,
            recipientIdentity: 'keeper-1',
            participant: testParticipant('lucas', name: 'Lucas'),
          ),
        );
    await tester.pump();

    check(
      tester.widgetList(find.text('New message from Lucas')),
    ).length.equals(1);
  });

  testWidgets(
    'keeps other-thread unread badges visible in docked chat and clears them when read',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpWidget(
        tester,
        child: const SizedBox(
          height: 500,
          child: Column(
            children: [
              Expanded(child: SessionChatPanel(embedded: true)),
              ActionBarChatButton(),
            ],
          ),
        ),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
          sessionMessagesProvider.overrideWith(
            (ref) => ref.watch(_testMessagesProvider),
          ),
          isCurrentUserKeeperProvider.overrideWith((ref) => true),
          currentSessionEventProvider.overrideWith((ref) => null),
        ],
      );

      final context = tester.element(find.byType(ActionBarChatButton));
      final container = ProviderScope.containerOf(context, listen: false);
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pump();

      container
          .read(_testMessagesProvider.notifier)
          .set(
            SessionChatMessage(
              id: 'msg-docked-dm',
              sender: false,
              message: 'I need support',
              timestamp: 7,
              recipientIdentity: 'keeper-1',
              participant: testParticipant('lucas', name: 'Lucas'),
            ),
          );
      await tester.pump();

      check(tester.widgetList(findPendingBadge())).length.equals(1);
      check(
        tester.widgetList(find.textContaining('New message')),
      ).length.equals(1);

      container.read(sessionChatThreadTargetProvider.notifier).target = 'lucas';
      await tester.pump();
      await tester.pump();

      check(tester.widgetList(findPendingBadge())).length.equals(0);
    },
  );

  testWidgets('Chat opens the private thread that sent the notification', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: 'keeper@example.com',
                slug: const Omittable('keeper-1'),
                name: const Omittable('Bruno Keeper'),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          ),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => true),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(_testMessagesProvider.notifier)
        .set(
          SessionChatMessage(
            id: 'msg-dm',
            sender: false,
            message: 'Checking in',
            timestamp: 5,
            recipientIdentity: 'bruno-test',
            participant: testParticipant('keeper-1', name: 'Bruno Keeper'),
          ),
        );
    await tester.pump();

    check(
      tester.widgetList(find.textContaining('New message')),
    ).length.equals(1);

    await tester.tap(find.bySemanticsLabel('Chat'));
    await tester.pump();

    expect(container.read(sessionChatSelectedProvider), isTrue);
    expect(container.read(sessionChatThreadTargetProvider), 'bruno-test');
  });

  testWidgets('Chat opens the sender thread for an incoming private message', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: 'lucas@example.com',
                slug: const Omittable('lucas'),
                name: const Omittable('Lucas'),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          ),
        ),
        sessionMessagesProvider.overrideWith(
          (ref) => ref.watch(_testMessagesProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => false),
        currentSessionEventProvider.overrideWith((ref) => null),
      ],
    );

    final context = tester.element(find.byType(ActionBarChatButton));
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(_testMessagesProvider.notifier)
        .set(
          SessionChatMessage(
            id: 'msg-from-keeper',
            sender: false,
            message: 'How are you holding up?',
            timestamp: 6,
            recipientIdentity: 'lucas',
            participant: testParticipant('keeper-1', name: 'Heather'),
          ),
        );
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Chat'));
    await tester.pump();

    expect(container.read(sessionChatSelectedProvider), isTrue);
    expect(container.read(sessionChatThreadTargetProvider), 'keeper-1');
  });
}
