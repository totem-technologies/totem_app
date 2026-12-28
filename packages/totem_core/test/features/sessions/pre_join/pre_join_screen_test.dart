import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, SessionOptions;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/services/connectivity_service.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import 'package:totem_core/features/permissions/adapters/media_permission_adapter.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/permissions/platform_info.dart';
import 'package:totem_core/features/permissions/ui/priming_sheet.dart';
import 'package:totem_core/features/permissions/ui/recovery.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_flow_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_preview_card.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_view.dart';
import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/screens/error_screen.dart';
import 'package:totem_core/features/sessions/screens/room_screen.dart';
import 'package:totem_core/features/sessions/screens/session_chat_panel.dart';
import 'package:totem_core/features/sessions/screens/session_disconnected.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_camera_button.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_mic_button.dart';
import 'package:totem_core/features/sessions/widgets/action_button.dart';
import 'package:totem_core/features/sessions/widgets/session_declined_view.dart';
import 'package:totem_core/features/sessions/widgets/session_keyboard_shortcuts.dart';
import 'package:totem_core/features/sessions/widgets/session_panels.dart';

import 'package:totem_core/features/sessions/widgets/session_waiting_view.dart';
import 'package:totem_core/shared/router.dart';

import '../../../mocks/flutter_foreground_task_mock.dart';
import '../../../setup.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../livekit_mocks.dart';

const _slug = 'pre-join-screen-test';

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._authState);

  AuthState _authState;
  final _authChanges = StreamController<AuthState>.broadcast();

  @override
  AuthState build() {
    ref.onDispose(() => unawaited(_authChanges.close()));
    return _authState;
  }

  void update(AuthState authState) {
    _authState = authState;
    state = authState;
    _authChanges.add(authState);
  }

  @override
  Stream<AuthState> get authStateChanges => _authChanges.stream;

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  bool get isAuthenticated => _authState.status == AuthStatus.authenticated;

  @override
  Future<void> logout() async {}

  @override
  UserSchema? get user => _authState.user;
}

class _KeeperMessagesRepository extends Fake implements MessagesRepository {
  final openedRecipients = <String>[];
  List<ConversationSummarySchema> inboxItems = const [];

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async => ConversationPageSchema(
    count: inboxItems.length,
    items: inboxItems,
    totalUnreadCount: inboxItems.where((item) => item.isUnread).length,
  );

  static final conversation = ConversationSummarySchema(
    id: 'keeper-conversation',
    peer: const PeerSchema(
      name: 'Keeper',
      slug: 'keeper',
      profileAvatarSeed: null,
      profileImage: null,
    ),
    lastMessage: null,
    latestActivityAt: null,
    historyUpdatedAt: DateTime(2024),
    isUnread: false,
    canSend: true,
  );

  @override
  Future<ConversationSummarySchema> openConversation(
    String recipientSlug,
  ) async {
    openedRecipients.add(recipientSlug);
    return conversation;
  }

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => const PagedRecipientSchema(items: [], count: 0);

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async => conversation;

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => const MessagePageSchema(count: 0, items: []);

  @override
  Future<void> markAsRead(String conversationId) async {}
}

class _TrackFactory extends PreJoinPreviewTrackFactory {
  final videoTracks = <MockLocalVideoTrack>[];
  final audioTracks = <MockLocalAudioTrack>[];

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    final track = MockLocalVideoTrack();
    videoTracks.add(track);
    return track;
  }

  @override
  Future<LocalAudioTrack?> createAudioTrack() async {
    final track = MockLocalAudioTrack();
    audioTracks.add(track);
    when(track.createListener).thenReturn(MockTrackEventsListener());
    return track;
  }
}

class _DelayedTrackFactory extends _TrackFactory {
  final cameraGate = Completer<void>();

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    await cameraGate.future;
    return null;
  }
}

const _options = SessionOptions(
  sessionSlug: _slug,
  token: 'token',
  cameraEnabled: true,
  microphoneEnabled: true,
  speakerEnabled: true,
  cameraOptions: SessionController.defaultCameraCaptureOptions,
);

const _sessionState = SessionRoomState(
  connection: ConnectionState(
    phase: SessionPhase.connected,
    state: RoomConnectionState.connected,
  ),
  participants: ParticipantsState(),

  turn: SessionTurnState(
    roomState: RoomState(
      keeper: 'keeper',
      nextSpeaker: Omittable(''),
      currentSpeaker: Omittable(''),
      status: RoomStatus.waitingRoom,
      turnState: TurnState.idle,
      sessionSlug: _slug,
      statusDetail: RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
      talkingOrder: <String>[],
      version: 1,
      roundNumber: 1,
    ),
  ),
);

ConversationSummarySchema _directConversation(
  String id,
  String messageId,
  String senderId,
) => ConversationSummarySchema(
  id: id,
  peer: const PeerSchema(
    name: 'Peer',
    slug: 'peer',
    profileAvatarSeed: null,
    profileImage: null,
  ),
  lastMessage: MessageSchema(
    id: messageId,
    conversationId: id,
    senderId: senderId,
    text: messageId,
    sentAt: DateTime(2024),
    clientMessageId: messageId,
  ),
  latestActivityAt: DateTime(2024),
  historyUpdatedAt: DateTime(2024),
  isUnread: true,
  canSend: true,
);

class _WaitingAdmissionFlowController extends PreJoinFlowController {
  _WaitingAdmissionFlowController(
    this.keeperAvailability, {
    this.sessionOptions,
  });

  final AdmissionKeeperAvailability keeperAvailability;
  final SessionOptions? sessionOptions;

  @override
  PreJoinFlowState build(String sessionSlug) => PreJoinFlowState(
    phase: PreJoinFlowPhase.pending,
    admissionStatus: AdmissionStatus.pending,
    keeperAvailability: keeperAvailability,
    sessionOptions: sessionOptions,
  );
}

class _BlockingAdmissionFlowController extends PreJoinFlowController {
  _BlockingAdmissionFlowController(this.cancelGate);

  final Completer<void> cancelGate;
  int cancellationCount = 0;

  @override
  PreJoinFlowState build(String sessionSlug) => const PreJoinFlowState(
    phase: PreJoinFlowPhase.pending,
    admissionStatus: AdmissionStatus.pending,
  );

  @override
  Future<void> cancelAdmission() async {
    cancellationCount++;
    await cancelGate.future;
  }
}

class _RecordingTotemRouter extends FakeTotemRouter {
  bool? tabCloseConfirmationEnabled;
  int popOrHomeCount = 0;
  HomeRoutes? homeRoute;

  @override
  void toHome([HomeRoutes route = HomeRoutes.initialRoute]) {
    homeRoute = route;
  }

  @override
  void setTabCloseConfirmationEnabled(bool enabled) {
    tabCloseConfirmationEnabled = enabled;
  }

  @override
  void popOrHome([BuildContext? context]) {
    popOrHomeCount++;
  }
}

class _MutableFlowController extends PreJoinFlowController {
  @override
  PreJoinFlowState build(String sessionSlug) => const PreJoinFlowState();

  void setPhase(PreJoinFlowPhase phase, {AdmissionStatus? admissionStatus}) {
    state = PreJoinFlowState(phase: phase, admissionStatus: admissionStatus);
  }
}

class _TerminalAdmissionFlowController extends PreJoinFlowController {
  _TerminalAdmissionFlowController(this.status, {this.error});

  final AdmissionStatus status;
  final Object? error;

  @override
  PreJoinFlowState build(String sessionSlug) =>
      PreJoinFlowState(admissionStatus: status, error: error);
}

class _ConnectingSessionController extends SessionController {
  @override
  SessionRoomState build(SessionOptions options) => SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connecting,
      state: RoomConnectionState.connecting,
    ),
    participants: _sessionState.participants,
    turn: _sessionState.turn,
  );
}

class _SuccessfulSessionController extends SessionController {
  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) async =>
      SessionJoinResult.success;
}

class _FailingSessionController extends SessionController {
  static Object? cause;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Object? get lastJoinFailure => cause;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) async =>
      SessionJoinResult.retryableFailure;

  @override
  Future<bool> resetAfterFailedJoin() async => true;
}

class _PendingSessionController extends SessionController {
  static Completer<SessionJoinResult>? joinCompleter;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) =>
      joinCompleter!.future;
}

SessionDetailSchema _event({
  DateTime? start,
  List<NextSessionSchema>? nextEvents,
}) => SessionDetailSchema(
  slug: _slug,
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'space',
    title: 'Space',
    imageLink: null,
    shortDescription: 'Test',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      slug: const Omittable('keeper'),
      name: const Omittable('Morgan Keeper'),
    ),
    category: null,
    subscribers: 0,
    recurring: null,
    price: 0,
    nextEvents: nextEvents ?? const [],
  ),
  content: 'A quiet space to connect and reflect.',
  seatsLeft: 4,
  duration: 60,
  start: start ?? DateTime.now().add(const Duration(minutes: 5)),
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

NextSessionSchema _nextSession({String slug = 'next-session'}) =>
    NextSessionSchema(
      slug: slug,
      start: DateTime.now().add(const Duration(days: 1)),
      link: '',
      title: 'Next session',
      seatsLeft: 4,
      duration: 60,
      meetingProvider: MeetingProviderEnum.livekit,
      calLink: '',
      attending: false,
      cancelled: false,
      open: true,
      joinable: true,
    );

void main() {
  late VoidCallback restoreWebRtcChannels;

  setUp(() {
    LeakTesting.settings = LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    );
  });

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupAppConfig();
    TotemRouter.instance = FakeTotemRouter();
    silenceLogger();
    setupMockFlutterForegroundTask();
    restoreWebRtcChannels = stubFlutterWebRtcChannels();
  });

  tearDownAll(() {
    restoreWebRtcChannels();
    clearMockFlutterForegroundTask();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    Object? tokenError,
    bool sessionEnded = false,
    bool alreadyPresent = false,
    bool successfulJoin = false,
    bool pendingJoin = false,
    bool failingJoin = false,
    bool initiallyOffline = false,
    bool earlyParticipant = false,
    bool waitingForAdmission = false,
    bool waitingInSessionScope = false,
    AdmissionKeeperAvailability keeperAvailability =
        AdmissionKeeperAvailability.checking,
    AdmissionStatus? terminalAdmissionStatus,
    Object? terminalAdmissionError,
    Future<JoinResponse> Function()? getSessionToken,
    Future<SessionDetailSchema> Function()? getSession,
    Future<bool> Function()? confirmRsvp,
    _KeeperMessagesRepository? messagesRepository,
    void Function(_MutableAuthController)? captureAuthController,
    DateTime Function()? now,
    PreJoinPreviewTrackFactory? trackFactory,
    PreJoinFlowController Function()? flowController,
    FakeMediaPermissionAdapter? adapter,
    PlatformInfo platform = const IosApp(),
  }) async {
    final authController = _MutableAuthController(
      AuthState.authenticated(
        user: UserSchema(
          isMessagingKeeper: false,
          profileAvatarType: ProfileAvatarTypeEnum.td,
          circleCount: 0,
          email: 'user@example.com',
          dateCreated: DateTime(2024),
          name: const Omittable('Test User'),
          slug: Omittable(earlyParticipant ? 'participant' : 'keeper'),
        ),
      ),
    );
    captureAuthController?.call(authController);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformInfoProvider.overrideWithValue(platform),
          mediaPermissionAdapterProvider.overrideWithValue(
            adapter ?? FakeMediaPermissionAdapter(),
          ),
          authControllerProvider.overrideWith(() => authController),
          preJoinPreviewTrackFactoryProvider.overrideWithValue(
            trackFactory ?? _TrackFactory(),
          ),
          isOfflineProvider.overrideWith(
            (ref) => Stream.value(initiallyOffline),
          ),
          messageCacheProvider.overrideWithValue(
            MessageCache(SecureStorage(), enabled: false),
          ),
          getRecommendedSessionsProvider(limit: 1).overrideWith((_) => []),
          if (messagesRepository != null)
            messagesRepositoryProvider.overrideWithValue(messagesRepository),
          if (confirmRsvp != null)
            rsvpConfirmProvider(
              'next-session',
            ).overrideWith((_) => confirmRsvp()),
          sessionTokenProvider(_slug).overrideWith((_) {
            if (getSessionToken != null) return getSessionToken();
            // ApiError is the generated client's failure value and deliberately
            // does not implement Exception.
            // ignore: only_throw_errors
            if (tokenError != null) throw tokenError;
            return Future.syncValue(
              JoinResponse(token: 'token', isAlreadyPresent: alreadyPresent),
            );
          }),
          sessionProvider(_slug).overrideWith(
            (_) =>
                getSession?.call() ??
                Future.syncValue(
                  _event(
                    start: earlyParticipant
                        ? DateTime.now().add(const Duration(hours: 1))
                        : null,
                  ).copyWith(ended: sessionEnded),
                ),
          ),
          if (waitingForAdmission)
            preJoinFlowControllerProvider(_slug).overrideWith(
              () => _WaitingAdmissionFlowController(
                keeperAvailability,
                sessionOptions: waitingInSessionScope ? _options : null,
              ),
            ),
          if (terminalAdmissionStatus != null)
            preJoinFlowControllerProvider(_slug).overrideWith(
              () => _TerminalAdmissionFlowController(
                terminalAdmissionStatus,
                error: terminalAdmissionError,
              ),
            ),
          if (flowController != null)
            preJoinFlowControllerProvider(_slug).overrideWith(flowController),

          if (waitingInSessionScope) ...[
            sessionControllerProvider(
              _options,
            ).overrideWith(_ConnectingSessionController.new),
            sessionMessagesProvider.overrideWith((ref) => const []),
          ],
          if (successfulJoin)
            sessionControllerProvider(
              _options,
            ).overrideWith(_SuccessfulSessionController.new),
          if (failingJoin)
            sessionControllerProvider(
              _options,
            ).overrideWith(_FailingSessionController.new),
          if (pendingJoin) ...[
            sessionControllerProvider(
              _options,
            ).overrideWith(_PendingSessionController.new),
          ],
        ],
        child: SentryDisplayWidget(
          child: MaterialApp(
            home: ProviderScope(
              key: const ValueKey(_slug),
              overrides: [sessionScopeProvider.overrideWith((_) => null)],
              child: PreJoinScreen(
                sessionSlug: _slug,
                now: now ?? DateTime.now,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  for (final isKeeper in [false, true]) {
    testWidgets(
      '${isKeeper ? 'Keeper' : 'participant'} opens chat before joining',
      (tester) async {
        final messages = _KeeperMessagesRepository();
        await pumpScreen(
          tester,
          earlyParticipant: !isKeeper,
          messagesRepository: messages,
        );

        await tester.tap(find.bySemanticsLabel('Direct messages'));
        await tester.pumpAndSettle();

        check(find.byType(SessionChatPanel).evaluate()).length.equals(1);
        if (isKeeper) {
          check(find.text('Everyone').evaluate()).isNotEmpty();
          check(find.text('Find people').evaluate()).isNotEmpty();
        } else {
          check(find.text('Keeper').evaluate()).isNotEmpty();
          check(messages.openedRecipients).isNotEmpty();
        }
      },
    );
  }

  testWidgets('shows inbox unread state on the pre-join chat button', (
    tester,
  ) async {
    final messages = _KeeperMessagesRepository()
      ..inboxItems = [
        _directConversation('keeper-conversation', 'message', 'peer'),
      ];
    await pumpScreen(
      tester,
      earlyParticipant: true,
      messagesRepository: messages,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PreJoinScreen)),
    );
    await container
        .read(inboxUnreadProvider('participant').notifier)
        .refresh(clear: true);
    await tester.pump();

    check(
      find.bySemanticsLabel('Direct messages, unread').evaluate(),
    ).isNotEmpty();

    await tester.tap(find.bySemanticsLabel('Direct messages, unread'));
    await tester.pumpAndSettle();

    check(find.byType(SessionChatPanel).evaluate()).length.equals(1);
  });

  testWidgets('closes the Keeper panel when the account changes', (
    tester,
  ) async {
    late _MutableAuthController authController;
    await pumpScreen(
      tester,
      messagesRepository: _KeeperMessagesRepository(),
      captureAuthController: (controller) => authController = controller,
      getSession: () async => _event().copyWith(canMessageKeeper: () => true),
    );

    await tester.tap(find.bySemanticsLabel('Direct messages'));
    await tester.pump();
    await tester.pump();
    check(find.byType(SessionChatPanel).evaluate()).length.equals(1);

    authController.update(AuthState.unauthenticated());
    await tester.pumpAndSettle();

    check(find.byType(SessionChatPanel).evaluate()).isEmpty();
  });

  testWidgets(
    'pre-join Direct banners baseline, deduplicate, and open the message thread',
    (tester) async {
      final repository = _KeeperMessagesRepository();
      late _MutableAuthController authController;
      await pumpScreen(
        tester,
        messagesRepository: repository,
        captureAuthController: (controller) => authController = controller,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PreJoinScreen)),
      );
      final inbox = container.read(inboxUnreadProvider('keeper').notifier);
      repository.inboxItems = [
        _directConversation('existing', 'old-incoming', 'peer'),
      ];
      await inbox.refresh(clear: true);
      await tester.pump();
      check(find.text('old-incoming').evaluate()).isEmpty();

      repository.inboxItems = [
        _directConversation('existing', 'old-incoming', 'peer'),
        _directConversation('new-thread', 'new-incoming', 'peer'),
        _directConversation('self-thread', 'own-message', 'keeper'),
      ];
      await inbox.refresh(force: true);
      await tester.pump();
      check(find.text('new-incoming').evaluate()).length.equals(1);
      check(find.text('own-message').evaluate()).isEmpty();
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.text('new-incoming'));
      await tester.pumpAndSettle();
      check(find.byType(SessionChatPanel).evaluate()).length.equals(1);
      check(
        container.read(sessionDirectChatProvider(_slug)).conversationId,
      ).equals('new-thread');

      await inbox.refresh(force: true);
      await tester.pump();
      check(find.text('new-incoming').evaluate()).length.equals(1);

      authController.update(
        AuthState.authenticated(
          user: authController.user!.copyWith(slug: const Omittable('other')),
        ),
      );
      await tester.pump();
      await tester.pump();
      check(find.text('new-incoming').evaluate()).isEmpty();
      final otherInbox = container.read(inboxUnreadProvider('other').notifier);
      repository.inboxItems = const [];
      await otherInbox.refresh(clear: true);
      await tester.pump();

      repository.inboxItems = [
        _directConversation('other-new', 'other-incoming', 'peer'),
      ];
      await otherInbox.refresh(force: true);
      await tester.pump();
      check(find.text('other-incoming').evaluate()).length.equals(1);
    },
  );

  testWidgets(
    'nested loading keeps Direct banners until the action bar owns them',
    (tester) async {
      final repository = _KeeperMessagesRepository()
        ..inboxItems = [
          _directConversation('existing', 'old-incoming', 'peer'),
        ];
      await pumpScreen(
        tester,
        successfulJoin: true,
        messagesRepository: repository,
      );
      final preJoinContainer = ProviderScope.containerOf(
        tester.element(find.byType(PreJoinScreen)),
      );
      await preJoinContainer
          .read(inboxUnreadProvider('keeper').notifier)
          .refresh(clear: true);
      await tester.pump();

      unawaited(
        tester
            .widget<ActionButton>(find.byType(ActionButton))
            .onActionCompleted(),
      );
      await tester.pump();
      await tester.pump();
      check(find.byType(VideoSessionScreen).evaluate()).isNotEmpty();
      check(find.byType(ActionBarChatButton).evaluate()).isEmpty();

      repository.inboxItems = [
        _directConversation('existing', 'old-incoming', 'peer'),
        _directConversation('joined-thread', 'joined-incoming', 'peer'),
      ];
      await preJoinContainer
          .read(inboxUnreadProvider('keeper').notifier)
          .refresh(force: true);
      await tester.pump();
      check(find.text('joined-incoming').evaluate()).length.equals(1);
    },
  );

  testWidgets(
    'Direct arrivals after an empty inbox notify on resume without duplicates',
    (tester) async {
      final repository = _KeeperMessagesRepository();
      await pumpScreen(tester, messagesRepository: repository);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PreJoinScreen)),
      );
      final messageSync = container.read(messageSyncProvider.notifier);
      await messageSync.refresh();
      await tester.pump();
      check(container.read(inboxUnreadProvider('keeper')).page).equals(1);
      check(container.read(inboxUnreadProvider('keeper')).items).isEmpty();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      repository.inboxItems = [
        _directConversation('background-thread', 'background-incoming', 'peer'),
      ];
      await messageSync.refreshFromSessionEvent();
      await tester.pump();
      check(find.text('background-incoming').evaluate()).isEmpty();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      check(find.text('background-incoming').evaluate()).length.equals(1);

      await messageSync.refresh();
      await tester.pump();
      check(find.text('background-incoming').evaluate()).length.equals(1);
    },
  );

  testWidgets(
    'pending admission nested panels notify and open their scoped thread',
    (tester) async {
      final repository = _KeeperMessagesRepository();
      await pumpScreen(
        tester,
        waitingForAdmission: true,
        waitingInSessionScope: true,
        messagesRepository: repository,
      );
      final panelFinder = find.byType(SessionPanels);
      check(panelFinder.evaluate()).length.equals(1);
      final container = ProviderScope.containerOf(tester.element(panelFinder));
      final inbox = container.read(inboxUnreadProvider('keeper').notifier);
      await inbox.refresh(clear: true);
      await tester.pump();

      repository.inboxItems = [
        _directConversation('pending-thread', 'pending-incoming', 'peer'),
      ];
      await inbox.refresh(force: true);
      await tester.pump();
      check(find.text('pending-incoming').evaluate()).length.equals(1);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('pending-incoming'));

      check(
        container.read(sessionDirectChatProvider(_slug)).conversationId,
      ).equals('pending-thread');
      check(
        container.read(sessionPresentationProvider).directChatMode,
      ).isTrue();
    },
  );

  testWidgets('Direct inbox opens while waiting for admission', (tester) async {
    await pumpScreen(
      tester,
      waitingForAdmission: true,
      messagesRepository: _KeeperMessagesRepository(),
    );

    await tester.tap(find.bySemanticsLabel('Direct messages'));
    await tester.pump();
    await tester.pump();

    check(find.byType(SessionChatPanel).evaluate()).length.equals(1);
  });

  for (final (label, cause, note) in <(String, Object?, String)>[
    (
      'the camera or microphone',
      TrackCreateException(),
      "We couldn't start your camera or microphone.",
    ),
    (
      'the connection',
      ConnectException('timed out', reason: ConnectionErrorReason.Timeout),
      'Check your connection and try again.',
    ),
    (
      'an unreachable video server on web',
      ClientException('Failed to fetch'),
      'Check your connection and try again.',
    ),
    (
      'an unknown cause',
      null,
      "We couldn't join the session. Please try again.",
    ),
  ]) {
    testWidgets('explains a failed join caused by $label', (tester) async {
      _FailingSessionController.cause = cause;
      addTearDown(() => _FailingSessionController.cause = null);
      await pumpScreen(tester, failingJoin: true);

      await tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted();
      await tester.pump();
      await tester.pump();

      check(find.textContaining(note).evaluate()).length.equals(1);
      check(find.byType(VideoSessionScreen).evaluate()).isEmpty();
      check(
        tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
      ).isTrue();
    });
  }

  for (final isKeeper in [true, false]) {
    testWidgets(
      'welcomes ${isKeeper ? 'the Keeper' : 'a participant'} by name',
      (tester) async {
        await pumpScreen(tester, earlyParticipant: !isKeeper);

        check(find.text('Welcome, Test User!').evaluate()).length.equals(1);
      },
    );
  }

  testWidgets('shows a disabled pre-join shell while checking eligibility', (
    tester,
  ) async {
    var tokenRequests = 0;
    final session = Completer<SessionDetailSchema>();
    final factory = _TrackFactory();
    await pumpScreen(
      tester,
      trackFactory: factory,
      getSessionToken: () {
        tokenRequests++;
        return Future.syncValue(
          const JoinResponse(token: 'token', isAlreadyPresent: false),
        );
      },
      getSession: () => session.future,
    );

    check(tokenRequests).equals(0);
    check(factory.videoTracks).isEmpty();
    check(factory.audioTracks).isEmpty();
    check(tester.widgetList(find.byType(PreJoinView))).length.equals(1);
    check(tester.widgetList(find.byType(CircularProgressIndicator))).isEmpty();
    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isFalse();
    check(
      tester
          .widget<ActionBarMicButton>(find.byType(ActionBarMicButton))
          .onToggle,
    ).isNull();
    check(
      tester
          .widget<ActionBarCameraSwitcherButton>(
            find.byType(ActionBarCameraSwitcherButton),
          )
          .onToggle,
    ).isNull();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('already-ended sessions do not create preview tracks', (
    tester,
  ) async {
    final factory = _TrackFactory();
    await pumpScreen(tester, sessionEnded: true, trackFactory: factory);

    check(factory.videoTracks).isEmpty();
    check(factory.audioTracks).isEmpty();
    check(
      tester.widgetList(find.byType(SessionDisconnectedScreen)),
    ).length.equals(1);
  });

  testWidgets('terminal session errors do not create preview tracks', (
    tester,
  ) async {
    final factory = _TrackFactory();
    await pumpScreen(
      tester,
      trackFactory: factory,
      getSession: () async =>
          throw const ApiError<JoinResponse, RoomErrorResponse>(
            statusCode: 409,
            error: RoomErrorResponse(
              code: ErrorCode.notJoinable,
              message: 'Session is not joinable',
            ),
          ),
    );

    check(factory.videoTracks).isEmpty();
    check(factory.audioTracks).isEmpty();
    check(
      tester.widgetList(find.byType(SessionDisconnectedScreen)),
    ).length.equals(1);
  });

  testWidgets('terminal session error releases active preview tracks', (
    tester,
  ) async {
    Object? sessionError;
    final factory = _TrackFactory();
    await pumpScreen(
      tester,
      trackFactory: factory,
      getSession: () async {
        // ApiError is the generated client's failure value and deliberately
        // does not implement Exception.
        // ignore: only_throw_errors
        if (sessionError != null) throw sessionError;
        return _event();
      },
    );

    check(factory.videoTracks).length.equals(1);
    check(factory.audioTracks).length.equals(1);

    sessionError = const ApiError<JoinResponse, RoomErrorResponse>(
      statusCode: 409,
      error: RoomErrorResponse(
        code: ErrorCode.roomAlreadyEnded,
        message: 'Session already ended',
      ),
    );
    ProviderScope.containerOf(
      tester.element(find.byType(PreJoinScreen)),
    ).invalidate(sessionProvider(_slug));
    await tester.pump();
    await tester.pump();

    check(
      tester.widgetList(find.byType(SessionDisconnectedScreen)),
    ).length.equals(1);
    verify(factory.videoTracks.single.stop).called(1);
    verify(factory.videoTracks.single.dispose).called(1);
    verify(factory.audioTracks.single.stop).called(1);
    verify(factory.audioTracks.single.dispose).called(1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('early participant can join when the T-10 window opens', (
    tester,
  ) async {
    var now = DateTime(2030, 1, 1, 12);
    final start = now.add(const Duration(minutes: 11));
    var tokenRequests = 0;
    final factory = _TrackFactory();
    await pumpScreen(
      tester,
      earlyParticipant: true,

      now: () => now,
      getSession: () async => _event(start: start).copyWith(started: false),
      trackFactory: factory,
      getSessionToken: () {
        tokenRequests++;
        return Future.syncValue(
          const JoinResponse(token: 'token', isAlreadyPresent: false),
        );
      },
    );

    check(tokenRequests).equals(0);
    check(factory.videoTracks).length.equals(1);
    check(factory.audioTracks).length.equals(1);
    check(find.byType(PreJoinView).evaluate()).isNotEmpty();
    check(find.text('Join opens at 12:01 PM.').evaluate()).isNotEmpty();
    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isFalse();

    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();

    check(tokenRequests).equals(0);
    check(find.text('Join opens at 12:01 PM.').evaluate()).isEmpty();
    check(find.byType(PreJoinView).evaluate()).isNotEmpty();
    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isTrue();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('opening the participant window does not join automatically', (
    tester,
  ) async {
    var now = DateTime(2030, 1, 1, 12);
    final start = now.add(const Duration(minutes: 11));
    var tokenRequests = 0;
    await pumpScreen(
      tester,
      earlyParticipant: true,
      now: () => now,
      getSession: () async => _event(start: start).copyWith(started: false),
      getSessionToken: () async {
        tokenRequests++;
        return const JoinResponse(token: 'token', isAlreadyPresent: true);
      },
    );

    check(tokenRequests).equals(0);
    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isFalse();

    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    await tester.pump();

    check(tokenRequests).equals(0);
    check(find.byType(PreJoinView).evaluate()).isNotEmpty();
    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isTrue();
    check(tester.takeException()).isNull();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Keeper can join directly before the participant window', (
    tester,
  ) async {
    final now = DateTime(2030, 1, 1, 12);
    var tokenRequests = 0;
    await pumpScreen(
      tester,
      successfulJoin: true,
      now: () => now,
      getSession: () async => _event(start: now.add(const Duration(hours: 1))),
      getSessionToken: () async {
        tokenRequests++;
        return const JoinResponse(token: 'token', isAlreadyPresent: false);
      },
    );

    check(
      tester.widget<ActionButton>(find.byType(ActionButton)).enabled,
    ).isTrue();
    check(find.byType(SessionWaitingView).evaluate()).isEmpty();
    check(tokenRequests).equals(0);
    unawaited(
      tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted(),
    );
    await tester.pump();
    await tester.pump();

    check(tokenRequests).equals(1);
    check(find.byType(VideoSessionScreen).evaluate()).isNotEmpty();
    check(find.byType(SessionWaitingView).evaluate()).isEmpty();
  });

  for (final leaveControl in <({String name, Finder Function() finder})>[
    (name: 'waiting room card', finder: () => find.text('Leave waiting room')),
    (name: 'pre-join back button', finder: () => find.byTooltip('Back')),
  ]) {
    testWidgets(
      'leaving via the ${leaveControl.name} cancels before exiting once',
      (tester) async {
        final router = _RecordingTotemRouter();
        TotemRouter.instance = router;
        addTearDown(() => TotemRouter.instance = FakeTotemRouter());
        final cancelGate = Completer<void>();
        final flow = _BlockingAdmissionFlowController(cancelGate);
        await pumpScreen(
          tester,
          earlyParticipant: true,
          flowController: () => flow,
        );

        final control = leaveControl.finder();
        check(control.evaluate()).length.equals(1);
        await tester.tap(control);
        await tester.pump();
        await tester.tap(control);
        await tester.pump();

        check(flow.cancellationCount).equals(1);
        check(router.popOrHomeCount).equals(0);
        check(router.tabCloseConfirmationEnabled).isNull();

        cancelGate.complete();
        await tester.pump();

        check(router.tabCloseConfirmationEnabled).equals(false);
        check(router.popOrHomeCount).equals(1);
        check(tester.takeException()).isNull();
      },
    );
  }

  testWidgets('pending admission shows a waiting room with local preview', (
    tester,
  ) async {
    var tokenRequests = 0;
    final factory = _TrackFactory();
    await pumpScreen(
      tester,
      earlyParticipant: true,
      waitingForAdmission: true,
      waitingInSessionScope: true,
      trackFactory: factory,
      getSessionToken: () {
        tokenRequests++;
        return Future.syncValue(
          const JoinResponse(token: 'token', isAlreadyPresent: false),
        );
      },
    );

    check(tokenRequests).equals(0);
    check(factory.videoTracks).length.equals(1);
    check(factory.audioTracks).length.equals(1);
    check(tester.widgetList(find.byType(PreJoinView))).length.equals(1);
    check(
      find.bySemanticsLabel(RegExp('Your video preview, camera on')).evaluate(),
    ).isNotEmpty();
    check(find.byType(VideoSessionScreen).evaluate()).isNotEmpty();
    check(tester.widgetList(find.text('Leave waiting room'))).length.equals(1);
    check(tester.widgetList(find.byType(ActionButton))).isEmpty();
  });

  const reassurance =
      'Your Keeper will let you in when it’s time.\n'
      'No one can see or hear you while you wait.';
  for (final status
      in <
        ({
          AdmissionKeeperAvailability availability,
          String message,
          bool showsTips,
        })
      >[
        (
          availability: AdmissionKeeperAvailability.checking,
          message: reassurance,
          showsTips: true,
        ),
        (
          availability: AdmissionKeeperAvailability.absent,
          message: reassurance,
          showsTips: true,
        ),
        (
          availability: AdmissionKeeperAvailability.unresponsive,
          message:
              "The Keeper hasn't confirmed your request. Ask them to reconnect or update Totem, or leave and try again.",
          showsTips: false,
        ),
      ]) {
    testWidgets(
      'pending admission with a ${status.availability.name} Keeper '
      '${status.showsTips ? 'reassures with grounding tips' : 'warns without tips'}',
      (tester) async {
        await pumpScreen(
          tester,
          earlyParticipant: true,
          waitingForAdmission: true,
          keeperAvailability: status.availability,
        );

        check(
          find.text('You’re in the right place.').evaluate(),
        ).length.equals(1);
        check(find.text(status.message).evaluate()).length.equals(1);
        check(
          find.bySemanticsLabel(RegExp('^Tip: ')).evaluate(),
        ).length.equals(status.showsTips ? 1 : 0);
        check(find.text('Leave waiting room').evaluate()).length.equals(1);
      },
    );
  }

  testWidgets(
    'keeps the preview and media controls mounted across joining states',
    (tester) async {
      final factory = _TrackFactory();
      await pumpScreen(
        tester,
        trackFactory: factory,
        flowController: _MutableFlowController.new,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PreJoinScreen)),
      );
      final flow =
          (container.read(preJoinFlowControllerProvider(_slug).notifier)
                as _MutableFlowController)
            ..setPhase(PreJoinFlowPhase.joining);
      await tester.pump();
      final preview = tester.element(find.byType(LocalParticipantCard));
      final controls = tester.element(
        find.descendant(
          of: find.byType(PreJoinView),
          matching: find.byType(SessionKeyboardShortcuts),
        ),
      );
      check(factory.videoTracks).length.equals(1);
      check(factory.audioTracks).length.equals(1);

      flow.setPhase(
        PreJoinFlowPhase.pending,
        admissionStatus: AdmissionStatus.pending,
      );
      await tester.pump();
      check(
        tester.element(find.byType(LocalParticipantCard)),
      ).identicalTo(preview);
      check(
        tester.element(
          find.descendant(
            of: find.byType(PreJoinView),
            matching: find.byType(SessionKeyboardShortcuts),
          ),
        ),
      ).identicalTo(controls);

      flow.setPhase(
        PreJoinFlowPhase.joining,
        admissionStatus: AdmissionStatus.approved,
      );
      await tester.pump();
      check(
        tester.element(find.byType(LocalParticipantCard)),
      ).identicalTo(preview);
      check(
        tester.element(
          find.descendant(
            of: find.byType(PreJoinView),
            matching: find.byType(SessionKeyboardShortcuts),
          ),
        ),
      ).identicalTo(controls);
      check(factory.videoTracks).length.equals(1);
      check(factory.audioTracks).length.equals(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  for (final status in [AdmissionStatus.denied, AdmissionStatus.expired]) {
    testWidgets('$status shows a declined screen instead of a join action', (
      tester,
    ) async {
      final factory = _TrackFactory();
      await pumpScreen(
        tester,
        terminalAdmissionStatus: status,
        trackFactory: factory,
      );

      check(find.byType(SessionDeclinedView).evaluate()).isNotEmpty();
      check(
        find
            .text(
              status == AdmissionStatus.expired
                  ? 'View sessions'
                  : 'Return to the Space',
            )
            .evaluate(),
      ).isNotEmpty();
      check(find.text('Join session').evaluate()).isEmpty();
      check(find.byType(VideoSessionScreen).evaluate()).isEmpty();
      check(factory.videoTracks).isEmpty();
    });
  }

  testWidgets('expired admission offers a way back to the session schedule', (
    tester,
  ) async {
    final router = _RecordingTotemRouter();
    TotemRouter.instance = router;
    addTearDown(() => TotemRouter.instance = FakeTotemRouter());
    await pumpScreen(tester, terminalAdmissionStatus: AdmissionStatus.expired);

    check(
      find
          .text(
            'We’re sorry we couldn’t connect you to this session. Please return to the schedule to find another session.',
          )
          .evaluate(),
    ).length.equals(1);
    await tester.tap(find.text('View sessions'));
    await tester.pump();

    check(router.homeRoute).equals(HomeRoutes.spaces);
    check(router.tabCloseConfirmationEnabled).equals(false);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('declined offer sign-up is busy then confirms its RSVP', (
    tester,
  ) async {
    final confirmation = Completer<bool>();
    var confirmations = 0;
    var offer = _nextSession();
    await pumpScreen(
      tester,
      terminalAdmissionStatus: AdmissionStatus.denied,
      getSession: () async => _event(nextEvents: [offer]),
      confirmRsvp: () {
        confirmations++;
        return confirmation.future;
      },
    );

    await tester.tap(find.text('Sign up'));
    await tester.pump();
    await tester.tap(find.text('Signing up…'));

    check(confirmations).equals(1);
    check(find.text('Signing up…').evaluate()).isNotEmpty();

    confirmation.complete(true);
    await tester.pump();

    check(find.text("You're signed up").evaluate()).isNotEmpty();

    offer = _nextSession(slug: 'replacement-session');
    ProviderScope.containerOf(
      tester.element(find.byType(PreJoinScreen)),
    ).invalidate(sessionProvider(_slug));
    await tester.pump();
    await tester.pump();

    check(find.text("You're signed up").evaluate()).isEmpty();
    check(find.text('Sign up').evaluate()).isNotEmpty();
  });

  testWidgets(
    'declined offer sign-up failure shows an error and permits retry',
    (tester) async {
      var confirmations = 0;
      await pumpScreen(
        tester,
        terminalAdmissionStatus: AdmissionStatus.denied,
        getSession: () async => _event(nextEvents: [_nextSession()]),
        confirmRsvp: () async {
          confirmations++;
          return false;
        },
      );

      await tester.tap(find.text('Sign up'));
      await tester.pump();

      check(find.text('Failed to attend').evaluate()).isNotEmpty();
      await tester.tap(find.text('Sign up'));
      await tester.pump();

      check(confirmations).equals(2);
    },
  );

  testWidgets(
    'declined offer sign-up exception shows an error and permits retry',
    (tester) async {
      var confirmations = 0;
      await pumpScreen(
        tester,
        terminalAdmissionStatus: AdmissionStatus.denied,
        getSession: () async => _event(nextEvents: [_nextSession()]),
        confirmRsvp: () async {
          confirmations++;
          if (confirmations == 1) throw StateError('offline');
          return true;
        },
      );

      await tester.tap(find.text('Sign up'));
      await tester.pump();

      check(find.text('Failed to attend').evaluate()).isNotEmpty();
      await tester.tap(find.text('Sign up'));
      await tester.pump();

      check(confirmations).equals(2);
      check(find.text("You're signed up").evaluate()).isNotEmpty();
    },
  );

  for (final size in [
    const Size(360, 800),
    const Size(900, 800),
    const Size(1280, 720),
    const Size(1024, 480),
    const Size(700, 400),
  ]) {
    testWidgets('pre-join preview and controls fit at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpScreen(
        tester,
        flowController: _MutableFlowController.new,
        getSessionToken: () async => throw Exception('join unavailable'),
      );

      check(find.byType(PreJoinView).evaluate()).isNotEmpty();
      check(find.byType(LocalParticipantCard).evaluate()).isNotEmpty();
      check(find.byType(ActionButton).evaluate()).isNotEmpty();
      check(tester.takeException()).isNull();
      await tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted();
      await tester.pump();
      check(find.textContaining("We couldn't join").evaluate()).isNotEmpty();
      check(tester.takeException()).isNull();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PreJoinScreen)),
      );
      (container.read(preJoinFlowControllerProvider(_slug).notifier)
              as _MutableFlowController)
          .setPhase(
            PreJoinFlowPhase.pending,
            admissionStatus: AdmissionStatus.pending,
          );
      await tester.pump();
      check(find.text('Leave waiting room').evaluate()).isNotEmpty();
      check(tester.takeException()).isNull();
    });
  }

  testWidgets('pre-join preview defers the token until Join', (tester) async {
    var tokenRequests = 0;
    final token = Completer<JoinResponse>();
    final factory = _DelayedTrackFactory();
    await pumpScreen(
      tester,
      trackFactory: factory,
      getSessionToken: () {
        tokenRequests++;
        return token.future;
      },
    );

    check(tokenRequests).equals(0);
    factory.cameraGate.complete();
    await tester.pump();
    await tester.pump();
    check(tokenRequests).equals(0);

    final joining = tester
        .widget<ActionButton>(find.byType(ActionButton))
        .onActionCompleted();
    await tester.pump();
    check(tokenRequests).equals(1);
    token.completeError(StateError('Test token request canceled'));
    await joining;
  });

  testWidgets(
    'locks media toggles during initial capture',
    (tester) async {
      final factory = _DelayedTrackFactory();
      await pumpScreen(
        tester,
        waitingForAdmission: true,
        trackFactory: factory,
      );

      check(
        tester
            .widget<ActionBarMicButton>(find.byType(ActionBarMicButton))
            .onToggle,
      ).isNull();
      check(
        tester
            .widget<ActionBarCameraSwitcherButton>(
              find.byType(ActionBarCameraSwitcherButton),
            )
            .onToggle,
      ).isNull();

      factory.cameraGate.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      check(
        tester
            .widget<ActionBarMicButton>(find.byType(ActionBarMicButton))
            .onToggle,
      ).isNotNull();
      check(
        tester
            .widget<ActionBarCameraSwitcherButton>(
              find.byType(ActionBarCameraSwitcherButton),
            )
            .onToggle,
      ).isNotNull();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump();
    },
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    ),
  );

  group('media access', () {
    bool joinEnabled(WidgetTester tester) =>
        tester.widget<ActionButton>(find.byType(ActionButton)).enabled;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('X1: already granted needs no sheet and enables Join', (
      tester,
    ) async {
      await pumpScreen(tester);
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).isEmpty();
      check(find.byType(MediaRecoveryBanner).evaluate()).isEmpty();
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets('X2: unknown access shows the priming sheet first', (
      tester,
    ) async {
      final factory = _TrackFactory();
      await pumpScreen(
        tester,
        trackFactory: factory,
        adapter: FakeMediaPermissionAdapter(
          camera: MediaPermission.unknown,
          microphone: MediaPermission.unknown,
        ),
      );
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).length.equals(1);
      check(factory.videoTracks).isEmpty();
      check(factory.audioTracks).isEmpty();
      check(joinEnabled(tester)).isFalse();
    });

    testWidgets('X5: granting from the sheet starts the preview and Join', (
      tester,
    ) async {
      final factory = _TrackFactory();
      await pumpScreen(
        tester,
        trackFactory: factory,
        adapter: FakeMediaPermissionAdapter(
          camera: MediaPermission.unknown,
          microphone: MediaPermission.unknown,
          requestResults: {MediaKind.microphone: MediaPermission.granted},
        ),
      );
      await settle(tester);

      await tester.tap(find.text('Microphone'));
      await settle(tester);

      check(factory.audioTracks).length.equals(1);
      check(factory.videoTracks).isEmpty();
      await tester.tap(find.text('Continue'));
      await settle(tester);
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets("X2: the sheet's main action asks for the microphone", (
      tester,
    ) async {
      Finder inSheet(String text) => find.descendant(
        of: find.byType(MediaPrimingSheet),
        matching: find.text(text),
      );
      final adapter = FakeMediaPermissionAdapter(
        camera: MediaPermission.unknown,
        microphone: MediaPermission.unknown,
        requestResults: {MediaKind.microphone: MediaPermission.granted},
      );
      await pumpScreen(tester, adapter: adapter);
      await settle(tester);
      check(inSheet('Not now').evaluate()).length.equals(1);

      await tester.tap(inSheet('Allow microphone'));
      await settle(tester);

      check(adapter.requested).deepEquals([MediaKind.microphone]);
      check(inSheet('Not now').evaluate()).isEmpty();
      await tester.tap(inSheet('Continue'));
      await settle(tester);
      check(find.byType(MediaPrimingSheet).evaluate()).isEmpty();
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets('X2: turning on a waiting mic asks and captures once', (
      tester,
    ) async {
      final factory = _TrackFactory();
      final adapter = FakeMediaPermissionAdapter(
        microphone: MediaPermission.unknown,
        requestResults: {MediaKind.microphone: MediaPermission.granted},
      );
      await pumpScreen(tester, trackFactory: factory, adapter: adapter);
      await settle(tester);
      await tester.tap(find.text('Not now'));
      await settle(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Microphone off')));
      await settle(tester);

      check(adapter.requested).deepEquals([MediaKind.microphone]);
      check(factory.audioTracks).length.equals(1);
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets('X3: a refused camera still allows joining', (tester) async {
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(camera: MediaPermission.blocked),
      );
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).isEmpty();
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets('X4: the mic toggle relies on the banner, not a dialog', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(
          microphone: MediaPermission.blocked,
        ),
      );
      await settle(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Microphone off')));
      await settle(tester);

      check(find.byType(MediaRecoveryDialog).evaluate()).isEmpty();
      check(find.byType(MediaRecoveryBanner).evaluate()).length.equals(1);
    });

    testWidgets('X4: the microphone fix fits a small phone', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(
          microphone: MediaPermission.blocked,
        ),
      );
      await settle(tester);

      check(find.byType(MediaRecoveryBanner).evaluate()).length.equals(1);
      check(tester.takeException()).isNull();
    });

    testWidgets('a prompt answered after leaving pre-join is ignored', (
      tester,
    ) async {
      final adapter = FakeMediaPermissionAdapter(
        camera: MediaPermission.unknown,
        requestResults: {MediaKind.camera: MediaPermission.granted},
      )..requestGate = Completer();
      await pumpScreen(tester, adapter: adapter);
      await settle(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Camera off')));
      await tester.pump();
      check(adapter.requested).deepEquals([MediaKind.camera]);

      await tester.pumpWidget(const SizedBox.shrink());
      adapter.requestGate!.complete();
      await tester.pump();

      check(tester.takeException()).isNull();
    });

    testWidgets('X7: a blocked camera toggle explains the fix', (tester) async {
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(camera: MediaPermission.blocked),
      );
      await settle(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Camera off')));
      await settle(tester);

      check(find.byType(MediaRecoveryDialog).evaluate()).length.equals(1);
    });

    testWidgets('priming tiles only act when a tap can fix the device', (
      tester,
    ) async {
      final adapter = FakeMediaPermissionAdapter(
        camera: MediaPermission.restricted,
        microphone: MediaPermission.unknown,
      );
      await pumpScreen(tester, adapter: adapter);
      await settle(tester);

      await tester.tap(find.text('Camera'));
      await settle(tester);
      check(adapter.settingsOpened).equals(0);
      check(adapter.requested).isEmpty();

      await tester.tap(find.text('Microphone'));
      await settle(tester);
      check(adapter.requested).deepEquals([MediaKind.microphone]);
    });

    testWidgets('X2: an ended session shows no priming sheet', (tester) async {
      await pumpScreen(
        tester,
        sessionEnded: true,
        adapter: FakeMediaPermissionAdapter(
          camera: MediaPermission.unknown,
          microphone: MediaPermission.unknown,
        ),
      );
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).isEmpty();
    });

    testWidgets('X2: permission priming precedes the join token request', (
      tester,
    ) async {
      var tokenRequests = 0;
      await pumpScreen(
        tester,
        getSessionToken: () {
          tokenRequests++;
          throw Exception('token failed');
        },
        adapter: FakeMediaPermissionAdapter(
          camera: MediaPermission.unknown,
          microphone: MediaPermission.unknown,
        ),
      );
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).isNotEmpty();
      check(tokenRequests).equals(0);
    });

    testWidgets('X2: an unanswered camera alone brings no sheet back', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(camera: MediaPermission.unknown),
      );
      await settle(tester);

      check(find.byType(MediaPrimingSheet).evaluate()).isEmpty();
      check(joinEnabled(tester)).isTrue();
    });

    testWidgets('A2: a tile Android stops asking for points to Settings', (
      tester,
    ) async {
      final adapter = FakeMediaPermissionAdapter(
        microphone: MediaPermission.denied,
        requestResults: {MediaKind.microphone: MediaPermission.blocked},
      );
      await pumpScreen(tester, adapter: adapter, platform: const AndroidApp());
      await settle(tester);

      await tester.tap(find.text('Microphone'));
      await settle(tester);
      check(adapter.requested).deepEquals([MediaKind.microphone]);
      check(
        find.text("It's off in Settings. Tap to change it.").evaluate(),
      ).length.equals(1);

      await tester.tap(find.text('Microphone'));
      await settle(tester);
      check(adapter.settingsOpened).equals(1);
    });

    testWidgets('X4: a blocked microphone shows its fix and disables Join', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        adapter: FakeMediaPermissionAdapter(
          microphone: MediaPermission.blocked,
        ),
      );
      await settle(tester);

      check(find.byType(MediaRecoveryBanner).evaluate()).length.equals(1);
      check(find.text('Open Settings').evaluate()).length.equals(1);
      check(joinEnabled(tester)).isFalse();
    });
  });

  testWidgets('failed admission explains that the waiting room disconnected', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      terminalAdmissionStatus: AdmissionStatus.failed,
      terminalAdmissionError: StateError('admission transport failed'),
    );

    check(
      find
          .text(
            'Waiting room connection was lost. Check your connection and try again.',
          )
          .evaluate(),
    ).length.equals(1);
  });

  testWidgets('token failures hide error details and offer a retry', (
    tester,
  ) async {
    const sensitiveDetail = 'session-token=super-secret';
    var tokenRequests = 0;
    await pumpScreen(
      tester,
      getSessionToken: () async {
        tokenRequests++;
        throw StateError(sensitiveDetail);
      },
    );

    check(tokenRequests).equals(0);
    check(find.byType(PreJoinView).evaluate()).isNotEmpty();
    final join = tester.widget<ActionButton>(find.byType(ActionButton));
    await join.onActionCompleted();
    await tester.pump();
    await tester.pump();

    check(tokenRequests).equals(1);
    check(find.textContaining("We couldn't join").evaluate()).length.equals(1);
    check(find.textContaining(sensitiveDetail).evaluate()).isEmpty();
    final retry = tester.widget<ActionButton>(find.byType(ActionButton));
    check(retry.enabled).isTrue();
    await retry.onActionCompleted();
    await tester.pump();
    await tester.pump();
    check(tokenRequests).equals(2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('renders offline error when internet prevents joining', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      getSession: () async => throw Exception('session failed'),
      initiallyOffline: true,
    );

    check(tester.widgetList(find.byType(SessionErrorScreen))).length.equals(1);
    check(tester.widgetList(find.text("You're Offline"))).length.equals(1);
    check(
      tester.widgetList(
        find.text(
          'Video sessions require an active internet connection.\n'
          'Check your Wi-Fi or mobile data, then tap below to rejoin.',
        ),
      ),
    ).length.equals(1);
  });

  testWidgets('successful join transitions to VideoSessionScreen', (
    tester,
  ) async {
    await pumpScreen(tester, successfulJoin: true);

    unawaited(
      tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted(),
    );
    await tester.pump();
    await tester.pump();

    check(tester.widgetList(find.byType(VideoSessionScreen))).length.equals(1);
  });

  testWidgets('transitions while the room connection is still pending', (
    tester,
  ) async {
    _PendingSessionController.joinCompleter = Completer<SessionJoinResult>();
    final factory = _TrackFactory();
    await pumpScreen(tester, pendingJoin: true, trackFactory: factory);
    check(factory.videoTracks).length.equals(1);

    unawaited(
      tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted(),
    );
    await tester.pump();
    await tester.pump();

    check(tester.widgetList(find.byType(VideoSessionScreen))).length.equals(1);
    check(find.byType(VideoTrackRenderer).evaluate()).isNotEmpty();
    check(factory.videoTracks).length.equals(1);

    _PendingSessionController.joinCompleter!.complete(
      SessionJoinResult.success,
    );
    await tester.pump();
    check(factory.videoTracks).length.equals(1);
  });

  testWidgets('shows replacement confirmation only after joining', (
    tester,
  ) async {
    await pumpScreen(tester, alreadyPresent: true, successfulJoin: true);
    await tester.pump(const Duration(milliseconds: 300));

    check(
      tester.widgetList(find.text("You're already in this session")),
    ).length.equals(0);

    unawaited(
      tester
          .widget<ActionButton>(find.byType(ActionButton))
          .onActionCompleted(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    check(
      tester.widgetList(find.text("You're already in this session")),
    ).length.equals(1);
    check(tester.widgetList(find.text('Join Here'))).length.equals(1);

    await tester.tap(find.text('Join Here'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    check(
      tester.widgetList(find.text("You're already in this session")),
    ).length.equals(0);
    check(tester.widgetList(find.byType(VideoSessionScreen))).length.equals(1);
  });

  testWidgets('already-present dialog returns true on confirm', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final result = showAlreadyPresentDialog(context);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join Here'));
    await tester.pumpAndSettle();
    check(await result).equals(true);
  });
}
