import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/repositories/user_repository.dart';

import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/media/session_transport_factory_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'package:totem_core/features/sessions/widgets/session_keyboard_shortcuts.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../controllers/core/session_controller_mock.dart';
import '../controllers/features/session_device_controller_mock.dart';
import '../media/test_participants.dart';
import '../session_test_fixtures.dart';
import '../session_test_mocks.dart';
import '../transport/fake_session_transport.dart';

class _ChatTestController extends SessionController {
  _ChatTestController(this.transport, this.initial);

  @override
  final SessionTransport transport;
  final SessionRoomState initial;

  @override
  SessionRoomState build(SessionOptions options) {
    super.build(options);
    return initial;
  }

  void updateRoom(RoomState room) => state = SessionRoomState(
    connection: state.connection,
    participants: state.participants,
    turn: SessionTurnState(roomState: room),
  );
}

class _TestMessagesNotifier extends Notifier<List<SessionChatMessage>> {
  _TestMessagesNotifier(this._initial);

  final List<SessionChatMessage> _initial;

  @override
  List<SessionChatMessage> build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(List<SessionChatMessage> value) {
    state = value;
  }
}

class _TestParticipantsNotifier extends Notifier<List<ParticipantInfo>> {
  _TestParticipantsNotifier(this.initial);

  final List<ParticipantInfo> initial;

  @override
  List<ParticipantInfo> build() => initial;

  void add(ParticipantInfo participant) => state = [...state, participant];

  void remove(ParticipantInfo participant) =>
      state = state.where((item) => item != participant).toList();
}

class _ChatSheetHarness {
  const _ChatSheetHarness({
    required this.container,
    required this.messagesProvider,
  });

  final ProviderContainer container;
  final NotifierProvider<_TestMessagesNotifier, List<SessionChatMessage>>
  messagesProvider;
}

class _FakeMessagesRepository extends Mock implements MessagesRepository {}

SessionDetailSchema _createSessionEvent() {
  return SessionDetailSchema(
    slug: 'session-1',
    title: 'session',
    space: MobileSpaceDetailSchema(
      slug: 'space-1',
      title: 'Space',
      imageLink: null,
      shortDescription: 'A test space.',
      content: '',
      author: PublicUserSchema(
        profileAvatarType: ProfileAvatarTypeEnum.td,
        dateCreated: DateTime(2024),
        slug: const Omittable('keeper-1'),
        name: const Omittable('Heather'),
      ),
      category: null,
      subscribers: 0,
      recurring: null,
      price: 0,
      nextEvents: const [],
    ),
    content: '',
    seatsLeft: 10,
    duration: 60,
    start: DateTime(2024, 1, 1, 10),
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
  );
}

SessionRoomState _createSessionState({
  List<SessionChatMessage> messages = const [],
  List<ParticipantInfo>? participants,
}) {
  return SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connected,
      state: RoomConnectionState.connected,
    ),
    participants: ParticipantsState(
      participants:
          participants ??
          [
            testParticipant('keeper-1', name: 'Heather'),
            testParticipant('lucas', name: 'Lucas'),
          ],
    ),
    turn: const SessionTurnState(
      roomState: RoomState(
        keeper: 'keeper-1',
        nextSpeaker: Omittable(''),
        currentSpeaker: Omittable(''),
        status: RoomStatus.active,
        turnState: TurnState.idle,
        sessionSlug: 'session-1',
        statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
        talkingOrder: <String>[],
        version: 1,
        roundNumber: 1,
      ),
    ),
  );
}

List<Object?> _sharedOverrides({
  required bool isKeeper,
  required List<SessionChatMessage> messages,
  required SessionController session,
  required AuthState authState,
  bool overrideMessages = true,
  RoomScreen currentScreen = RoomScreen.listening,
  List<ParticipantInfo>? participants,
  bool canMessageParticipants = false,
  bool canMessageKeeper = false,
  List<ConversationSummarySchema> conversations = const [],
}) {
  return [
    authControllerProvider.overrideWith(() => FakeAuthController(authState)),
    currentSessionProvider.overrideWith((ref) => session),
    conversationsProvider.overrideWith((ref) => conversations),
    if (overrideMessages) sessionMessagesProvider.overrideWithValue(messages),
    currentSessionEventProvider.overrideWith(
      (ref) => _createSessionEvent().copyWith(
        canMessageParticipants: () => canMessageParticipants,
        canMessageKeeper: () => canMessageKeeper,
      ),
    ),
    currentSessionStateProvider.overrideWithValue(
      _createSessionState(messages: messages, participants: participants),
    ),
    admittedSessionParticipantIdentitiesProvider.overrideWith(
      () => TestAdmittedSessionParticipantIdentities({
        'keeper-1',
        ...?participants?.map((participant) => participant.identity),
        if (participants == null) 'lucas',
      }),
    ),
    isCurrentUserKeeperProvider.overrideWith((ref) => isKeeper),
    resolveCurrentScreenProvider.overrideWith((ref) => currentScreen),
    userProfileProvider.overrideWith(
      (ref, slug) => Future.syncValue(
        PublicUserSchema(
          slug: Omittable(slug),
          name: Omittable(slug == 'keeper-1' ? 'Heather' : 'Mocked User $slug'),
          profileAvatarType: ProfileAvatarTypeEnum.td,
          dateCreated: DateTime(2024),
        ),
      ),
    ),
  ];
}

void main() {
  setUpAll(() {
    AppConfig.instance = AppConfig(
      environment: Environment.development,
      apiUrl: 'https://example.com',
      liveKitUrl: 'wss://example.com',
      maxPinAttempts: 3,
      vapidKey: '',
      analyticsEnabled: false,
      sentryDsn: null,
      posthogApiKey: null,
      posthogHost: '',
      privacyPolicyUrl: Uri.parse('https://example.com/privacy'),
      termsOfServiceUrl: Uri.parse('https://example.com/terms'),
      communityGuidelinesUrl: Uri.parse('https://example.com/guidelines'),
    );
  });

  Future<void> pumpChatSheet(
    WidgetTester tester, {
    required bool isKeeper,
    required List<SessionChatMessage> messages,
    required SessionController session,
    required AuthState authState,
    RoomScreen currentScreen = RoomScreen.listening,
    List<ParticipantInfo>? participants,
    NotifierProvider<_TestParticipantsNotifier, List<ParticipantInfo>>?
    participantsProvider,
    bool useScaffold = true,
    bool canMessageParticipants = false,
    bool canMessageKeeper = false,
    List<ConversationSummarySchema> conversations = const [],
    MessagesRepository? messagesRepository,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._sharedOverrides(
            isKeeper: isKeeper,
            messages: messages,
            session: session,
            authState: authState,
            currentScreen: currentScreen,
            participants: participants,
            canMessageParticipants: canMessageParticipants,
            canMessageKeeper: canMessageKeeper,
            conversations: conversations,
          ).cast(),
          if (messagesRepository != null)
            messagesRepositoryProvider.overrideWithValue(messagesRepository),
          if (participantsProvider != null)
            sessionParticipantsProvider.overrideWith(
              (ref) => ref.watch(participantsProvider),
            ),
        ],
        child: MaterialApp(
          home: SessionKeyboardShortcuts(
            child: useScaffold
                ? const Scaffold(body: SessionChatPanel())
                : const SessionChatPanel(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<_ChatSheetHarness> pumpChatSheetWithMutableMessages(
    WidgetTester tester, {
    required bool isKeeper,
    required List<SessionChatMessage> messages,
    required SessionController session,
    required AuthState authState,
    RoomScreen currentScreen = RoomScreen.listening,
  }) async {
    final messagesProvider =
        NotifierProvider<_TestMessagesNotifier, List<SessionChatMessage>>(
          () => _TestMessagesNotifier(messages),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._sharedOverrides(
            isKeeper: isKeeper,
            messages: messages,
            overrideMessages: false,
            session: session,
            authState: authState,
            currentScreen: currentScreen,
          ).cast(),
          sessionMessagesProvider.overrideWith(
            (ref) => ref.watch(messagesProvider),
          ),
        ],
        child: const MaterialApp(
          home: SessionKeyboardShortcuts(
            child: Scaffold(body: SessionChatPanel()),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SessionChatPanel)),
      listen: false,
    );

    return _ChatSheetHarness(
      container: container,
      messagesProvider: messagesProvider,
    );
  }

  group('SessionChatSheet', () {
    final groupParticipants = [
      testParticipant('keeper-1', name: 'Heather'),
      testParticipant('lucas', name: 'Lucas'),
      testParticipant('third', name: 'Third'),
    ];
    late MockSessionController session;
    late MockSessionMessagingController messaging;
    late MockSessionDeviceController devices;

    setUp(() {
      session = MockSessionController();
      messaging = MockSessionMessagingController();
      devices = MockSessionDeviceController();
      when(() => session.messaging).thenReturn(messaging);
      when(() => session.devices).thenReturn(devices);
      when(
        () => messaging.sendMessage(
          any(),
          recipientIdentity: any(named: 'recipientIdentity'),
        ),
      ).thenAnswer((_) async => true);
      when(() => messaging.sendReaction(any())).thenAnswer((_) async {});
      when(
        () => devices.turnOn(MediaKind.microphone),
      ).thenAnswer((_) async => const TurnedOn());
      when(() => devices.disableMicrophone()).thenAnswer((_) async {});
      when(
        () => devices.turnOn(MediaKind.camera),
      ).thenAnswer((_) async => const TurnedOn());
      when(() => devices.disableCamera()).thenAnswer((_) async {});
      when(() => devices.isMicrophoneEnabled).thenReturn(false);
      when(() => devices.isCameraEnabled).thenReturn(false);
    });

    Future<void> runOnDesktop(AsyncCallback body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    for (final input in ['mouse', 'keyboard', 'touch']) {
      testWidgets(
        'Keeper can unsend only their own private message using $input',
        (tester) async {
          debugDefaultTargetPlatformOverride = input == 'touch'
              ? TargetPlatform.android
              : TargetPlatform.macOS;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          if (input == 'touch') {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(390, 844);
            addTearDown(tester.view.reset);
          } else if (input == 'mouse') {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(1280, 900);
            addTearDown(tester.view.reset);
          }
          final participants = groupParticipants.take(2).toList();
          final peer = participants.last;
          final transport = FakeSessionTransport()
            ..localIdentity = 'keeper-1'
            ..connectionState = SessionTransportConnectionState.connected
            ..participants = participants;
          addTearDown(transport.dispose);
          final keeper = FakeSessionController()
            ..mockState = _createSessionState(participants: participants)
            ..mockTransport = transport
            ..isCurrentUserKeeperValue = true;
          void addHistory(int index) => keeper.chat.add(
            SessionChatMessage(
              id: 'peer-$index',
              message: 'Other message $index',
              timestamp: index,
              sender: false,
              participant: peer,
              recipientIdentity: 'keeper-1',
            ),
          );
          for (var i = 0; i < 4; i++) {
            addHistory(i);
          }
          if (input == 'mouse') {
            await keeper.chat.send(
              'Another Keeper message',
              recipientIdentity: peer.identity,
            );
          }
          await keeper.chat.send(
            'Keeper message',
            recipientIdentity: peer.identity,
          );
          for (var i = 4; i < 24; i++) {
            addHistory(i);
          }
          final controller = ScrollController();
          addTearDown(controller.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ..._sharedOverrides(
                  isKeeper: true,
                  messages: const [],
                  session: keeper,
                  authState: AuthState.unauthenticated(),
                  overrideMessages: false,
                  participants: participants,
                ).cast(),
              ],
              child: MaterialApp(
                home: Scaffold(
                  body: input == 'touch'
                      ? SessionChatPanel(scrollController: controller)
                      : Stack(
                          children: [
                            DockedSessionSidePanel(
                              open: true,
                              child: SessionChatPanel(
                                embedded: true,
                                scrollController: controller,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          controller.jumpTo(110);
          await tester.pumpAndSettle();
          final action = find.byKey(const ValueKey('session-message-more'));
          final unsend = find.text('Unsend');
          check(action.hitTestable().evaluate()).isEmpty();
          check(unsend.evaluate()).isEmpty();
          final ownMessage = find.text('Keeper message');
          await tester.enterText(find.byType(TextField), 'Unsent draft');
          final inputField = tester.widget<EditableText>(
            find.descendant(
              of: find.byType(TextField),
              matching: find.byType(EditableText),
            ),
          );
          check(inputField.focusNode.hasFocus).isTrue();

          if (input == 'mouse') {
            final mouse = await tester.createGesture(
              kind: PointerDeviceKind.mouse,
            );
            await mouse.addPointer(
              location: tester.getCenter(find.byType(TextField)),
            );

            await mouse.moveTo(tester.getCenter(ownMessage));
            await tester.pump();
            check(action.hitTestable().evaluate()).length.equals(1);
            await mouse.moveTo(tester.getCenter(find.byType(TextField)));
            await tester.pump();
            check(action.hitTestable().evaluate()).isEmpty();
            await mouse.moveTo(tester.getCenter(ownMessage));
            await tester.pump();
            final ownAction = find.descendant(
              of: find.ancestor(
                of: ownMessage,
                matching: find.byType(MessageBubble),
              ),
              matching: action,
            );
            await mouse.moveTo(tester.getCenter(ownAction));
            await mouse.down(tester.getCenter(ownAction));
            await mouse.up();
            await tester.pumpAndSettle();
            final otherMessage = find
                .text('Another Keeper message')
                .hitTestable();
            await mouse.moveTo(tester.getCenter(otherMessage));
            await tester.pump();
            check(action.hitTestable().evaluate()).length.equals(1);
            check(ownAction.hitTestable().evaluate()).length.equals(1);
            await mouse.removePointer();
          } else if (input == 'keyboard') {
            final focus = tester.widget<IconButton>(action).focusNode!;
            for (var i = 0; i < 12 && !focus.hasFocus; i++) {
              await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              await tester.pump();
            }
            check(focus.hasFocus).isTrue();
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          } else {
            await tester.longPress(ownMessage);
          }
          await tester.pumpAndSettle();
          check(unsend.hitTestable().evaluate()).length.equals(1);
          check(action.hitTestable().evaluate()).length.equals(1);
          check(find.text('Keeper message').evaluate()).length.equals(1);
          if (input == 'keyboard') {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            check(unsend.evaluate()).isEmpty();
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          } else {
            if (input == 'touch') {
              await tester.tap(find.byType(TextField));
              await tester.pumpAndSettle();
              check(unsend.evaluate()).isEmpty();
              check(action.hitTestable().evaluate()).isEmpty();
              await tester.longPress(ownMessage);
              await tester.pumpAndSettle();
            }
            await tester.tap(unsend);
          }
          await tester.pumpAndSettle();
          check(unsend.evaluate()).isEmpty();
          check(find.text('Keeper message').evaluate()).isEmpty();
          check(find.text('Other message 4').evaluate()).length.equals(1);
          check(inputField.controller.text).equals('Unsent draft');
          if (input != 'keyboard') {
            check(inputField.focusNode.hasFocus).isTrue();
          }
          check(controller.offset).equals(110);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }

    testWidgets('More stays centered in the visible part of a long message', (
      tester,
    ) async {
      final transport = FakeSessionTransport()
        ..localIdentity = 'keeper-1'
        ..connectionState = SessionTransportConnectionState.connected
        ..participants = groupParticipants;
      addTearDown(transport.dispose);
      final keeper = FakeSessionController()
        ..mockState = _createSessionState(participants: groupParticipants)
        ..mockTransport = transport
        ..isCurrentUserKeeperValue = true;
      await keeper.chat.send(
        List.filled(85, 'A long message in the session chat.').join('\n'),
      );
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _sharedOverrides(
            isKeeper: true,
            messages: const [],
            session: keeper,
            authState: AuthState.unauthenticated(),
            overrideMessages: false,
            participants: groupParticipants,
          ).cast(),
          child: MaterialApp(
            home: Scaffold(
              body: SessionChatPanel(scrollController: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final action = find.byKey(const ValueKey('session-message-more'));
      final bubble = find.byType(MessageBubble);
      final viewport = find.byType(CustomScrollView);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      final visibleAtTop = tester
          .getRect(bubble)
          .intersect(tester.getRect(viewport));
      await mouse.moveTo(
        Offset(visibleAtTop.right - 24, visibleAtTop.center.dy),
      );
      await tester.pumpAndSettle();
      for (final offset in [0.0, controller.position.maxScrollExtent - 100]) {
        controller.jumpTo(offset);
        // The trigger must move in the first frame, not after a settling pump.
        await tester.pump();
        final visible = tester
            .getRect(bubble)
            .intersect(tester.getRect(viewport));
        check(action.hitTestable().evaluate()).length.equals(1);
        check(
          (tester.getCenter(action).dy - visible.center.dy).abs(),
        ).isLessThan(1);
      }
      await mouse.down(tester.getCenter(action));
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();
      check(find.text('Unsend').hitTestable().evaluate()).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final private in [false, true]) {
      testWidgets(
        'Keeper can unsend a waiting-room ${private ? 'private' : 'Everyone'} message sent from the composer',
        (tester) async {
          const options = testSessionOptions;
          final participants = private
              ? groupParticipants.take(2).toList()
              : groupParticipants;
          final room = _createSessionState(participants: participants);
          final waiting = room.roomState.copyWith(
            status: RoomStatus.waitingRoom,
            statusDetail: const RoomStateStatusDetailWaitingRoom(
              WaitingRoomDetail(),
            ),
          );
          final transport = FakeSessionTransport()
            ..localIdentity = null
            ..connectionState = SessionTransportConnectionState.connected
            ..participants = participants.skip(1).toList();
          addTearDown(transport.dispose);
          final session = _ChatTestController(
            transport,
            SessionRoomState(
              connection: room.connection,
              participants: room.participants,
              turn: SessionTurnState(roomState: waiting),
            ),
          );
          final container = ProviderContainer(
            overrides: [
              sessionScopeProvider.overrideWithValue(options),
              sessionControllerProvider(options).overrideWith(() => session),
              sessionTransportFactoryProvider(
                options,
              ).overrideWithValue(FakeSessionTransportFactory()),
              sessionProvider(
                options.sessionSlug,
              ).overrideWithValue(AsyncData(_createSessionEvent())),
              authControllerProvider.overrideWith(
                () => FakeAuthController(
                  AuthState.authenticated(
                    user: UserSchema(
                      isMessagingKeeper: false,
                      email: 'keeper@example.com',
                      slug: const Omittable('keeper-1'),
                      name: const Omittable('Heather'),
                      profileAvatarType: ProfileAvatarTypeEnum.td,
                      circleCount: 0,
                      dateCreated: DateTime(2024),
                    ),
                  ),
                ),
              ),
              admittedSessionParticipantIdentitiesProvider.overrideWith(
                () => TestAdmittedSessionParticipantIdentities(
                  participants.map((p) => p.identity).toSet(),
                ),
              ),
              userProfileProvider.overrideWith(
                (ref, slug) async => PublicUserSchema(
                  slug: Omittable(slug),
                  name: Omittable(slug),
                  profileAvatarType: ProfileAvatarTypeEnum.td,
                  dateCreated: DateTime(2024),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          final subscription = container.listen(
            sessionControllerProvider(options),
            (_, _) {},
          );
          addTearDown(subscription.close);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(
                home: Scaffold(body: SessionChatPanel()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final action = find.byKey(const ValueKey('session-message-more'));
          check(action.evaluate()).isEmpty();
          transport.localIdentity = 'keeper-1';
          session.updateRoom(waiting.copyWith(version: 2));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField),
            'Sent from the waiting room',
          );
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('message-input-send')));
          await tester.pumpAndSettle();
          check(
            transport.publications.single.recipients,
          ).deepEquals([if (private) participants.last.identity]);
          check(action.evaluate()).length.equals(1);
          if (private) {
            // The same mounted message loses and regains its action as identity and Keeper state change.
            transport.localIdentity = null;
            session.updateRoom(room.roomState.copyWith(version: 3));
            await tester.pumpAndSettle();
            check(action.evaluate()).isEmpty();
            transport.localIdentity = 'keeper-1';
            session.updateRoom(
              room.roomState.copyWith(
                version: 4,
                keeper: participants.last.identity,
              ),
            );
            await tester.pumpAndSettle();
            check(action.evaluate()).isEmpty();
            session.updateRoom(room.roomState.copyWith(version: 5));
            await tester.pumpAndSettle();
            check(action.evaluate()).length.equals(1);
          }
          await tester.longPress(find.text('Sent from the waiting room'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Unsend'));
          await tester.pumpAndSettle();
          check(find.text('Sent from the waiting room').evaluate()).isEmpty();
          check(
            transport.publications.last.recipients,
          ).deepEquals([if (private) participants.last.identity]);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }

    for (final isKeeper in [true, false]) {
      final role = isKeeper ? 'Keeper' : 'participant';
      final localIdentity = isKeeper ? 'keeper-1' : 'lucas';
      final recipient = isKeeper ? 'lucas' : 'keeper-1';
      final recipientName = isKeeper ? 'Lucas' : 'Heather';

      testWidgets(
        '$role defaults to private chat and cannot select empty Everyone history',
        (tester) async {
          await pumpChatSheet(
            tester,
            isKeeper: isKeeper,
            messages: const [],
            session: session,
            authState: AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: '$localIdentity@example.com',
                slug: Omittable(localIdentity),
                name: Omittable(role),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          );

          final container = ProviderScope.containerOf(
            tester.element(find.byType(SessionChatPanel)),
          );
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          await tester.enterText(find.byType(TextField), 'Private hello');
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('message-input-send')));
          await tester.pump();
          verify(
            () => messaging.sendMessage(
              'Private hello',
              recipientIdentity: recipient,
            ),
          ).called(1);

          await tester.tap(find.text(recipientName).first);
          await tester.pumpAndSettle();
          check(
            tester.widgetList(
              find.text('Available when more participants join'),
            ),
          ).length.equals(1);
          await tester.tap(find.text('Everyone').last);
          await tester.pumpAndSettle();
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
        },
      );

      testWidgets('$role can select unread Everyone history with two people', (
        tester,
      ) async {
        await pumpChatSheet(
          tester,
          isKeeper: isKeeper,
          messages: const [
            SessionChatMessage(
              id: 'group-history',
              sender: false,
              message: 'Earlier message to everyone',
              timestamp: 1,
            ),
          ],
          session: session,
          authState: AuthState.authenticated(
            user: UserSchema(
              isMessagingKeeper: false,
              email: '$localIdentity@example.com',
              slug: Omittable(localIdentity),
              name: Omittable(role),
              profileAvatarType: ProfileAvatarTypeEnum.td,
              circleCount: 0,
              dateCreated: DateTime(2024),
            ),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(SessionChatPanel)),
        );
        check(
          container.read(sessionChatThreadTargetProvider),
        ).equals(recipient);
        container
            .read(sessionChatUnreadThreadsProvider.notifier)
            .markUnread(null);
        await tester.pump();
        check(
          container.read(sessionChatUnreadThreadsProvider).contains(null),
        ).isTrue();
        check(
          tester.widgetList(find.text('Earlier message to everyone')),
        ).isEmpty();

        await tester.tap(find.text(recipientName).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Everyone').last);
        await tester.pumpAndSettle();
        check(container.read(sessionChatThreadTargetProvider)).isNull();
        check(
          tester.widgetList(find.text('Earlier message to everyone')),
        ).length.equals(1);
        check(
          container.read(sessionChatUnreadThreadsProvider).contains(null),
        ).isFalse();
      });

      testWidgets(
        '$role defaults to Everyone when a third person joins before chat opens',
        (tester) async {
          final participantsProvider =
              NotifierProvider<
                _TestParticipantsNotifier,
                List<ParticipantInfo>
              >(
                () => _TestParticipantsNotifier(
                  groupParticipants.take(2).toList(),
                ),
              );
          final container = ProviderContainer(
            overrides: [
              ..._sharedOverrides(
                isKeeper: isKeeper,
                messages: const [],
                session: session,
                participants: groupParticipants,
                authState: AuthState.authenticated(
                  user: UserSchema(
                    isMessagingKeeper: false,
                    email: '$localIdentity@example.com',
                    slug: Omittable(localIdentity),
                    name: Omittable(role),
                    profileAvatarType: ProfileAvatarTypeEnum.td,
                    circleCount: 0,
                    dateCreated: DateTime(2024),
                  ),
                ),
              ).cast(),
              sessionParticipantsProvider.overrideWith(
                (ref) => ref.watch(participantsProvider),
              ),
            ],
          );
          addTearDown(container.dispose);
          check(container.read(sessionParticipantsProvider).length).equals(2);
          container
              .read(participantsProvider.notifier)
              .add(groupParticipants[2]);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(
                home: SessionKeyboardShortcuts(
                  child: Scaffold(body: SessionChatPanel()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          check(container.read(sessionChatThreadTargetProvider)).isNull();
          check(tester.widgetList(find.text('Everyone'))).isNotEmpty();
          if (isKeeper) {
            check(find.byType(MessageInputBar).evaluate()).length.equals(1);
            await tester.enterText(find.byType(TextField), 'Hello everyone');
            await tester.pump();
            await tester.tap(find.byKey(const ValueKey('message-input-send')));
            await tester.pump();
            verify(
              () => messaging.sendMessage(
                'Hello everyone',
                recipientIdentity: null,
              ),
            ).called(1);
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );

      testWidgets(
        '$role switches from automatic private chat to Everyone when a third person joins',
        (tester) async {
          final participantsProvider =
              NotifierProvider<
                _TestParticipantsNotifier,
                List<ParticipantInfo>
              >(
                () => _TestParticipantsNotifier([
                  testParticipant('keeper-1', name: 'Heather'),
                  testParticipant('lucas', name: 'Lucas'),
                ]),
              );
          await pumpChatSheet(
            tester,
            isKeeper: isKeeper,
            messages: const [],
            session: session,
            participantsProvider: participantsProvider,
            authState: AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: '$localIdentity@example.com',
                slug: Omittable(localIdentity),
                name: Omittable(role),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          );

          final container = ProviderScope.containerOf(
            tester.element(find.byType(SessionChatPanel)),
          );
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          container
              .read(participantsProvider.notifier)
              .add(testParticipant('third', name: 'Third'));
          await tester.pumpAndSettle();
          check(container.read(sessionChatThreadTargetProvider)).isNull();
          check(tester.widgetList(find.text('Everyone'))).isNotEmpty();
        },
      );

      for (final explicit in [false, true]) {
        testWidgets(
          '$role ${explicit ? 'keeps an explicitly selected' : 'clears the automatically selected'} peer when they leave',
          (tester) async {
            final participantsProvider =
                NotifierProvider<
                  _TestParticipantsNotifier,
                  List<ParticipantInfo>
                >(
                  () => _TestParticipantsNotifier(
                    groupParticipants.take(2).toList(),
                  ),
                );
            await pumpChatSheet(
              tester,
              isKeeper: isKeeper,
              messages: const [],
              session: session,
              participantsProvider: participantsProvider,
              authState: AuthState.authenticated(
                user: UserSchema(
                  isMessagingKeeper: false,
                  email: '$localIdentity@example.com',
                  slug: Omittable(localIdentity),
                  name: Omittable(role),
                  profileAvatarType: ProfileAvatarTypeEnum.td,
                  circleCount: 0,
                  dateCreated: DateTime(2024),
                ),
              ),
            );
            final container = ProviderScope.containerOf(
              tester.element(find.byType(SessionChatPanel)),
            );
            check(
              container.read(sessionChatThreadTargetProvider),
            ).equals(recipient);
            if (explicit) {
              await tester.tap(find.text(recipientName).first);
              await tester.pumpAndSettle();
              await tester.tap(find.text(recipientName).last);
              await tester.pumpAndSettle();
            }

            container
                .read(participantsProvider.notifier)
                .remove(groupParticipants[isKeeper ? 1 : 0]);
            await tester.pumpAndSettle();
            if (explicit) {
              check(
                container.read(sessionChatThreadTargetProvider),
              ).equals(recipient);
            } else {
              check(container.read(sessionChatThreadTargetProvider)).isNull();
            }
          },
        );
      }

      testWidgets(
        '$role reopens to Everyone after a third person joins while chat is closed',
        (tester) async {
          final participantsProvider =
              NotifierProvider<
                _TestParticipantsNotifier,
                List<ParticipantInfo>
              >(
                () => _TestParticipantsNotifier(
                  groupParticipants.take(2).toList(),
                ),
              );
          final container = ProviderContainer(
            overrides: [
              ..._sharedOverrides(
                isKeeper: isKeeper,
                messages: const [],
                session: session,
                participants: groupParticipants,
                authState: AuthState.authenticated(
                  user: UserSchema(
                    isMessagingKeeper: false,
                    email: '$localIdentity@example.com',
                    slug: Omittable(localIdentity),
                    name: Omittable(role),
                    profileAvatarType: ProfileAvatarTypeEnum.td,
                    circleCount: 0,
                    dateCreated: DateTime(2024),
                  ),
                ),
              ).cast(),
              sessionParticipantsProvider.overrideWith(
                (ref) => ref.watch(participantsProvider),
              ),
            ],
          );
          addTearDown(container.dispose);
          Widget host({required bool open}) => UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: SessionKeyboardShortcuts(
                child: Scaffold(
                  body: open
                      ? const SessionChatPanel()
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          );

          await tester.pumpWidget(host(open: true));
          await tester.pumpAndSettle();
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          await tester.pumpWidget(host(open: false));
          await tester.pumpAndSettle();
          container
              .read(participantsProvider.notifier)
              .add(groupParticipants[2]);
          await tester.pump();
          await tester.pumpWidget(host(open: true));
          await tester.pumpAndSettle();
          check(container.read(sessionChatThreadTargetProvider)).isNull();
          check(tester.widgetList(find.text('Everyone'))).isNotEmpty();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );

      testWidgets(
        '$role keeps the auto-selected peer after explicitly selecting them and a third joins',
        (tester) async {
          final participantsProvider =
              NotifierProvider<
                _TestParticipantsNotifier,
                List<ParticipantInfo>
              >(
                () => _TestParticipantsNotifier(
                  groupParticipants.take(2).toList(),
                ),
              );
          await pumpChatSheet(
            tester,
            isKeeper: isKeeper,
            messages: const [],
            session: session,
            participants: groupParticipants,
            participantsProvider: participantsProvider,
            authState: AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: '$localIdentity@example.com',
                slug: Omittable(localIdentity),
                name: Omittable(role),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(SessionChatPanel)),
          );
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          await tester.tap(find.text(recipientName).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(recipientName).last);
          await tester.pumpAndSettle();
          container
              .read(participantsProvider.notifier)
              .add(groupParticipants[2]);
          await tester.pumpAndSettle();
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          check(tester.widgetList(find.text(recipientName))).isNotEmpty();
        },
      );

      testWidgets(
        '$role keeps an explicitly selected private thread when the group grows',
        (tester) async {
          final participantsProvider =
              NotifierProvider<
                _TestParticipantsNotifier,
                List<ParticipantInfo>
              >(() => _TestParticipantsNotifier(groupParticipants));
          await pumpChatSheet(
            tester,
            isKeeper: isKeeper,
            messages: const [],
            session: session,
            participants: groupParticipants,
            participantsProvider: participantsProvider,
            authState: AuthState.authenticated(
              user: UserSchema(
                isMessagingKeeper: false,
                email: '$localIdentity@example.com',
                slug: Omittable(localIdentity),
                name: Omittable(role),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(SessionChatPanel)),
          );
          await tester.tap(find.text('Everyone').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(recipientName).last);
          await tester.pumpAndSettle();
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);

          container
              .read(participantsProvider.notifier)
              .add(testParticipant('fourth', name: 'Fourth'));
          await tester.pumpAndSettle();
          check(
            container.read(sessionChatThreadTargetProvider),
          ).equals(recipient);
          check(tester.widgetList(find.text(recipientName))).isNotEmpty();
        },
      );
    }

    testWidgets('keeps the composer above the keyboard', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.unauthenticated(),
        useScaffold: false,
      );

      check(
        tester.getBottomLeft(find.byType(MessageInputBar)).dy <= 500,
      ).isTrue();
      check(
        find
            .byKey(const ValueKey('message-input-send'))
            .hitTestable()
            .evaluate(),
      ).isNotEmpty();
      await tester.enterText(find.byType(TextField), 'Above keyboard');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();
      verify(
        () => messaging.sendMessage('Above keyboard', recipientIdentity: null),
      ).called(1);
      check(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
      ).isEmpty();
      check(tester.takeException()).isNull();
    });

    testWidgets('shows messages sent by the user and received from others', (
      tester,
    ) async {
      final mine = SessionChatMessage(
        id: 'msg-1',
        sender: true,
        message: 'My message',
        timestamp: DateTime(2024, 1, 1, 10, 25).millisecondsSinceEpoch,
        participant: testParticipant('me@example.com', isLocal: true),
      );
      final other = SessionChatMessage(
        id: 'msg-2',
        sender: false,
        message: 'Their message',
        timestamp: DateTime(2024, 1, 1, 10, 34).millisecondsSinceEpoch,
        participant: testParticipant('keeper-1', name: 'Heather'),
      );

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: [mine, other],
        session: session,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'me@example.com',
            name: const Omittable('Me'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );

      check(tester.widgetList(find.text('My message'))).length.equals(1);
      check(tester.widgetList(find.text('Their message'))).length.equals(1);
      check(tester.widgetList(find.text('No messages yet'))).length.equals(0);
    });

    testWidgets('uses the participant Direct role from server capability', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      const conversation = ConversationSummarySchema(
        id: 'participant-thread',
        peer: PeerSchema(
          name: 'Heather',
          slug: 'keeper-1',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: null,
        isUnread: false,
        canSend: true,
      );
      when(
        () => repository.openConversation('keeper-1'),
      ).thenAnswer((_) async => conversation);
      when(
        () => repository.getConversation('participant-thread'),
      ).thenAnswer((_) async => conversation);
      when(
        () => repository.getMessagePage(
          'participant-thread',
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
        canMessageKeeper: true,
        messagesRepository: repository,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct').first);
      await tester.pumpAndSettle();

      verify(() => repository.openConversation('keeper-1')).called(1);
      check(find.text('Find a recipient').evaluate()).isEmpty();
      check(find.text('Back to conversations').evaluate()).isNotEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('keeps a separate draft for each conversation in the inbox', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      final conversations = [
        ConversationSummarySchema(
          id: 'first-thread',
          peer: const PeerSchema(
            name: 'First',
            slug: 'first',
            profileAvatarSeed: null,
            profileImage: null,
          ),
          lastMessage: null,
          latestActivityAt: DateTime(2024),
          isUnread: false,
          canSend: true,
        ),
        ConversationSummarySchema(
          id: 'second-thread',
          peer: const PeerSchema(
            name: 'Second',
            slug: 'second',
            profileAvatarSeed: null,
            profileImage: null,
          ),
          lastMessage: null,
          latestActivityAt: DateTime(2024),
          isUnread: false,
          canSend: true,
        ),
      ];
      for (final conversation in conversations) {
        when(
          () => repository.getConversation(conversation.id),
        ).thenAnswer((_) async => conversation);
        when(
          () => repository.getMessagePage(
            conversation.id,
            page: any(named: 'page'),
            perPage: any(named: 'perPage'),
          ),
        ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));
      }

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
        canMessageParticipants: true,
        conversations: conversations,
        messagesRepository: repository,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('First').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'First draft');
      await tester.tap(find.text('Back to conversations'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Second').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Second draft');
      await tester.tap(find.text('Back to conversations'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('First').first);
      await tester.pumpAndSettle();
      check(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      ).equals('First draft');
      await tester.tap(find.text('Back to conversations'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second').first);
      await tester.pumpAndSettle();
      check(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      ).equals('Second draft');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('keeper inbox sends without session context', (tester) async {
      final repository = _FakeMessagesRepository();
      final conversation = ConversationSummarySchema(
        id: 'persistent-conversation',
        peer: const PeerSchema(
          name: 'Keeper',
          slug: 'keeper',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        isUnread: false,
        canSend: true,
      );
      when(
        () => repository.getConversation('persistent-conversation'),
      ).thenAnswer((_) async => conversation);
      when(
        () => repository.getMessagePage(
          'persistent-conversation',
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));
      when(
        () => repository.sendMessage(
          'persistent-conversation',
          'Persistent hello',
          clientMessageId: any(named: 'clientMessageId'),
          sessionSlug: any(named: 'sessionSlug'),
        ),
      ).thenAnswer(
        (invocation) async => MessageSchema(
          id: 'sent-message',
          conversationId: 'persistent-conversation',
          senderId: 'keeper-1',
          text: 'Persistent hello',
          sentAt: DateTime(2024),
          clientMessageId:
              invocation.namedArguments[#clientMessageId] as String,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._sharedOverrides(
              isKeeper: true,
              messages: const [],
              session: session,
              authState: AuthState.authenticated(
                user: UserSchema(
                  isMessagingKeeper: false,
                  email: 'keeper@example.com',
                  slug: const Omittable('keeper-1'),
                  name: const Omittable('Heather'),
                  profileAvatarType: ProfileAvatarTypeEnum.td,
                  circleCount: 0,
                  dateCreated: DateTime(2024),
                ),
              ),
              canMessageParticipants: true,
              conversations: [conversation],
            ).cast(),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: SessionKeyboardShortcuts(
              child: Scaffold(body: SessionChatPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keeper').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Persistent hello');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pumpAndSettle();

      verify(
        () => repository.sendMessage(
          'persistent-conversation',
          'Persistent hello',
          clientMessageId: any(named: 'clientMessageId'),
          sessionSlug: null,
        ),
      ).called(1);
      verifyNever(
        () => session.messaging.sendMessage(
          any(),
          recipientIdentity: any(named: 'recipientIdentity'),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('switches between Everyone and Direct conversations', (
      tester,
    ) async {
      const everyoneMessage = SessionChatMessage(
        id: 'group-1',
        sender: true,
        message: 'Welcome everyone',
        timestamp: 1,
      );

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [everyoneMessage],
        session: session,
        participants: groupParticipants,
        canMessageParticipants: true,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );

      check(find.text('Welcome everyone').evaluate()).length.equals(1);
      await tester.tap(find.text('Direct').first);
      await tester.pumpAndSettle();
      check(find.text('Welcome everyone').evaluate()).isEmpty();
      check(find.text('No direct conversations yet.').evaluate()).isNotEmpty();

      await tester.tap(find.widgetWithText(TextButton, 'Everyone'));
      await tester.pump();
      check(find.text('Welcome everyone').evaluate()).length.equals(1);
      check(find.text('No direct conversations yet.').evaluate()).isEmpty();
    });

    testWidgets('hides private messages while viewing Everyone', (
      tester,
    ) async {
      const group = SessionChatMessage(
        id: 'group-1',
        sender: true,
        message: 'Welcome everyone',
        timestamp: 1,
      );
      final private = SessionChatMessage(
        id: 'dm-1',
        sender: true,
        message: 'Secret for Lucas',
        timestamp: 2,
        recipientIdentity: 'lucas',
        participant: testParticipant('keeper-1', isLocal: true),
      );

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: [group, private],
        session: session,
        participants: groupParticipants,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );

      check(find.text('Welcome everyone').evaluate()).length.equals(1);
      check(find.text('Secret for Lucas').evaluate()).isEmpty();
    });

    testWidgets('hides keeper thread affordances while the keeper is absent', (
      tester,
    ) async {
      await pumpChatSheet(
        tester,
        isKeeper: false,
        messages: const [],
        session: session,
        authState: AuthState.authenticated(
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
        participants: [testParticipant('lucas', name: 'Lucas')],
      );

      check(
        tester.widgetList(find.text('Message Keeper privately')),
      ).length.equals(0);

      await tester.tap(find.text('Everyone').first);
      await tester.pumpAndSettle();

      check(tester.widgetList(find.text('Heather'))).length.equals(0);
    });

    testWidgets(
      'participant can privately message the Keeper on a narrow phone',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpChatSheet(
          tester,
          isKeeper: false,
          messages: const [],
          session: session,
          participants: groupParticipants,
          authState: AuthState.authenticated(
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
        );

        final privateAction = find.text('Message Keeper privately');
        check(privateAction.hitTestable().evaluate()).isNotEmpty();
        check(tester.takeException()).isNull();
        check(find.byType(MessageInputBar).evaluate()).isEmpty();

        await tester.tap(find.text('Message Keeper privately'));
        await tester.pumpAndSettle();

        check(find.byType(MessageInputBar).evaluate()).length.equals(1);
        check(
          tester.widgetList(find.text('View Everyone messages')),
        ).length.equals(1);
        check(
          tester.widgetList(find.text('Message Keeper privately')),
        ).length.equals(1);

        await tester.enterText(find.byType(TextField), 'I need help');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('message-input-send')));
        await tester.pump();

        verify(
          () => messaging.sendMessage(
            'I need help',
            recipientIdentity: 'keeper-1',
          ),
        ).called(1);

        await tester.tap(find.text('View Everyone messages'));
        await tester.pumpAndSettle();

        check(find.byType(MessageInputBar).evaluate()).isEmpty();
        check(
          tester.widgetList(find.text('Message Keeper privately')),
        ).length.equals(1);
        check(find.text('Everyone').evaluate()).isNotEmpty();
      },
    );

    testWidgets('does not scroll when the reader is away from the bottom', (
      tester,
    ) async {
      final messages = List.generate(
        20,
        (index) => SessionChatMessage(
          id: 'msg-$index',
          sender: false,
          message: 'Message $index',
          timestamp: index,
          participant: testParticipant('user-$index', name: 'User $index'),
        ),
      );

      final harness = await pumpChatSheetWithMutableMessages(
        tester,
        isKeeper: false,
        messages: messages,
        session: session,
        authState: AuthState.unauthenticated(),
      );

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollView.controller!;

      check(tester.widgetList(find.text('Message 19'))).length.equals(1);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();

      check(controller.position.pixels).equals(0);
      check(tester.widgetList(find.text('Message 0'))).length.equals(1);

      final updatedMessages = [
        ...messages,
        SessionChatMessage(
          id: 'msg-20',
          sender: false,
          message: 'Newest message',
          timestamp: 20,
          participant: testParticipant('user-20', name: 'User 20'),
        ),
      ];

      harness.container
          .read(harness.messagesProvider.notifier)
          .set(updatedMessages);
      await tester.pump();
      await tester.pumpAndSettle();

      check(controller.position.pixels).equals(0);
    });

    testWidgets('follows new messages when the reader is near the bottom', (
      tester,
    ) async {
      final messages = List.generate(
        20,
        (index) => SessionChatMessage(
          id: 'near-bottom-$index',
          sender: false,
          message: 'Message $index',
          timestamp: index,
          participant: testParticipant('user-$index', name: 'User $index'),
        ),
      );

      final harness = await pumpChatSheetWithMutableMessages(
        tester,
        isKeeper: false,
        messages: messages,
        session: session,
        authState: AuthState.unauthenticated(),
      );
      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollView.controller!;
      controller.jumpTo(controller.position.maxScrollExtent - 10);
      await tester.pump();

      harness.container.read(harness.messagesProvider.notifier).set([
        ...messages,
        SessionChatMessage(
          id: 'near-bottom-new',
          sender: false,
          message: 'Newest message',
          timestamp: 20,
          participant: testParticipant('user-20', name: 'User 20'),
        ),
      ]);
      await tester.pumpAndSettle();

      check(
        controller.position.pixels,
      ).equals(controller.position.maxScrollExtent);
    });

    testWidgets('long messages scroll clear of the hint and the thread chip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final body = List.filled(
        30,
        'A full line of a long session message.',
      ).join('\n');
      final message = SessionChatMessage(
        id: 'long-1',
        sender: false,
        message: body,
        timestamp: DateTime(2024, 1, 1, 10, 45).millisecondsSinceEpoch,
        participant: testParticipant('keeper-1', name: 'Heather'),
        recipientIdentity: 'lucas',
      );

      await pumpChatSheet(
        tester,
        isKeeper: false,
        messages: [message],
        session: session,
        participants: groupParticipants,
        authState: AuthState.authenticated(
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
      );

      await tester.tap(find.text('Message Keeper privately'));
      await tester.pumpAndSettle();

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollView.controller!;
      check(controller.position.maxScrollExtent).isGreaterThan(0);

      Rect scrollRect() => tester.getRect(find.byType(CustomScrollView));
      Rect bubbleRect() => tester.getRect(find.byType(MessageBubble));
      final pill = tester.getRect(
        find
            .ancestor(
              of: find.text('Private messages — only the Keeper can see them'),
              matching: find.byType(Container),
            )
            .first,
      );
      final chip = tester.getRect(
        find
            .ancestor(
              of: find.text('View Everyone messages'),
              matching: find.byType(Material),
            )
            .first,
      );

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();

      check(scrollRect().top - pill.bottom).isGreaterOrEqual(0);
      check(chip.top - scrollRect().bottom).isGreaterOrEqual(0);
      check(scrollRect().bottom - bubbleRect().bottom).isGreaterOrEqual(0);
      check(chip.top - bubbleRect().bottom).isGreaterOrEqual(0);

      controller.jumpTo(0);
      await tester.pump();

      check(bubbleRect().top - scrollRect().top).isGreaterOrEqual(0);
      check(bubbleRect().top - pill.bottom).isGreaterOrEqual(0);
    });

    testWidgets('sends a trimmed message from the composer', (tester) async {
      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.unauthenticated(),
      );

      await tester.enterText(find.byType(TextField), '  Hello chat  ');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();

      verify(
        () => messaging.sendMessage(
          'Hello chat',
          recipientIdentity: any(named: 'recipientIdentity'),
        ),
      ).called(1);
      check(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
      ).isEmpty();
    });

    testWidgets('does not carry a private draft into the Everyone thread', (
      tester,
    ) async {
      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        participants: groupParticipants,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );

      await tester.tap(find.text('Everyone').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lucas').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Checking in privately');
      await tester.pump();

      // Back to Everyone: the private draft must not follow.
      await tester.tap(find.text('Lucas').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Everyone').last);
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.textContaining('only you can post')),
      ).length.equals(1);

      check(
        tester.widgetList(find.text('Checking in privately')),
      ).length.equals(0);
      check(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
      ).equals('');
    });

    testWidgets('keeps the composer text when the send is rejected', (
      tester,
    ) async {
      when(
        () => messaging.sendMessage(
          any(),
          recipientIdentity: any(named: 'recipientIdentity'),
        ),
      ).thenAnswer((_) async => false);

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.unauthenticated(),
      );

      await tester.enterText(find.byType(TextField), 'Dropped message');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pumpAndSettle();

      // A rejected send must not silently swallow what the user typed.
      check(find.text('Dropped message').evaluate()).length.equals(1);
    });

    testWidgets('selects a recipient from the header dropdown', (tester) async {
      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        participants: groupParticipants,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'keeper@example.com',
            slug: const Omittable('keeper-1'),
            name: const Omittable('Heather'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );

      await tester.tap(find.text('Everyone').first);
      await tester.pumpAndSettle();

      check(find.text('Lucas').evaluate()).isNotEmpty();
      check(
        find.textContaining('only you can post').evaluate(),
      ).length.equals(1);

      final everyoneOpen = tester.getSemantics(find.text('Everyone').last);
      check(everyoneOpen.flagsCollection.isButton).isTrue();
      check(
        everyoneOpen.flagsCollection.isSelected.toBoolOrNull(),
      ).equals(true);

      await tester.tap(find.text('Lucas').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Hello Lucas');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();
      verify(
        () => messaging.sendMessage('Hello Lucas', recipientIdentity: 'lucas'),
      ).called(1);

      // Re-open on the Lucas thread and confirm selection moved.
      await tester.tap(find.text('Lucas').first);
      await tester.pumpAndSettle();

      final lucasRow = tester.getSemantics(find.text('Lucas').last);
      check(lucasRow.flagsCollection.isButton).isTrue();
      check(lucasRow.flagsCollection.isSelected.toBoolOrNull()).equals(true);

      final everyoneRow = tester.getSemantics(find.text('Everyone').last);
      check(
        everyoneRow.flagsCollection.isSelected.toBoolOrNull(),
      ).equals(false);
    });

    testWidgets('scrolls to and messages a recipient in a long list', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpChatSheet(
        tester,
        isKeeper: true,
        messages: const [],
        session: session,
        authState: AuthState.unauthenticated(),
        participants: List.generate(
          50,
          (index) =>
              testParticipant('participant-$index', name: 'Participant $index'),
        ),
      );

      await tester.tap(find.text('Everyone').first);
      await tester.pumpAndSettle();

      check(find.text('Participant 49').evaluate()).isEmpty();
      await tester.scrollUntilVisible(
        find.text('Participant 49'),
        300,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Participant 49'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'At the end of the list');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();
      verify(
        () => messaging.sendMessage(
          'At the end of the list',
          recipientIdentity: 'participant-49',
        ),
      ).called(1);
      check(tester.takeException()).isNull();
    });

    testWidgets('Back dismisses the chat drawer and completes only its route', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var routeCompleted = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _sharedOverrides(
            isKeeper: true,
            messages: const [],
            session: session,
            authState: AuthState.unauthenticated(),
          ).cast(),
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                return Scaffold(
                  body: TextButton(
                    onPressed: () => unawaited(
                      showSessionChat(
                        context,
                      ).then((_) => routeCompleted = true),
                    ),
                    child: const Text('Open'),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();

      await tester.pumpAndSettle();
      check(routeCompleted).isFalse();
      await tester.enterText(find.byType(TextField), 'A draft in the drawer');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      check(routeCompleted).isTrue();
      check(find.byType(TextField).evaluate()).isEmpty();
      check(find.text('Open').hitTestable().evaluate()).length.equals(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('typing in the composer disables session shortcuts', (
      tester,
    ) async {
      await runOnDesktop(() async {
        await pumpChatSheet(
          tester,
          isKeeper: true,
          messages: const [],
          session: session,
          authState: AuthState.unauthenticated(),
        );

        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pump();

        verifyNever(() => devices.turnOn(MediaKind.microphone));
        verifyNever(() => messaging.sendReaction(any()));
      });
    });

    testWidgets('an open docked chat disables session shortcuts', (
      tester,
    ) async {
      await runOnDesktop(() async {
        await pumpChatSheet(
          tester,
          isKeeper: true,
          messages: const [],
          session: session,
          authState: AuthState.unauthenticated(),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SessionChatPanel)),
          listen: false,
        );
        container
            .read(sessionPresentationProvider.notifier)
            .openPanel(SessionPanel.chat);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.pump();

        verifyNever(() => devices.turnOn(MediaKind.microphone));
      });
    });

    group('layout', () {
      const homeIndicator = 34.0;
      final keeperMessage = SessionChatMessage(
        id: 'keeper-everyone',
        sender: false,
        message: 'Welcome everyone',
        timestamp: 1,
        participant: testParticipant('keeper-1', name: 'Heather'),
      );

      AuthState signedInAs(String slug) => AuthState.authenticated(
        user: UserSchema(
          email: '$slug@example.com',
          slug: Omittable(slug),
          name: Omittable(slug),
          profileAvatarType: ProfileAvatarTypeEnum.td,
          circleCount: 0,
          isMessagingKeeper: false,
          dateCreated: DateTime(2024),
        ),
      );

      /// Shows the panel the way the room does for the current window size.
      Future<void> pumpPresentation(
        WidgetTester tester, {
        required Size size,
        required bool docked,
        bool isKeeper = false,
        List<ParticipantInfo>? participants,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(
          top: 47,
          bottom: homeIndicator,
        );
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: _sharedOverrides(
              isKeeper: isKeeper,
              messages: [keeperMessage],
              session: session,
              participants: participants ?? groupParticipants,
              authState: signedInAs(isKeeper ? 'keeper-1' : 'lucas'),
            ).cast(),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: docked
                      ? const Stack(
                          children: [
                            DockedSessionSidePanel(
                              open: true,
                              child: SessionChatPanel(embedded: true),
                            ),
                          ],
                        )
                      : TextButton(
                          onPressed: () => unawaited(showSessionChat(context)),
                          child: const Text('Open'),
                        ),
                ),
              ),
            ),
          ),
        );
        if (!docked) await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      Future<void> unmount(WidgetTester tester) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }

      Rect panelRect(WidgetTester tester) =>
          tester.getRect(find.byType(SessionChatPanel));
      Rect chevronRect(WidgetTester tester) => tester.getRect(
        find.byKey(const ValueKey('session-chat-recipient-chevron')),
      );
      Rect selectorRect(WidgetTester tester, String title) => tester.getRect(
        find
            .ancestor(
              of: find.text(title).first,
              matching: find.byType(InkWell),
            )
            .first,
      );
      Rect chipRect(WidgetTester tester, String label) => tester.getRect(
        find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first,
      );

      /// The selector fills the header up to the vertical divider, and the
      /// chevron closes it, after the title.
      void checkChevronTrailsSelector(WidgetTester tester, String title) {
        final selector = selectorRect(tester, title);
        final chevron = chevronRect(tester);
        final divider = tester.getRect(find.byType(VerticalDivider));
        check(chevron.right).isCloseTo(selector.right, 0.01);
        check(
          tester.getRect(find.text(title).first).right,
        ).isLessOrEqual(chevron.left);
        check(chevron.right).isLessOrEqual(divider.left);
      }

      testWidgets(
        'keeps the header 68px tall, border included, on the phone sheet',
        (tester) async {
          await pumpPresentation(
            tester,
            size: const Size(390, 844),
            docked: false,
          );

          check(
            tester.getSize(find.byType(SessionPanelHeader)).height,
          ).isCloseTo(68, 0.01);

          await unmount(tester);
        },
      );

      for (final (name, size, docked) in [
        ('phone sheet', const Size(390, 844), false),
        ('tablet drawer', const Size(900, 900), false),
        ('desktop dock', const Size(1280, 800), true),
      ]) {
        testWidgets(
          'aligns the thread selector and chip with messages in the $name',
          (tester) async {
            await pumpPresentation(tester, size: size, docked: docked);

            final panel = panelRect(tester);
            final messages = tester.getRect(find.byType(MessageBubble));
            final contentInset = messages.left - panel.left;
            check(panel.right - messages.right).isCloseTo(contentInset, 0.01);
            final safeBottom = tester.view.physicalSize.height - homeIndicator;

            // Given the Everyone thread, the selector spans from the
            // content inset to the chevron.
            check(
              selectorRect(tester, 'Everyone').left - panel.left,
            ).isCloseTo(contentInset, 0.01);
            checkChevronTrailsSelector(tester, 'Everyone');

            // The chip ends where the messages end and, as the last row,
            // clears the home indicator.
            final keeperChip = chipRect(tester, 'Message Keeper privately');
            check(panel.right - keeperChip.right).isCloseTo(contentInset, 0.01);
            check(keeperChip.bottom).isLessOrEqual(safeBottom);
            check(keeperChip.bottom).isLessOrEqual(panel.bottom);

            // When the participant opens the Keeper thread, the same
            // alignment holds above the composer.
            await tester.tap(find.text('Message Keeper privately'));
            await tester.pumpAndSettle();

            checkChevronTrailsSelector(tester, 'Heather');
            final everyoneChip = chipRect(tester, 'View Everyone messages');
            check(
              panel.right - everyoneChip.right,
            ).isCloseTo(contentInset, 0.01);
            check(
              everyoneChip.bottom,
            ).isLessOrEqual(tester.getRect(find.byType(MessageInputBar)).top);
            check(tester.takeException()).isNull();

            await unmount(tester);
          },
        );
      }

      for (final isKeeper in [false, true]) {
        final role = isKeeper ? 'keeper' : 'participant';
        testWidgets(
          'fits a long private thread name on a narrow phone with large text '
          'for the $role',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = 1.5;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            const longName =
                'Bartholomew Alexander Montgomery-Wellington of Northumberland';
            await pumpPresentation(
              tester,
              size: const Size(320, 640),
              docked: false,
              isKeeper: isKeeper,
              participants: [
                testParticipant(
                  'keeper-1',
                  name: isKeeper ? 'Heather' : longName,
                ),
                testParticipant('lucas', name: isKeeper ? longName : 'Lucas'),
              ],
            );
            check(tester.takeException()).isNull();

            if (isKeeper) {
              ProviderScope.containerOf(
                tester.element(find.byType(SessionChatPanel)),
                listen: false,
              ).read(sessionChatThreadTargetProvider.notifier).target = 'lucas';
            } else {
              await tester.tap(find.text('Message Keeper privately'));
            }
            await tester.pumpAndSettle();

            check(tester.takeException()).isNull();
            checkChevronTrailsSelector(tester, longName);
            if (!isKeeper) {
              final panel = panelRect(tester);
              final chip = chipRect(tester, 'View Everyone messages');
              check(chip.left).isGreaterThan(panel.left);
              check(chip.right).isLessThan(panel.right);
            }

            // The whole selector row still opens the recipient menu.
            final selector = selectorRect(tester, longName);
            await tester.tapAt(
              Offset(selector.left + selector.width * 0.75, selector.center.dy),
            );
            await tester.pumpAndSettle();
            check(find.text('Everyone').hitTestable().evaluate()).isNotEmpty();
            check(tester.takeException()).isNull();

            await unmount(tester);
          },
        );
      }
    });
  });
}
