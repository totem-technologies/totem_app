import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/config/app_config.dart';

import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/core/services/secure_storage.dart';

import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';

import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';

import 'package:totem_core/features/sessions/widgets/session_keyboard_shortcuts.dart';

import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../controllers/core/session_controller_mock.dart';
import '../controllers/features/session_device_controller_mock.dart';
import '../media/test_participants.dart';
import '../session_test_fixtures.dart';
import '../session_test_mocks.dart';

class _TestParticipantsNotifier extends Notifier<List<ParticipantInfo>> {
  _TestParticipantsNotifier(this.initial);

  final List<ParticipantInfo> initial;

  @override
  List<ParticipantInfo> build() => initial;

  void add(ParticipantInfo participant) => state = [...state, participant];

  void remove(ParticipantInfo participant) =>
      state = state.where((item) => item != participant).toList();
}

class _TestInboxNotifier extends InboxUnread {
  _TestInboxNotifier(this.items);

  final List<ConversationSummarySchema> items;

  @override
  InboxState build(String accountSlug) =>
      InboxState(items: items, count: items.length, page: 1);

  void update(List<ConversationSummarySchema> items) {
    state = InboxState(items: items, count: items.length, page: 1);
  }
}

class _FakeMessagesRepository extends Mock implements MessagesRepository {}

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._state);

  AuthState _state;

  @override
  AuthState build() => _state;

  void update(AuthState next) {
    _state = next;
    state = next;
  }

  @override
  bool get isAuthenticated => _state.status == AuthStatus.authenticated;

  @override
  UserSchema? get user => _state.user;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> logout() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> checkExistingAuth() async {}
}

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
  bool connected = true,
}) {
  return SessionRoomState(
    connection: ConnectionState(
      phase: connected ? SessionPhase.connected : SessionPhase.disconnected,
      state: connected
          ? RoomConnectionState.connected
          : RoomConnectionState.disconnected,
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
  required SessionController? session,
  required AuthState authState,
  AuthController? authController,
  bool connected = true,
  bool overrideMessages = true,
  RoomScreen currentScreen = RoomScreen.listening,
  List<ParticipantInfo>? participants,
  bool canMessageParticipants = false,
  bool canMessageKeeper = false,
  List<ConversationSummarySchema> conversations = const [],
  void Function(_TestInboxNotifier)? onInboxNotifier,
}) {
  return [
    messageCacheProvider.overrideWithValue(
      MessageCache(SecureStorage(), enabled: false),
    ),
    authControllerProvider.overrideWith(
      () => authController ?? FakeAuthController(authState),
    ),
    currentSessionProvider.overrideWith((ref) => session),
    inboxUnreadProvider(authState.user?.slug.value ?? '').overrideWith(() {
      final notifier = _TestInboxNotifier(conversations);
      onInboxNotifier?.call(notifier);
      return notifier;
    }),
    if (overrideMessages) sessionMessagesProvider.overrideWithValue(messages),
    currentSessionEventProvider.overrideWith(
      (ref) => _createSessionEvent().copyWith(
        canMessageParticipants: () => canMessageParticipants,
        canMessageKeeper: () => canMessageKeeper,
      ),
    ),
    currentSessionStateProvider.overrideWithValue(
      _createSessionState(
        messages: messages,
        participants: participants,
        connected: connected,
      ),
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
    required SessionController? session,
    required AuthState authState,
    AuthController? authController,
    bool connected = true,
    RoomScreen currentScreen = RoomScreen.listening,
    List<ParticipantInfo>? participants,
    NotifierProvider<_TestParticipantsNotifier, List<ParticipantInfo>>?
    participantsProvider,
    bool useScaffold = true,
    bool canMessageParticipants = false,
    bool canMessageKeeper = false,
    List<ConversationSummarySchema> conversations = const [],
    MessagesRepository? messagesRepository,
    void Function(_TestInboxNotifier)? onInboxNotifier,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._sharedOverrides(
            isKeeper: isKeeper,
            messages: messages,
            session: session,
            authState: authState,
            authController: authController,
            connected: connected,
            currentScreen: currentScreen,
            participants: participants,
            canMessageParticipants: canMessageParticipants,
            canMessageKeeper: canMessageKeeper,
            conversations: conversations,
            onInboxNotifier: onInboxNotifier,
          ).cast(),
          if (messagesRepository != null)
            messagesRepositoryProvider.overrideWithValue(messagesRepository),
          if (participantsProvider != null)
            sessionParticipantsProvider.overrideWith(
              (ref) => ref.watch(participantsProvider),
            ),
        ],
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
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

  group('SessionChatSheet', () {
    final groupParticipants = [
      testParticipant('keeper-1', name: 'Heather'),
      testParticipant('lucas', name: 'Lucas'),
      testParticipant('third', name: 'Third'),
    ];
    late MockSessionController session;
    late MockSessionMessagingController messaging;
    late MockSessionDeviceController devices;
    late SessionChatService chat;

    setUp(() {
      session = MockSessionController();
      messaging = MockSessionMessagingController();
      devices = MockSessionDeviceController();
      chat = SessionChatService(
        transport: () => null,
        keeperIdentity: () => 'keeper-1',
        isKeeper: () => true,
        isChatOpen: () => true,
        sendEveryoneMessage: (_) async {},
      );
      when(() => session.chat).thenReturn(chat);
      when(() => session.messaging).thenReturn(messaging);
      when(() => session.devices).thenReturn(devices);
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

    tearDown(() => chat.dispose());

    Future<void> runOnDesktop(AsyncCallback body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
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

    testWidgets('participant opens a server-backed Keeper conversation', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      final sendResult = Completer<MessageSchema>();
      late _TestInboxNotifier inbox;
      final conversation = ConversationSummarySchema(
        id: 'participant-thread',
        peer: const PeerSchema(
          name: 'Heather',
          slug: 'keeper-1',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        historyUpdatedAt: DateTime(2024),
        isUnread: true,
        canSend: true,
      );
      when(
        () => repository.getInbox(
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer(
        (_) async => const ConversationPageSchema(
          count: 0,
          items: [],
          totalUnreadCount: 0,
        ),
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
      when(
        () => repository.sendMessage(
          'participant-thread',
          'Hello Keeper',
          clientMessageId: any(named: 'clientMessageId'),
          sessionSlug: any(named: 'sessionSlug'),
        ),
      ).thenAnswer((_) => sendResult.future);

      await pumpChatSheet(
        tester,
        isKeeper: false,
        messages: const [],
        session: session,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'participant@example.com',
            slug: const Omittable('participant-1'),
            name: const Omittable('Participant'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
        conversations: [conversation],
        messagesRepository: repository,
        onInboxNotifier: (notifier) => inbox = notifier,
      );
      check(find.text('Message Keeper privately').evaluate()).isNotEmpty();
      await tester.tap(find.text('Message Keeper privately'));
      await tester.pumpAndSettle();

      verify(() => repository.openConversation('keeper-1')).called(1);
      verify(
        () => repository.getConversation('participant-thread'),
      ).called(greaterThan(0));
      check(find.text('View Everyone messages').evaluate()).isNotEmpty();
      check(find.text('Heather').evaluate()).isNotEmpty();
      check(find.text('Keeper').evaluate()).isNotEmpty();
      check(find.text('Message privately').evaluate()).isNotEmpty();
      check(
        tester.widget<MessageInputBar>(find.byType(MessageInputBar)).enabled,
      ).isTrue();
      await tester.enterText(find.byType(TextField).last, 'Hello Keeper');
      await tester.pump();
      check(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('message-input-send')),
            )
            .onPressed,
      ).isNotNull();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();
      inbox.update([
        ConversationSummarySchema(
          id: conversation.id,
          peer: conversation.peer,
          lastMessage: conversation.lastMessage,
          latestActivityAt: DateTime(2024, 1, 2),
          historyUpdatedAt: DateTime(2024, 1, 2),
          isUnread: false,
          canSend: conversation.canSend,
        ),
      ]);
      await tester.pump();
      await tester.pump();
      check(find.byType(MessageInputBar).evaluate().length).equals(1);
      await tester.enterText(find.byType(TextField).last, 'Next draft');
      sendResult.complete(
        MessageSchema(
          id: 'participant-message',
          conversationId: 'participant-thread',
          senderId: 'participant-1',
          text: 'Hello Keeper',
          sentAt: DateTime(2024),
          clientMessageId: 'client-message',
        ),
      );
      await tester.pump();
      await tester.pump();
      check(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      ).equals('Next draft');
      verify(
        () => repository.sendMessage(
          'participant-thread',
          'Hello Keeper',
          clientMessageId: any(named: 'clientMessageId'),
          sessionSlug: null,
        ),
      ).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('chat defaults follow role and room phase', (tester) async {
      final cases = [
        (keeper: false, inRoom: false, expected: 'Heather'),
        (keeper: true, inRoom: false, expected: 'Everyone'),
        (keeper: false, inRoom: true, expected: 'Everyone'),
        (keeper: true, inRoom: true, expected: 'Everyone'),
      ];

      for (final scenario in cases) {
        final repository = _FakeMessagesRepository();
        final conversation = ConversationSummarySchema(
          id: 'keeper-thread',
          peer: const PeerSchema(
            name: 'Heather',
            slug: 'keeper-1',
            profileAvatarSeed: null,
            profileImage: null,
          ),
          lastMessage: null,
          latestActivityAt: DateTime(2024),
          historyUpdatedAt: DateTime(2024),
          isUnread: false,
          canSend: true,
        );
        when(
          () => repository.openConversation('keeper-1'),
        ).thenAnswer((_) async => conversation);
        when(
          () => repository.getConversation('keeper-thread'),
        ).thenAnswer((_) async => conversation);
        when(
          () => repository.getMessagePage(
            'keeper-thread',
            page: any(named: 'page'),
            perPage: any(named: 'perPage'),
          ),
        ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));
        await pumpChatSheet(
          tester,
          isKeeper: scenario.keeper,
          messages: const [],
          session: scenario.inRoom ? session : null,
          connected: scenario.inRoom,
          authState: AuthState.authenticated(
            user: UserSchema(
              isMessagingKeeper: false,
              email: 'chat-default@example.com',
              slug: const Omittable('participant-1'),
              name: const Omittable('Participant'),
              profileAvatarType: ProfileAvatarTypeEnum.td,
              circleCount: 0,
              dateCreated: DateTime(2024),
            ),
          ),
          messagesRepository: repository,
        );
        check(find.text(scenario.expected).evaluate()).isNotEmpty();
        if (!scenario.keeper && !scenario.inRoom) {
          verify(() => repository.openConversation('keeper-1')).called(1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('pre-join selection survives the room scope transition', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      final conversation = ConversationSummarySchema(
        id: 'remembered-thread',
        peer: const PeerSchema(
          name: 'Remembered',
          slug: 'remembered',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        historyUpdatedAt: DateTime(2024),
        isUnread: false,
        canSend: true,
      );
      when(
        () => repository.getConversation('remembered-thread'),
      ).thenAnswer((_) async => conversation);
      when(
        () => repository.getMessagePage(
          'remembered-thread',
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));
      var joined = false;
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
              conversations: [conversation],
            ).cast(),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: joined
                    ? ProviderScope(
                        overrides: [
                          sessionScopeProvider.overrideWith((_) => null),
                        ],
                        child: Consumer(
                          builder: (context, ref, _) =>
                              ref.watch(sessionChatSelectedProvider)
                              ? const SessionChatPanel(sessionSlug: 'session-1')
                              : TextButton(
                                  onPressed: () => ref
                                      .read(
                                        sessionPresentationProvider.notifier,
                                      )
                                      .openPanel(SessionPanel.chat),
                                  child: const Text('Open room chat'),
                                ),
                        ),
                      )
                    : Consumer(
                        builder: (context, ref, _) => Column(
                          children: [
                            TextButton(
                              onPressed: () => setState(() => joined = true),
                              child: const Text('Join room'),
                            ),
                            Expanded(
                              child: ref.watch(sessionChatSelectedProvider)
                                  ? const SessionChatPanel(
                                      sessionSlug: 'session-1',
                                    )
                                  : TextButton(
                                      onPressed: () => ref
                                          .read(
                                            sessionPresentationProvider
                                                .notifier,
                                          )
                                          .openPanel(SessionPanel.chat),
                                      child: const Text('Open chat'),
                                    ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remembered').last);
      await tester.pumpAndSettle();
      check(find.text('Remembered').evaluate()).isNotEmpty();

      await tester.tap(find.byTooltip('Close chat'));
      await tester.pumpAndSettle();
      check(find.text('Open chat').evaluate()).isNotEmpty();
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();
      final selector = find.byKey(
        const ValueKey('session-chat-recipient-selector'),
      );
      check(
        find
            .descendant(of: selector, matching: find.text('Remembered'))
            .evaluate(),
      ).isNotEmpty();
      check(find.text('Find people').evaluate()).isEmpty();
      await tester.tap(find.byTooltip('Close chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open room chat'));
      await tester.pumpAndSettle();
      check(
        find
            .descendant(of: selector, matching: find.text('Remembered'))
            .evaluate(),
      ).isNotEmpty();

      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Everyone').last);
      await tester.pumpAndSettle();
      check(find.text('Everyone').evaluate()).isNotEmpty();
      await tester.tap(find.byTooltip('Close chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open room chat'));
      await tester.pumpAndSettle();
      check(find.text('Everyone').evaluate()).isNotEmpty();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('switches conversations from the people dropdown', (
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
          historyUpdatedAt: DateTime(2024),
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
          historyUpdatedAt: DateTime(2024),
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
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('First').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'First draft');
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Second draft');
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('First').last);
      await tester.pumpAndSettle();
      check(find.text('First').first.evaluate()).isNotEmpty();
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second').last);
      await tester.pumpAndSettle();
      check(find.text('Second').first.evaluate()).isNotEmpty();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('recipient picker opens a private conversation', (
      tester,
    ) async {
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
        historyUpdatedAt: DateTime(2024),
        isUnread: false,
        canSend: true,
      );
      when(
        () => repository.getConversation('persistent-conversation'),
      ).thenAnswer((_) async => conversation);
      when(
        () => repository.openConversation('keeper-1'),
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
          child: MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: const SessionKeyboardShortcuts(
              child: Scaffold(body: SessionChatPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      when(
        () => repository.getRecipients(
          search: 'Keeper',
          limit: any(named: 'limit'),
          offset: 0,
        ),
      ).thenAnswer(
        (_) async => const PagedRecipientSchema(
          count: 2,
          items: [
            RecipientSchema(
              name: 'Keeper',
              slug: 'keeper-1',
              profileAvatarSeed: null,
              profileImage: null,
              recentSessionTitle: null,
              recentSessionStart: null,
              recentSessionSlug: null,
              allowedActions: [],
            ),
          ],
        ),
      );
      when(
        () => repository.getRecipients(
          search: 'Keeper',
          limit: any(named: 'limit'),
          offset: 1,
        ),
      ).thenAnswer(
        (_) async => const PagedRecipientSchema(
          count: 2,
          items: [
            RecipientSchema(
              name: 'Kendall',
              slug: 'keeper-2',
              profileAvatarSeed: null,
              profileImage: null,
              recentSessionTitle: null,
              recentSessionStart: null,
              recentSessionSlug: null,
              allowedActions: [],
            ),
          ],
        ),
      );
      await tester.enterText(find.byType(TextField).first, 'Keeper');
      await tester.pumpAndSettle();
      check(find.text('Load more people').evaluate()).isNotEmpty();
      await tester.tap(find.text('Load more people'));
      await tester.pumpAndSettle();
      check(find.text('Kendall').evaluate()).isNotEmpty();
      await tester.tap(find.text('Keeper').last);
      await tester.pumpAndSettle();
      check(find.text('Keeper').evaluate()).isNotEmpty();
      check(find.text('Back to conversations').evaluate()).isEmpty();
      verify(() => repository.openConversation('keeper-1')).called(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('recipient discovery stays in the people dropdown', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      when(
        () => repository.getMessagePage(
          'existing-thread',
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer((_) async => const MessagePageSchema(count: 0, items: []));
      final conversation = ConversationSummarySchema(
        id: 'existing-thread',
        peer: const PeerSchema(
          name: 'Last recipient',
          slug: 'peer-1',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        historyUpdatedAt: DateTime(2024),
        isUnread: false,
        canSend: true,
      );
      await pumpChatSheet(
        tester,
        isKeeper: false,
        messages: const [],
        session: session,
        authState: AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'participant@example.com',
            slug: const Omittable('participant-1'),
            name: const Omittable('Participant'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
        conversations: [conversation],
        messagesRepository: repository,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SessionChatPanel)),
        listen: false,
      );
      container
          .read(sessionDirectChatProvider('session-1').notifier)
          .selectConversation('existing-thread');
      await tester.pump();
      container
          .read(sessionDirectChatProvider('session-1').notifier)
          .clearConversation();
      container.read(sessionPresentationProvider.notifier).openDirectChat();
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      check(find.text('Last recipient').evaluate()).isNotEmpty();
      check(find.text('Back to conversations').evaluate()).isEmpty();
      check(find.text('Find a recipient').evaluate()).isEmpty();
    });

    testWidgets('ignores a Keeper conversation response after account change', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      final opening = Completer<ConversationSummarySchema>();
      final conversation = ConversationSummarySchema(
        id: 'stale-conversation',
        peer: const PeerSchema(
          name: 'Heather',
          slug: 'keeper-1',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: DateTime(2024),
        historyUpdatedAt: DateTime(2024),
        isUnread: false,
        canSend: true,
      );
      when(
        () => repository.getInbox(
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer(
        (_) async => const ConversationPageSchema(
          count: 0,
          items: [],
          totalUnreadCount: 0,
        ),
      );
      when(
        () => repository.openConversation('keeper-1'),
      ).thenAnswer((_) => opening.future);
      final authState = AuthState.authenticated(
        user: UserSchema(
          isMessagingKeeper: false,
          email: 'participant@example.com',
          slug: const Omittable('participant-1'),
          name: const Omittable('Participant'),
          profileAvatarType: ProfileAvatarTypeEnum.td,
          circleCount: 0,
          dateCreated: DateTime(2024),
        ),
      );
      final authController = _MutableAuthController(authState);

      await pumpChatSheet(
        tester,
        isKeeper: false,
        messages: const [],
        session: session,
        authState: authState,
        authController: authController,
        messagesRepository: repository,
      );
      await tester.tap(find.text('Message Keeper privately'));
      await tester.pump();
      authController.update(
        AuthState.authenticated(
          user: UserSchema(
            isMessagingKeeper: false,
            email: 'other@example.com',
            slug: const Omittable('other-account'),
            name: const Omittable('Other account'),
            profileAvatarType: ProfileAvatarTypeEnum.td,
            circleCount: 0,
            dateCreated: DateTime(2024),
          ),
        ),
      );
      await tester.pump();
      opening.complete(conversation);
      await tester.pumpAndSettle();

      check(find.text('Everyone').evaluate()).isNotEmpty();
      check(find.text('View Everyone messages').evaluate()).isEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('does not switch to Everyone while disconnected', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      when(
        () => repository.getInbox(
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer(
        (_) async => const ConversationPageSchema(
          count: 0,
          items: [],
          totalUnreadCount: 0,
        ),
      );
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
        connected: false,
        messagesRepository: repository,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SessionChatPanel)),
        listen: false,
      );
      container.read(sessionPresentationProvider.notifier).openDirectChat();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Everyone').last, warnIfMissed: false);
      await tester.pump();
      check(
        find
            .descendant(
              of: find.byKey(const ValueKey('session-chat-recipient-selector')),
              matching: find.text('People'),
            )
            .evaluate(),
      ).isNotEmpty();
      check(find.text('Find people').evaluate()).isNotEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('switches between Everyone and Direct conversations', (
      tester,
    ) async {
      final repository = _FakeMessagesRepository();
      when(
        () => repository.getInbox(
          page: any(named: 'page'),
          perPage: any(named: 'perPage'),
        ),
      ).thenAnswer(
        (_) async => const ConversationPageSchema(
          count: 0,
          items: [],
          totalUnreadCount: 0,
        ),
      );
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
        messagesRepository: repository,
      );

      check(find.text('Welcome everyone').evaluate()).length.equals(1);
      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      check(find.text('Welcome everyone').evaluate()).isNotEmpty();
      check(find.text('No direct conversations yet.').evaluate()).isEmpty();

      await tester.tap(
        find.byKey(const ValueKey('session-chat-recipient-selector')),
      );
      await tester.pumpAndSettle();
      check(find.text('Everyone').evaluate()).isNotEmpty();
      check(find.text('No direct conversations yet.').evaluate()).isEmpty();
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
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: Builder(
              builder: (context) {
                return Scaffold(
                  body: TextButton(
                    onPressed: () => unawaited(
                      showSessionChat(
                        context,
                        sessionSlug: 'session-1',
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
  });
}
