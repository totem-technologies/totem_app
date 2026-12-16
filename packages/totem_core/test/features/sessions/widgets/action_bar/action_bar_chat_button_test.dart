import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';
import 'package:totem_test_support/fake_auth_controller.dart';

import '../../controllers/core/session_controller_mock.dart';
import '../../media/test_participants.dart';
import '../../session_test_fixtures.dart';

SessionChatService? _testChat;
String? _testLocalIdentity;

class _TestThreadTarget extends SessionChatThreadTarget {
  @override
  String? build() => null;

  @override
  void selectThread(String? identity) => state = identity;
}

class _TestMessagesNotifier extends Notifier<List<SessionChatMessage>> {
  @override
  List<SessionChatMessage> build() => const [];

  void set(SessionChatMessage message) => setAll([...state, message]);

  void setAll(List<SessionChatMessage> messages) {
    for (final message in messages) {
      if (!state.contains(message)) {
        if (_testLocalIdentity == null) {
          _testChat?.add(message);
        } else {
          _testChat?.markUnread(
            message.threadTargetFor(_testLocalIdentity),
            message: message,
          );
        }
      }
    }
    state = messages;
  }

  void remove(SessionChatMessage message) {
    _testChat?.removeUnreadMessage(message.threadTargetFor(null), message);
    state = state.where((entry) => entry != message).toList();
  }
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
  setUp(() {
    _testLocalIdentity = null;
    LeakTesting.settings = LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    );
  });

  Future<void> pumpWidget(
    WidgetTester tester, {
    required Widget child,
    List<Object?> overrides = const [],
  }) async {
    final fixture = FakeSessionControllerFixture();
    final session = FakeSessionController(fixture: fixture);
    _testChat = fixture.chat;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionScopeProvider.overrideWithValue(
            const SessionOptions(
              sessionSlug: 'test-session',
              token: 'test-token',
              cameraEnabled: false,
              microphoneEnabled: false,
              speakerEnabled: true,
              cameraOptions: SessionController.defaultCameraCaptureOptions,
            ),
          ),
          localParticipantIdentityProvider.overrideWithValue(null),
          currentSessionProvider.overrideWith((ref) => session),
          currentSessionStateProvider.overrideWith((ref) => null),
          ...overrides.cast(),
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
    'session unread owner processes multiple arrivals without button',
    (tester) async {
      await pumpWidget(
        tester,
        child: Consumer(
          builder: (context, ref, child) {
            ref.watch(sessionChatUnreadThreadsProvider);
            return const SizedBox.shrink();
          },
        ),
        overrides: [
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
          sessionMessagesProvider.overrideWith(
            (ref) => ref.watch(_testMessagesProvider),
          ),
        ],
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Consumer)),
      );
      container.read(_testMessagesProvider.notifier).setAll([
        SessionChatMessage(
          id: 'one',
          sender: false,
          message: 'one',
          timestamp: 1,
          recipientIdentity: 'local',
          participant: testParticipant('peer-one'),
        ),
        SessionChatMessage(
          id: 'two',
          sender: false,
          message: 'two',
          timestamp: 2,
          recipientIdentity: 'local',
          participant: testParticipant('peer-two'),
        ),
      ]);
      await tester.pump();
      await tester.pump();

      check(container.read(sessionChatUnreadThreadsProvider))
        ..contains('peer-one')
        ..contains('peer-two');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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
      await tester.pump();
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

  testWidgets('announces the newest batch message outside the open thread', (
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
        sessionParticipantsProvider.overrideWith(
          (ref) => [testParticipant('peer-one'), testParticipant('peer-two')],
        ),
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.chat);
    container
        .read(sessionChatThreadTargetProvider.notifier)
        .selectThread('peer-two');
    await tester.pump();

    container.read(_testMessagesProvider.notifier).setAll([
      SessionChatMessage(
        id: 'peer-one-message',
        sender: false,
        message: 'Peer one needs help',
        timestamp: 1,
        recipientIdentity: 'local',
        participant: testParticipant('peer-one'),
      ),
      SessionChatMessage(
        id: 'peer-two-message',
        sender: false,
        message: 'Peer two needs help',
        timestamp: 2,
        recipientIdentity: 'local',
        participant: testParticipant('peer-two'),
      ),
    ]);
    await tester.pump();
    await tester.pump();

    check(tester.widgetList(find.text('Peer one needs help'))).length.equals(1);
    check(tester.widgetList(find.text('Peer two needs help'))).isEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('skips a pending notification when its thread becomes visible', (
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
      ],
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    );
    container
        .read(_testMessagesProvider.notifier)
        .set(
          SessionChatMessage(
            id: 'visible-before-frame',
            sender: false,
            message: 'Already visible',
            timestamp: 1,
            recipientIdentity: 'local',
            participant: testParticipant('peer'),
          ),
        );
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.chat);
    container
        .read(sessionChatThreadTargetProvider.notifier)
        .selectThread('peer');
    await tester.pump();
    await tester.pump();

    check(find.text('Already visible').evaluate()).isEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('drops a pending notification when its message is unsent', (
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
      ],
    );

    final messages = ProviderScope.containerOf(
      tester.element(find.byType(ActionBarChatButton)),
      listen: false,
    ).read(_testMessagesProvider.notifier);
    const message = SessionChatMessage(
      id: 'unsent-before-frame',
      sender: false,
      message: 'This was unsent',
      timestamp: 1,
    );
    messages
      ..set(message)
      ..remove(message);
    await tester.pump();
    await tester.pump();

    check(find.text('This was unsent').evaluate()).isEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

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
    await tester.pump();

    check(tester.widgetList(findPendingBadge())).length.equals(1);
    check(
      tester.widgetList(find.text('New message from Keeper')),
    ).length.equals(1);
    check(tester.widgetList(find.text('hello from chat'))).length.equals(1);

    await tester.tap(find.bySemanticsLabel('Chat'));
    await tester.pump();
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
        sessionParticipantsProvider.overrideWith((ref) => const []),
        keeperIdentityProvider.overrideWith((ref) => null),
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
    await tester.pump();

    check(
      tester.widgetList(find.text('New message from Lucas')),
    ).length.equals(1);
    await tester.pumpWidget(const SizedBox.shrink());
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
      await tester.pump();

      check(tester.widgetList(findPendingBadge())).length.equals(1);
      check(
        tester.widgetList(find.textContaining('New message')),
      ).length.equals(1);

      container
          .read(sessionChatThreadTargetProvider.notifier)
          .selectThread('lucas');
      await tester.pump();
      await tester.pump();

      check(tester.widgetList(findPendingBadge())).length.equals(0);
    },
  );

  testWidgets('Chat opens the private thread that sent the notification', (
    tester,
  ) async {
    _testLocalIdentity = 'keeper-1';
    await pumpWidget(
      tester,
      child: const ActionBarChatButton(),
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(
              user: UserSchema(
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
        sessionParticipantsProvider.overrideWith((ref) => const []),
        keeperIdentityProvider.overrideWith((ref) => null),
        sessionChatThreadTargetProvider.overrideWith(_TestThreadTarget.new),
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
