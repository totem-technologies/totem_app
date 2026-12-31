import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/core/services/connectivity_service.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/media_permission_controller.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/admission/declined_participants_modal.dart';
import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';
import 'package:totem_core/features/sessions/admission/session_admission_overlay.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/media/media_devices_provider.dart';
import 'package:totem_core/features/sessions/providers/session_cues_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/chat.dart';
import 'package:totem_core/features/sessions/screens/error_screen.dart';
import 'package:totem_core/features/sessions/screens/listening_turn_screen.dart';
import 'package:totem_core/features/sessions/screens/room_screen.dart';
import 'package:totem_core/features/sessions/screens/session_disconnected.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/features/sessions/widgets/banned_participants_modal.dart';
import 'package:totem_core/features/sessions/widgets/participant_reorder_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_entry_notice.dart';
import 'package:totem_core/features/sessions/widgets/session_prompts_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/notifications.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../../../setup.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../controllers/core/session_controller_mock.dart';
import '../controllers/features/session_device_controller_mock.dart';
import '../livekit_mocks.dart';
import '../media/test_participants.dart';
import '../media/test_room_transport.dart';

class _MemoryAdmissionPreferences implements SessionAdmissionPreferences {
  final _values = <String, String>{};

  @override
  String? getString(String key) => _values[key];

  @override
  Future<bool> setString(String key, String value) async {
    _values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async => _values.remove(key) != null;
}

class _PresentationPrompts extends SessionPromptsController {
  @override
  SessionPromptsState build(String sessionSlug) => const SessionPromptsState(
    snapshot: SessionPromptsSchema(revision: 1, prompts: []),
  );
  void setSaving(bool value) => state = state.copyWith(mutating: value);
}

MockLocalParticipant _buildMockParticipant(String id) {
  final participant = MockLocalParticipant(id);
  when(participant.isMicrophoneEnabled).thenAnswer((_) => false);
  when(participant.isCameraEnabled).thenAnswer((_) => false);
  when(() => participant.getTrackPublicationBySource(any())).thenReturn(null);
  return participant;
}

SessionDetailSchema _createSessionEvent({
  required DateTime start,
  required int duration,
  String slug = 'test-session',
  bool ended = false,
}) {
  return SessionDetailSchema(
    slug: slug,
    title: 'Test session',
    space: MobileSpaceDetailSchema(
      slug: 'test-space',
      title: 'Test Space',
      imageLink: null,
      shortDescription: 'A test space.',
      content: '',
      author: PublicUserSchema(
        profileAvatarType: ProfileAvatarTypeEnum.td,
        dateCreated: DateTime(2024),
      ),
      category: null,
      subscribers: 0,
      recurring: null,
      price: 0,
      nextEvents: const [],
    ),
    content: '',
    seatsLeft: 10,
    duration: duration,
    start: start,
    attending: true,
    open: true,
    started: true,
    cancelled: false,
    joinable: true,
    ended: ended,
    rsvpUrl: '',
    joinUrl: null,
    subscribeUrl: '',
    calLink: '',
    subscribed: false,
    userTimezone: null,
    meetingProvider: MeetingProviderEnum.livekit,
  );
}

final _fallbackNow = DateTime(2024, 1, 1, 12);

DateTime _testNow(WidgetTester tester) => tester.binding.clock.now();

SessionDetailSchema _createSessionEventWithElapsed(
  DateTime now, {
  Duration elapsed = const Duration(minutes: 5),
  int duration = 10,
  String slug = 'test-session',
  bool ended = false,
}) {
  return _createSessionEvent(
    start: now.subtract(elapsed),
    duration: duration,
    slug: slug,
    ended: ended,
  );
}

Future<void> _pumpRoomScreen(
  WidgetTester tester, {
  required SessionDetailSchema event,
  required RoomConnectionState connectionState,
  required RoomStatus roomStatus,
}) async {
  final session = FakeSessionController();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        currentSessionProvider.overrideWith((ref) => session),
        currentSessionEventProvider.overrideWith((ref) => event),
        resolveCurrentScreenProvider.overrideWith((ref) => RoomScreen.loading),
        connectionStateProvider.overrideWith((ref) => connectionState),
        roomStatusProvider.overrideWith((ref) => roomStatus),
        getRecommendedSessionsProvider(limit: 1).overrideWith((ref) => []),
        disconnectionReasonProvider.overrideWith((ref) => null),
      ],
      child: MaterialApp(
        home: VideoSessionScreen(
          sessionSlug: 'test-session',
          loadingScreen: const SizedBox.shrink(),
          now: tester.binding.clock.now,
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _unmountRoomScreen(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Future<void> _pumpRoomScreenForResolvedScreen(
  WidgetTester tester, {
  required MockSessionController session,
  required SessionDetailSchema event,
  required RoomScreen screen,
  NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>? roomScreenProvider,
  RoomConnectionState connectionState = RoomConnectionState.connected,
  RoomStatus roomStatus = RoomStatus.active,
  NotifierProvider<_ConnectionStateOverrideNotifier, RoomConnectionState>?
  connectionProvider,
  NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>? statusProvider,
  DisconnectReason? disconnectReason,
  bool showAdmissionOrientation = false,
  bool admissionReady = false,
  bool isReturningParticipant = false,
  bool? sessionStartedAtAdmission,
  String? admissionPrompt,
  bool isCurrentUserKeeper = false,
  List<Object?> extraOverrides = const [],
}) async {
  final p1 = testParticipant('user-1');
  final p2 = testParticipant('user-2');
  final keeper = testParticipant('keeper-1');

  final sessionState = SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connected,
      state: RoomConnectionState.connected,
    ),
    participants: ParticipantsState(participants: [p1, p2, keeper]),

    turn: const SessionTurnState(
      roomState: RoomState(
        keeper: 'keeper-1',
        nextSpeaker: Omittable('user-2'),
        currentSpeaker: Omittable('user-1'),
        status: RoomStatus.active,
        turnState: TurnState.idle,
        sessionSlug: 'test-session',
        statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
        talkingOrder: [],
        version: 1,
        roundNumber: 1,
      ),
    ),
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          () => FakeAuthController(AuthState.unauthenticated()),
        ),
        currentSessionProvider.overrideWith((ref) => session),
        currentSessionStateProvider.overrideWithValue(sessionState),
        currentSessionEventProvider.overrideWith((ref) => event),
        resolveCurrentScreenProvider.overrideWith(
          (ref) => roomScreenProvider == null
              ? screen
              : ref.watch(roomScreenProvider),
        ),
        connectionStateProvider.overrideWith(
          (ref) => connectionProvider == null
              ? connectionState
              : ref.watch(connectionProvider),
        ),
        roomStatusProvider.overrideWith(
          (ref) =>
              statusProvider == null ? roomStatus : ref.watch(statusProvider),
        ),
        isCurrentUserKeeperProvider.overrideWith((ref) => isCurrentUserKeeper),
        currentSessionPromptProvider.overrideWith((ref) => admissionPrompt),
        sessionMessagesProvider.overrideWith((ref) => const []),
        lastSessionMessageProvider.overrideWith((ref) => null),
        userProfileProvider('user-1').overrideWith(
          (ref) => PublicUserSchema(
            profileAvatarType: ProfileAvatarTypeEnum.td,
            dateCreated: DateTime(2024),
          ),
        ),
        userProfileProvider('user-2').overrideWith(
          (ref) => PublicUserSchema(
            profileAvatarType: ProfileAvatarTypeEnum.td,
            dateCreated: DateTime(2024),
          ),
        ),
        userProfileProvider('keeper-1').overrideWith(
          (ref) => PublicUserSchema(
            profileAvatarType: ProfileAvatarTypeEnum.td,
            dateCreated: DateTime(2024),
          ),
        ),
        getRecommendedSessionsProvider(limit: 1).overrideWith((ref) => []),
        disconnectionReasonProvider.overrideWith((ref) => disconnectReason),
        ...extraOverrides.cast(),
      ],
      child: MaterialApp(
        home: SizedBox(
          height: 1920,
          width: 1080,
          child: VideoSessionScreen(
            sessionSlug: 'test-session',
            loadingScreen: const SizedBox(key: ValueKey('loading-screen')),
            showAdmissionOrientation: showAdmissionOrientation,
            admissionReady: admissionReady,
            isReturningParticipant: isReturningParticipant,
            sessionStartedAtAdmission: sessionStartedAtAdmission,
            now: tester.binding.clock.now,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _MutableRoomScreenHarness {
  const _MutableRoomScreenHarness({
    required this.container,
    required this.sessionProvider,
    required this.roomScreenProvider,
    required this.connectionStateProvider,
    required this.roomStatusProvider,
    required this.hasKeeperDisconnectedProvider,
  });

  final ProviderContainer container;
  final NotifierProvider<_SessionEventOverrideNotifier, SessionDetailSchema?>
  sessionProvider;
  final NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>
  roomScreenProvider;
  final NotifierProvider<_ConnectionStateOverrideNotifier, RoomConnectionState>
  connectionStateProvider;
  final NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>
  roomStatusProvider;
  final NotifierProvider<_KeeperDisconnectedOverrideNotifier, bool>
  hasKeeperDisconnectedProvider;
}

class _SessionEventOverrideNotifier extends Notifier<SessionDetailSchema?> {
  _SessionEventOverrideNotifier(this._initial);

  final SessionDetailSchema? _initial;

  @override
  SessionDetailSchema? build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(SessionDetailSchema? value) {
    state = value;
  }
}

class _ConnectionStateOverrideNotifier extends Notifier<RoomConnectionState> {
  _ConnectionStateOverrideNotifier(this._initial);

  final RoomConnectionState _initial;

  @override
  RoomConnectionState build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(RoomConnectionState value) {
    state = value;
  }
}

class _RoomScreenOverrideNotifier extends Notifier<RoomScreen> {
  _RoomScreenOverrideNotifier(this._initial);

  final RoomScreen _initial;

  @override
  RoomScreen build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(RoomScreen value) {
    state = value;
  }
}

class _RoomStatusOverrideNotifier extends Notifier<RoomStatus> {
  _RoomStatusOverrideNotifier(this._initial);

  final RoomStatus _initial;

  @override
  RoomStatus build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(RoomStatus value) {
    state = value;
  }
}

class _KeeperDisconnectedOverrideNotifier extends Notifier<bool> {
  _KeeperDisconnectedOverrideNotifier(this._initial);

  final bool _initial;

  @override
  bool build() => _initial;

  // ignore: use_setters_to_change_properties
  void set(bool value) {
    state = value;
  }
}

class _ReconnectingOverrideNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  // ignore: use_setters_to_change_properties
  void set(bool value) {
    state = value;
  }
}

class _TestSessionDeviceController extends SessionDeviceController {
  static SessionDeviceState initialState = const SessionDeviceState(
    selectedCameraDeviceId: null,
    selectedAudioOutputDeviceId: null,
    isSpeakerphoneEnabled: true,
    isMicrophoneEnabled: false,
    isCameraEnabled: false,
  );
  static _TestSessionDeviceController? lastInstance;

  @override
  SessionDeviceState build(SessionController session) {
    lastInstance = this;
    return initialState;
  }

  @override
  bool get audioRouteNotificationsEnabled => true;

  // ignore: use_setters_to_change_properties
  void emit(SessionDeviceState value) {
    state = value;
  }
}

class _TestSessionCuesService extends SessionCuesService {
  int sessionTransitionCueCount = 0;
  int totemReceivedCueCount = 0;

  @override
  Future<void> playSessionTransitionCue() async {
    sessionTransitionCueCount += 1;
  }

  @override
  Future<void> playTotemReceivedCue() async {
    totemReceivedCueCount += 1;
  }

  @override
  Future<void> pulseActionCompletion() async {}

  @override
  void dispose() {}
}

Future<_MutableRoomScreenHarness> _pumpRoomScreenWithMutableState(
  WidgetTester tester, {
  required SessionDetailSchema event,
  required RoomConnectionState connectionState,
  required RoomStatus roomStatus,
  bool hasKeeperDisconnected = false,
  bool mountSession = false,
  RoomScreen roomScreen = RoomScreen.loading,
  List<Object?> extraOverrides = const [],
  List<Object?>? nestedScopeOverrides,
  AsyncValueSetter<ProviderContainer>? beforeMount,
}) async {
  final session = FakeSessionController();
  final eventStateProvider =
      NotifierProvider<_SessionEventOverrideNotifier, SessionDetailSchema?>(
        () => _SessionEventOverrideNotifier(event),
      );
  final roomScreenStateProvider =
      NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
        () => _RoomScreenOverrideNotifier(roomScreen),
      );
  final connectionStateStateProvider =
      NotifierProvider<_ConnectionStateOverrideNotifier, RoomConnectionState>(
        () => _ConnectionStateOverrideNotifier(connectionState),
      );
  final roomStatusStateProvider =
      NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>(
        () => _RoomStatusOverrideNotifier(roomStatus),
      );
  final hasKeeperDisconnectedStateProvider =
      NotifierProvider<_KeeperDisconnectedOverrideNotifier, bool>(
        () => _KeeperDisconnectedOverrideNotifier(hasKeeperDisconnected),
      );

  final overrides = <Object?>[
    authControllerProvider.overrideWith(
      () => FakeAuthController(
        AuthState.authenticated(
          user: UserSchema(
            profileAvatarType: ProfileAvatarTypeEnum.im,
            circleCount: 0,
            email: 'test@totem.org',
            name: const Omittable('Test User'),
            slug: const Omittable('user-1'),
            dateCreated: DateTime(2024),
          ),
        ),
      ),
    ),
    currentSessionProvider.overrideWith((ref) => mountSession ? session : null),
    currentSessionEventProvider.overrideWith(
      (ref) => ref.watch(eventStateProvider),
    ),
    resolveCurrentScreenProvider.overrideWith(
      (ref) => ref.watch(roomScreenStateProvider),
    ),
    connectionStateProvider.overrideWith(
      (ref) => ref.watch(connectionStateStateProvider),
    ),
    roomStatusProvider.overrideWith(
      (ref) => ref.watch(roomStatusStateProvider),
    ),
    hasKeeperDisconnectedProvider.overrideWith(
      (ref) => ref.watch(hasKeeperDisconnectedStateProvider),
    ),
    disconnectionReasonProvider.overrideWith((ref) => null),
    if (mountSession)
      getRecommendedSessionsProvider(limit: 1).overrideWith((ref) => []),
    ...extraOverrides,
  ];
  final Widget sessionScreen = VideoSessionScreen(
    sessionSlug: 'test-session',
    loadingScreen: const SizedBox.shrink(),
    now: tester.binding.clock.now,
  );
  final child = MaterialApp(
    // The app joins inside a ProviderScope below the navigator's overlay.
    home: nestedScopeOverrides == null
        ? sessionScreen
        : ProviderScope(
            overrides: nestedScopeOverrides.cast(),
            child: sessionScreen,
          ),
  );

  late final ProviderContainer container;
  if (beforeMount case final beforeMount?) {
    container = ProviderContainer(overrides: overrides.cast());
    addTearDown(container.dispose);
    await beforeMount(container);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: child),
    );
  } else {
    await tester.pumpWidget(
      ProviderScope(overrides: overrides.cast(), child: child),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(VideoSessionScreen)),
      listen: false,
    );
  }
  await tester.pumpAndSettle();
  if (mountSession) {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  return _MutableRoomScreenHarness(
    container: container,
    sessionProvider: eventStateProvider,
    roomScreenProvider: roomScreenStateProvider,
    connectionStateProvider: connectionStateStateProvider,
    roomStatusProvider: roomStatusStateProvider,
    hasKeeperDisconnectedProvider: hasKeeperDisconnectedStateProvider,
  );
}

class _PageExitRecordingRouter extends FakeTotemRouter {
  VoidCallback? pageExitHandler;
  Future<bool> Function()? activeSessionNotificationHandler;
  int popOrHomeCalls = 0;

  @override
  void setPageExitHandler(VoidCallback? onExit) => pageExitHandler = onExit;

  @override
  void clearPageExitHandler(VoidCallback onExit) {
    if (pageExitHandler == onExit) pageExitHandler = null;
  }

  @override
  void setActiveSessionNotificationHandlerForSession(
    String sessionSlug,
    Future<bool> Function() handler,
  ) => activeSessionNotificationHandler = handler;

  @override
  void clearActiveSessionNotificationHandlerForSession(
    String sessionSlug,
    Future<bool> Function() handler,
  ) {
    if (activeSessionNotificationHandler == handler) {
      activeSessionNotificationHandler = null;
    }
  }

  @override
  void popOrHome([BuildContext? context]) => popOrHomeCalls++;
}

void main() {
  setUp(() {
    LeakTesting.settings = LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    );
  });

  // Every group shares these, so none depends on another running first.
  setUpAll(() {
    TotemRouter.instance = FakeTotemRouter();
    registerFallbackValue(TrackSource.camera);
    setupAppConfig();
  });

  group('VideoRoomScreen - screen rendering', () {
    late MockSessionController session;
    late MockSessionDeviceController devices;

    setUp(() {
      session = MockSessionController();
      devices = MockSessionDeviceController();
      final localParticipant = _buildMockParticipant('user-1');

      final room = FakeRoom(localParticipant);
      final transport = TestRoomTransport(room);
      addTearDown(transport.dispose);
      when(() => session.room).thenReturn(room);
      when(() => session.transport).thenReturn(transport);
      final chat = SessionChatService(
        sessionSlug: testSessionOptions.sessionSlug,
        transport: () => transport,
        keeperIdentity: () => session.state.roomState.keeper,
        isKeeper: session.isCurrentUserKeeper,
        isChatOpen: () => session.state.roomState.status != RoomStatus.ended,
      );
      addTearDown(chat.dispose);
      when(() => session.chat).thenReturn(chat);
      when(
        () => localParticipant.setCameraEnabled(false),
      ).thenAnswer((_) async => null);
      when(
        () => localParticipant.setMicrophoneEnabled(false),
      ).thenAnswer((_) async => null);
      when(() => session.devices).thenReturn(devices);
      when(() => session.options).thenReturn(testSessionOptions);
      when(() => devices.isCameraEnabled).thenReturn(false);
      when(() => devices.isMicrophoneEnabled).thenReturn(false);
      when(() => devices.isSpeakerphoneEnabled).thenReturn(false);
      when(() => devices.selectedCameraDeviceId).thenReturn(null);
      when(() => devices.selectedAudioOutputDeviceId).thenReturn(null);
      when(
        () => devices.turnOn(MediaKind.microphone),
      ).thenAnswer((_) async => const TurnedOn());
      when(() => devices.disableMicrophone()).thenAnswer((_) async {});
      when(
        () => devices.turnOn(MediaKind.camera),
      ).thenAnswer((_) async => const TurnedOn());
      when(() => devices.disableCamera()).thenAnswer((_) async {});
      when(() => session.isCurrentUserKeeper()).thenReturn(false);
      when(() => session.session).thenReturn(
        _createSessionEvent(
          start: _fallbackNow.subtract(const Duration(minutes: 5)),
          duration: 10,
        ),
      );
    });

    testWidgets(
      'notification leave confirmation cancels or awaits leave before navigation without stacking dialogs',
      (tester) async {
        final router = _PageExitRecordingRouter();
        TotemRouter.instance = router;
        addTearDown(() => TotemRouter.instance = FakeTotemRouter());
        final leaveCompleter = Completer<void>();
        var leaveCalls = 0;
        when(session.leave).thenAnswer((_) {
          leaveCalls++;
          return leaveCompleter.future;
        });

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.loading,
        );
        final requestLeave = router.activeSessionNotificationHandler!;

        final cancelledRequest = requestLeave();
        await tester.pumpAndSettle();
        expect(find.text('Leave session'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await cancelledRequest;
        check(leaveCalls).equals(0);
        check(router.popOrHomeCalls).equals(0);

        final confirmedRequest = requestLeave();
        await tester.pumpAndSettle();
        final duplicateRequest = requestLeave();
        await tester.pump();
        check(
          tester.widgetList(find.byType(ConfirmationDialog)),
        ).length.equals(1);
        await tester.tap(find.text('Leave session'));
        await tester.pump();
        check(leaveCalls).equals(1);
        check(router.popOrHomeCalls).equals(0);

        leaveCompleter.complete();
        await tester.pumpAndSettle();
        await confirmedRequest;
        await duplicateRequest;
        check(router.popOrHomeCalls).equals(0);
        await _unmountRoomScreen(tester);
      },
    );

    testWidgets(
      'approved notification leave completes after the room unmounts',
      (tester) async {
        final router = _PageExitRecordingRouter();
        TotemRouter.instance = router;
        addTearDown(() => TotemRouter.instance = FakeTotemRouter());
        final leaveCompleter = Completer<void>();
        when(session.leave).thenAnswer((_) => leaveCompleter.future);

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.loading,
        );
        final requestLeave = router.activeSessionNotificationHandler!;
        final leaveRequest = requestLeave();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Leave session'));
        await tester.pump();

        await _unmountRoomScreen(tester);
        leaveCompleter.complete();
        check(await leaveRequest).isTrue();
      },
    );

    testWidgets('leaves the session when the page unloads', (tester) async {
      final router = _PageExitRecordingRouter();
      TotemRouter.instance = router;
      addTearDown(() => TotemRouter.instance = FakeTotemRouter());
      when(session.leaveOnPageExit).thenReturn(null);

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.loading,
      );
      router.pageExitHandler?.call();
      verify(session.leaveOnPageExit).called(1);

      await _unmountRoomScreen(tester);
      check(router.pageExitHandler).isNull();
    });

    testWidgets("leaves a newer screen's page exit handler in place", (
      tester,
    ) async {
      final router = _PageExitRecordingRouter();
      TotemRouter.instance = router;
      addTearDown(() => TotemRouter.instance = FakeTotemRouter());

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.loading,
      );
      // A replacement screen registers its handler before this one disposes.
      void newerHandler() {}
      router.setPageExitHandler(newerHandler);

      await _unmountRoomScreen(tester);
      check(router.pageExitHandler).equals(newerHandler);
    });

    testWidgets(
      'keeps loading screen visible while recovering from join failure',
      (tester) async {
        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: event,
          screen: RoomScreen.loading,
          connectionState: RoomConnectionState.disconnected,
          roomStatus: RoomStatus.ended,
          disconnectReason: DisconnectReason.joinFailure,
        );

        check(
          tester.widgetList(find.byKey(const ValueKey('loading-screen'))),
        ).length.equals(1);
        check(
          tester.widgetList(find.byType(SessionDisconnectedScreen)),
        ).length.equals(0);
      },
    );

    testWidgets(
      'retrying a connection error waits for joining before returning to the room',
      (tester) async {
        final response = Completer<SessionJoinResult>();
        final screenProvider =
            NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
              () => _RoomScreenOverrideNotifier(RoomScreen.error),
            );
        late ProviderContainer container;
        var joinCalls = 0;
        when(() => session.rejoin()).thenAnswer((_) async {
          joinCalls++;
          final result = await response.future;
          if (result == SessionJoinResult.success) {
            container.read(screenProvider.notifier).set(RoomScreen.listening);
          }
        });
        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.error,
          roomScreenProvider: screenProvider,
        );
        container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        await tester.tap(find.text('Try Joining Again'));
        await tester.pump();
        check(joinCalls).equals(1);
        check(container.read(screenProvider)).equals(RoomScreen.error);
        // The retry action is unavailable until the active attempt completes.
        check(find.text('Try Joining Again').evaluate()).isEmpty();
        response.complete(SessionJoinResult.success);
        await tester.pumpAndSettle();
        check(find.text('Try Joining Again').evaluate()).isEmpty();
        check(
          find.bySemanticsLabel('Chat').hitTestable().evaluate(),
        ).length.equals(1);
        check(container.read(screenProvider)).equals(RoomScreen.listening);
        await _unmountRoomScreen(tester);
      },
    );

    testWidgets('closes session sheets stacked above chat on disconnect', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );
      final screenProvider =
          NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
            () => _RoomScreenOverrideNotifier(RoomScreen.listening),
          );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
        roomScreenProvider: screenProvider,
      );

      final chatContext = tester.element(find.byType(ListeningTurnScreen));
      unawaited(showSessionChat(chatContext));
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);

      showModalBottomSheet<void>(
        context: chatContext,
        useRootNavigator: false,
        builder: (_) => const Text('Keeper profile'),
      );
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Keeper profile'))).length.equals(1);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container.read(screenProvider.notifier).set(RoomScreen.disconnected);
      await tester.pumpAndSettle();

      check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      check(tester.widgetList(find.text('Keeper profile'))).isEmpty();
      check(
        tester.widgetList(find.byType(SessionDisconnectedScreen)),
      ).length.equals(1);
      await tester.pump(const Duration(milliseconds: 2750));

      await _unmountRoomScreen(tester);
    });

    testWidgets('clears admission panel state when the user is disconnected', (
      tester,
    ) async {
      final screenProvider =
          NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
            () => _RoomScreenOverrideNotifier(RoomScreen.listening),
          );
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        roomScreenProvider: screenProvider,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.admission);
      container.read(screenProvider.notifier).set(RoomScreen.disconnected);
      await tester.pump();

      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(container.read(sessionPromptsSelectedProvider)).isFalse();
      check(container.read(sessionAdmissionSelectedProvider)).isFalse();
    });

    testWidgets('explains a dropped connection when LiveKit gives up online', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.disconnected,
        connectionState: RoomConnectionState.disconnected,
        disconnectReason: DisconnectReason.reconnectAttemptsExceeded,
      );

      check(
        tester.widgetList(find.byType(SessionErrorScreen)),
      ).length.equals(1);
      check(
        tester.widgetList(find.byType(SessionDisconnectedScreen)),
      ).length.equals(0);
      // The device is online; only the video server was unreachable.
      check(tester.widgetList(find.text("You're Offline"))).isEmpty();
      check(tester.widgetList(find.text('Connection Lost'))).length.equals(1);
      check(tester.widgetList(find.text('Try Joining Again'))).length.equals(1);
    });

    testWidgets('explains a rejoin the video server never answered', (
      tester,
    ) async {
      // On web, LiveKit's validate request fails like this when the video
      // server can't be reached.
      final error = RoomTransportError(
        SessionTransportFailure(
          SessionTransportFailureKind.unexpected,
          'Failed to fetch',
          cause: ClientException('Failed to fetch'),
          stackTrace: StackTrace.empty,
        ),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.error,
        connectionState: RoomConnectionState.error,
        extraOverrides: [
          sessionErrorProvider.overrideWith((ref) => error),
          isOfflineProvider.overrideWith((ref) => Stream.value(false)),
        ],
      );

      check(
        tester.widgetList(find.byType(SessionDisconnectedScreen)),
      ).isEmpty();
      check(
        tester.widgetList(
          find.text(SessionErrorCategory.serverUnreachable.title),
        ),
      ).length.equals(1);
      check(tester.widgetList(find.text('Try Joining Again'))).length.equals(1);
    });

    void testOnlineDisconnectReason(DisconnectReason reason) {
      testWidgets('offers a rejoin instead of "Session Ended" after a $reason '
          'disconnect while online', (tester) async {
        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: event,
          screen: RoomScreen.disconnected,
          connectionState: RoomConnectionState.disconnected,
          disconnectReason: reason,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => Stream.value(false)),
          ],
        );

        check(
          tester.widgetList(find.byType(SessionDisconnectedScreen)),
        ).length.equals(0);
        check(tester.widgetList(find.text('Session Ended'))).isEmpty();
        // A closed connection alone doesn't prove the device is offline.
        check(tester.widgetList(find.text("You're Offline"))).isEmpty();
        check(
          tester.widgetList(
            find.text(SessionErrorCategory.connectionLost.title),
          ),
        ).length.equals(1);
        check(
          tester.widgetList(find.text('Try Joining Again')),
        ).length.equals(1);
        await tester.pump(const Duration(seconds: 3));
        await _unmountRoomScreen(tester);
      });
    }

    testOnlineDisconnectReason(DisconnectReason.disconnected);
    testOnlineDisconnectReason(DisconnectReason.mediaFailure);
    testOnlineDisconnectReason(DisconnectReason.signalClose);
    testOnlineDisconnectReason(DisconnectReason.stateMismatch);
    testOnlineDisconnectReason(DisconnectReason.unknown);
    testOnlineDisconnectReason(DisconnectReason.serverShutdown);

    void testEndedDisconnectReason(DisconnectReason reason, bool offline) {
      testWidgets('preserves $reason messaging while device is '
          '${offline ? 'offline' : 'online'}', (tester) async {
        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: event,
          screen: RoomScreen.disconnected,
          connectionState: RoomConnectionState.disconnected,
          disconnectReason: reason,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => Stream.value(offline)),
          ],
        );

        check(
          tester.widgetList(find.byType(SessionDisconnectedScreen)),
        ).length.equals(1);
        check(
          tester.widgetList(find.byType(SessionErrorScreen)),
        ).length.equals(0);
        await tester.pump(const Duration(seconds: 3));
        await _unmountRoomScreen(tester);
      });
    }

    testEndedDisconnectReason(DisconnectReason.clientInitiated, true);
    testEndedDisconnectReason(DisconnectReason.clientInitiated, false);
    testEndedDisconnectReason(DisconnectReason.duplicateIdentity, true);
    testEndedDisconnectReason(DisconnectReason.duplicateIdentity, false);
    testEndedDisconnectReason(DisconnectReason.participantRemoved, true);
    testEndedDisconnectReason(DisconnectReason.participantRemoved, false);
    testEndedDisconnectReason(DisconnectReason.roomDeleted, true);
    testEndedDisconnectReason(DisconnectReason.roomDeleted, false);
    testEndedDisconnectReason(DisconnectReason.roomClosed, true);
    testEndedDisconnectReason(DisconnectReason.roomClosed, false);

    testWidgets('mounting a room preserves its entry presentation state', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      // Mounting the host must preserve presentation intent for this entry.
      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        beforeMount: (container) async {
          container
              .read(sessionPresentationProvider.notifier)
              .openPanel(SessionPanel.admission);
          container.read(sessionChatThreadTargetProvider.notifier).target =
              'keeper-1';
        },
      );

      check(
        harness.container.read(sessionPresentationProvider).panel,
      ).equals(SessionPanel.admission);
      check(
        harness.container.read(sessionChatThreadTargetProvider),
      ).equals('keeper-1');
    });

    void testPanelClosesOnResize(SessionPanel panel) {
      testWidgets(
        '$panel closes on layout changes in both directions without losing unread state',
        (tester) async {
          tester.view.physicalSize = const Size(400, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await _pumpRoomScreenForResolvedScreen(
            tester,
            session: session,
            event: _createSessionEventWithElapsed(_testNow(tester)),
            screen: RoomScreen.listening,
            isCurrentUserKeeper: true,
            extraOverrides: [
              sessionPromptsControllerProvider(
                'test-session',
              ).overrideWith(_PresentationPrompts.new),
              sessionAdmissionPreferencesProvider.overrideWith(
                (ref) async => _MemoryAdmissionPreferences(),
              ),
            ],
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(VideoSessionScreen)),
            listen: false,
          );
          final controller = container.read(
            sessionPresentationProvider.notifier,
          );
          container
              .read(sessionChatUnreadThreadsProvider.notifier)
              .markUnread('guest');
          container.read(sessionChatThreadTargetProvider.notifier).target =
              'keeper-1';
          controller.openPanel(panel);
          await tester.pumpAndSettle();
          final finder = switch (panel) {
            SessionPanel.chat => find.byType(SessionChatPanel),
            SessionPanel.prompts => find.byType(SessionPromptsModal),
            SessionPanel.reorder => find.byType(ParticipantReorderWidget),
            SessionPanel.banned => find.byType(BannedParticipantsPanel),
            SessionPanel.declined => find.byType(DeclinedParticipantsPanel),
            _ => find.byType(SessionAdmissionPanel),
          };
          check(finder.evaluate()).length.equals(1);
          if (panel == SessionPanel.prompts) {
            final prompts =
                (container.read(
                        sessionPromptsControllerProvider(
                          'test-session',
                        ).notifier,
                      )
                      as _PresentationPrompts)
                  ..setSaving(true);
            await tester.pump();
            controller.closePanel();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 320));
            check(finder.evaluate()).length.equals(1);
            prompts.setSaving(false);
            await tester.pumpAndSettle();
            check(finder.evaluate()).isEmpty();
            controller.openPanel(panel);
            await tester.pumpAndSettle();
          }
          Future<void> resizeAndCheck(Size size, {required bool reopen}) async {
            if (panel == SessionPanel.prompts) {
              await tester.tap(find.text('Add Prompt'));
              await tester.pumpAndSettle();
              await tester.enterText(
                find.byType(TextFormField),
                'A draft across resizing',
              );
            }
            tester.view.physicalSize = size;
            await tester.pumpAndSettle();
            check(finder.evaluate()).isEmpty();
            check(find.text('A draft across resizing').evaluate()).isEmpty();
            check(
              container.read(sessionPresentationProvider).panel,
            ).equals(SessionPanel.none);
            if (reopen) {
              controller.openPanel(panel);
              await tester.pumpAndSettle();
              check(finder.evaluate()).length.equals(1);
            }
            check(
              container.read(sessionChatUnreadThreadsProvider),
            ).contains('guest');
            check(
              container.read(sessionChatThreadTargetProvider),
            ).equals('keeper-1');
          }

          await resizeAndCheck(const Size(1600, 1200), reopen: true);
          await resizeAndCheck(const Size(400, 900), reopen: false);
          // A later resize cannot reopen an already dismissed panel.
          tester.view.physicalSize = const Size(1600, 1200);
          await tester.pumpAndSettle();
          check(finder.evaluate()).isEmpty();
          check(
            container.read(sessionPresentationProvider).panel,
          ).equals(SessionPanel.none);
          controller.closePanel();
          await tester.pumpAndSettle();
          check(finder.evaluate()).isEmpty();
          await _unmountRoomScreen(tester);
        },
      );
    }

    testPanelClosesOnResize(SessionPanel.chat);
    testPanelClosesOnResize(SessionPanel.prompts);
    testPanelClosesOnResize(SessionPanel.admission);
    testPanelClosesOnResize(SessionPanel.reorder);
    testPanelClosesOnResize(SessionPanel.banned);
    testPanelClosesOnResize(SessionPanel.declined);

    void testKeeperOnlyPanelsClosedAtSize(Size size) {
      testWidgets(
        'keeper-only panels stay closed for a participant at ${size.width.toInt()} wide',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await _pumpRoomScreenForResolvedScreen(
            tester,
            session: session,
            event: _createSessionEventWithElapsed(_testNow(tester)),
            screen: RoomScreen.listening,
            extraOverrides: [
              sessionAdmissionPreferencesProvider.overrideWith(
                (ref) async => _MemoryAdmissionPreferences(),
              ),
            ],
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(VideoSessionScreen)),
            listen: false,
          );
          Future<void> expectClosed(SessionPanel panel, Finder finder) async {
            container
                .read(sessionPresentationProvider.notifier)
                .openPanel(panel);
            await tester.pumpAndSettle();
            check(finder.evaluate()).isEmpty();
            check(
              container.read(sessionPresentationProvider).panel,
            ).equals(SessionPanel.none);
          }

          await expectClosed(
            SessionPanel.reorder,
            find.byType(ParticipantReorderWidget),
          );
          await expectClosed(
            SessionPanel.banned,
            find.byType(BannedParticipantsPanel),
          );
          await expectClosed(
            SessionPanel.declined,
            find.byType(DeclinedParticipantsPanel),
          );
          await _unmountRoomScreen(tester);
        },
      );
    }

    testKeeperOnlyPanelsClosedAtSize(const Size(400, 900));
    testKeeperOnlyPanelsClosedAtSize(const Size(900, 900));
    testKeeperOnlyPanelsClosedAtSize(const Size(1600, 1200));

    void testPopupResize({required bool increasing}) {
      testWidgets(
        '${increasing ? 'widening' : 'shrinking'} closes session popups and preserves app dialogs',
        (tester) async {
          tester.view.physicalSize = increasing
              ? const Size(400, 900)
              : const Size(1600, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await _pumpRoomScreenForResolvedScreen(
            tester,
            session: session,
            event: _createSessionEventWithElapsed(_testNow(tester)),
            screen: RoomScreen.listening,
          );
          final popupContext = tester.element(
            find.byType(SessionActionBar).first,
          );
          showDialog<void>(
            context: popupContext,
            useRootNavigator: false,
            builder: (_) => const AlertDialog(title: Text('Session popup')),
          );
          await tester.pumpAndSettle();
          showDialog<void>(
            context: popupContext,
            useRootNavigator: true,
            builder: (dialogContext) => AlertDialog(
              title: const Text('App popup'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Acknowledge resize'),
                ),
              ],
            ),
          );
          await tester.pumpAndSettle();
          tester.view.physicalSize = increasing
              ? const Size(1600, 1200)
              : const Size(400, 900);
          await tester.pumpAndSettle();
          check(find.text('Session popup').evaluate()).isEmpty();
          check(find.text('App popup').evaluate()).isNotEmpty();
          await tester.tap(find.text('Acknowledge resize'));
          await tester.pumpAndSettle();
          await _unmountRoomScreen(tester);
        },
      );
    }

    testPopupResize(increasing: true);
    testPopupResize(increasing: false);

    testWidgets('docks the chat sidebar on a wide viewport when open', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );

      check(find.byType(SessionChatPanel).evaluate()).isEmpty();

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pumpAndSettle();

      final panel = find.byType(SessionChatPanel);
      check(panel.evaluate()).length.equals(1);
      check(
        tester
            .getRect(panel)
            .overlaps(tester.getRect(find.byType(SessionActionBar))),
      ).isFalse();
      // Keep this room-host test focused on docking and intent-to-route
      // synchronization. The phone workflow exercises the close control.
      container.read(sessionPresentationProvider.notifier).closePanel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      check(panel.evaluate()).isEmpty();
      check(
        container.read(sessionPresentationProvider).panel,
      ).equals(SessionPanel.none);
      await _unmountRoomScreen(tester);
    });

    testWidgets('reentering a room after unmounting an open chat is safe', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
      );
      final scope = tester.widget<ProviderScope>(
        find.byType(ProviderScope).first,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pump();
      await tester.pump();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: scope.overrides,
          child: const SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: scope.overrides,
          child: MaterialApp(
            home: VideoSessionScreen(
              sessionSlug: 'another-session',
              loadingScreen: const SizedBox.shrink(),
              now: tester.binding.clock.now,
            ),
          ),
        ),
      );
      await tester.pump();
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pumpAndSettle();

      check(container.read(sessionChatSelectedProvider)).isTrue();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);
      check(tester.takeException()).isNull();
      await _unmountRoomScreen(tester);
    });

    testWidgets('dismissing the phone sheet clears the open flag', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);

      // Close via the panel close control (pops the overlay host).
      await tester.tap(find.byTooltip('Close chat'));
      await tester.pumpAndSettle();

      check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      check(container.read(sessionChatSelectedProvider)).isFalse();
    });

    Future<ProviderContainer> pumpDockedChat(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.listening,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);
      return container;
    }

    testWidgets('floats the docked chat over the full-width room', (
      tester,
    ) async {
      await pumpDockedChat(tester);

      final chat = tester.getRect(find.byType(SessionChatPanel));
      check(chat.width).equals(sessionSidePanelWidth);
      check(chat.right).equals(1600 - sessionSidePanelInset);
      check(chat.top).equals(sessionSidePanelInset);
      check(chat.bottom).equals(1200 - sessionSidePanelInset);
      // The room keeps the whole width under the card.
      check(tester.getSize(find.byType(VideoSessionScreen)).width).equals(1600);
    });

    testWidgets('room dialogs draw over the docked chat and block it', (
      tester,
    ) async {
      await pumpDockedChat(tester);
      check(
        find.byType(SessionChatPanel).hitTestable().evaluate(),
      ).isNotEmpty();

      showDialog<void>(
        context: tester.element(find.byType(SessionChatPanel)),
        useRootNavigator: false,
        builder: (_) => const AlertDialog(content: Text('room dialog')),
      );
      await tester.pumpAndSettle();

      check(find.text('room dialog').evaluate()).length.equals(1);
      // The dialog's barrier sits over the card.
      check(find.byType(SessionChatPanel).hitTestable().evaluate()).isEmpty();
    });

    testWidgets('back closes the docked chat before offering to leave', (
      tester,
    ) async {
      final container = await pumpDockedChat(tester);

      final roomNavigator = tester.state<NavigatorState>(
        find
            .ancestor(
              of: find.byType(SessionChatPanel),
              matching: find.byType(Navigator),
            )
            .first,
      );
      await roomNavigator.maybePop();
      await tester.pumpAndSettle();

      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      check(find.byType(AlertDialog).evaluate()).isEmpty();
    });

    testWidgets('Escape closes the docked chat', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final container = await pumpDockedChat(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        check(container.read(sessionChatSelectedProvider)).isFalse();
        check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Escape closes a root dialog before the docked chat', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final container = await pumpDockedChat(tester);
        final dialog = showDialog<void>(
          context: tester.element(find.byType(SessionChatPanel)),
          builder: (_) => const AlertDialog(content: Text('root dialog')),
        );
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await dialog;

        check(find.text('root dialog').evaluate()).isEmpty();
        check(container.read(sessionChatSelectedProvider)).isTrue();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('keyboard C toggles the open flag on a wide viewport', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: event,
          screen: RoomScreen.listening,
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();
        check(container.read(sessionChatSelectedProvider)).isTrue();
        check(
          tester.widgetList(find.byType(SessionChatPanel)),
        ).length.equals(1);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();
        check(container.read(sessionChatSelectedProvider)).isFalse();
        check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('keyboard C opens and closes the phone sheet', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        tester.view.physicalSize = const Size(600, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: event,
          screen: RoomScreen.listening,
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();
        check(container.read(sessionChatSelectedProvider)).isTrue();
        check(
          tester.widgetList(find.byType(SessionChatPanel)),
        ).length.equals(1);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();
        check(container.read(sessionChatSelectedProvider)).isFalse();
        check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('disconnect clears an open flag-driven phone sheet', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );
      final screenProvider =
          NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
            () => _RoomScreenOverrideNotifier(RoomScreen.listening),
          );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
        roomScreenProvider: screenProvider,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(SessionChatPanel))).length.equals(1);

      final chatContext = tester.element(find.byType(SessionChatPanel));
      showDialog<void>(
        context: chatContext,
        useRootNavigator: false,
        builder: (_) => const AlertDialog(title: Text('Pending confirmation')),
      );
      await tester.pumpAndSettle();
      check(find.text('Pending confirmation').evaluate()).isNotEmpty();
      showDialog<void>(
        context: chatContext,
        useRootNavigator: true,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Application notification'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Acknowledge'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      container.read(screenProvider.notifier).set(RoomScreen.disconnected);
      await tester.pumpAndSettle();

      check(find.text('Pending confirmation').evaluate()).isEmpty();
      check(find.text('Application notification').evaluate()).isNotEmpty();
      await tester.tap(find.text('Acknowledge'));
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(SessionChatPanel))).isEmpty();
      check(container.read(sessionChatSelectedProvider)).isFalse();
    });

    testWidgets(
      'docks the admission panel beside the room on a wide viewport',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.listening,
          isCurrentUserKeeper: true,
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        container
            .read(sessionPresentationProvider.notifier)
            .openPanel(SessionPanel.admission);
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.byType(SessionAdmissionPanel)),
        ).length.equals(1);
        check(
          tester
              .getRect(find.byType(SessionAdmissionPanel))
              .overlaps(tester.getRect(find.byType(SessionActionBar))),
        ).isFalse();
        container.read(sessionPresentationProvider.notifier).closePanel();
        await tester.pumpAndSettle();
        check(find.byType(SessionAdmissionPanel).evaluate()).isEmpty();
        check(
          container.read(sessionPresentationProvider).panel,
        ).equals(SessionPanel.none);
        await _unmountRoomScreen(tester);
      },
    );

    testWidgets(
      'orients a late arrival once connected and lets them enter the room',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final screenProvider =
            NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
              () => _RoomScreenOverrideNotifier(RoomScreen.loading),
            );
        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.loading,
          roomScreenProvider: screenProvider,
          showAdmissionOrientation: true,
          admissionReady: true,
          admissionPrompt: 'What brought you here?',
        );

        check(
          tester.widgetList(
            find.text('Current prompt: What brought you here?'),
          ),
        ).isEmpty();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        container.read(screenProvider.notifier).set(RoomScreen.listening);
        await tester.pump();
        check(
          container
              .read(admittedSessionParticipantIdentitiesProvider)
              .contains('user-1'),
        ).isFalse();
        check(
          tester.widgetList(
            find.text('Current prompt: What brought you here?'),
          ),
        ).length.equals(1);
        await tester.tap(find.text('Got it'));
        await tester.pump();

        check(
          tester.widgetList(
            find.text('Current prompt: What brought you here?'),
          ),
        ).isEmpty();
        check(
          tester.widgetList(find.byType(ListeningTurnScreen)),
        ).length.equals(1);
        await _unmountRoomScreen(tester);
        PaintingBinding.instance.imageCache.clearLiveImages();
        PaintingBinding.instance.imageCache.clear();
      },
    );

    testWidgets('returning participant skips orientation after admission', (
      tester,
    ) async {
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        showAdmissionOrientation: true,
        admissionReady: true,
        isReturningParticipant: true,
      );

      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
      check(
        tester.widgetList(find.byType(ListeningTurnScreen)),
      ).length.equals(1);
    });

    testWidgets(
      'joining before the session starts does not show orientation later',
      (tester) async {
        final statusProvider =
            NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>(
              () => _RoomStatusOverrideNotifier(RoomStatus.waitingRoom),
            );
        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.listening,
          statusProvider: statusProvider,
          showAdmissionOrientation: true,
          admissionReady: true,
        );
        check(
          tester.widgetList(find.byType(SessionOrientationNotice)),
        ).isEmpty();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        container.read(statusProvider.notifier).set(RoomStatus.active);
        await tester.pump();
        check(
          tester.widgetList(find.byType(SessionOrientationNotice)),
        ).isEmpty();
      },
    );

    testWidgets(
      'joining before start while loading does not show orientation',
      (tester) async {
        addTearDown(() {
          PaintingBinding.instance.imageCache.clearLiveImages();
          PaintingBinding.instance.imageCache.clear();
        });
        final statusProvider =
            NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>(
              () => _RoomStatusOverrideNotifier(RoomStatus.waitingRoom),
            );
        final screenProvider =
            NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
              () => _RoomScreenOverrideNotifier(RoomScreen.loading),
            );
        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.loading,
          roomScreenProvider: screenProvider,
          statusProvider: statusProvider,
          showAdmissionOrientation: true,
          admissionReady: true,
        );
        check(
          tester.widgetList(find.byType(SessionOrientationNotice)),
        ).isEmpty();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        container.read(statusProvider.notifier).set(RoomStatus.active);
        container.read(screenProvider.notifier).set(RoomScreen.listening);
        await tester.pump();
        check(
          tester.widgetList(find.byType(SessionOrientationNotice)),
        ).isEmpty();
      },
    );

    testWidgets('admission before start stays ineligible across tab resume', (
      tester,
    ) async {
      addTearDown(() {
        if (tester.binding.lifecycleState == AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        if (tester.binding.lifecycleState == AppLifecycleState.inactive) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
        PaintingBinding.instance.imageCache.clearLiveImages();
        PaintingBinding.instance.imageCache.clear();
      });
      final statusProvider =
          NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>(
            () => _RoomStatusOverrideNotifier(RoomStatus.active),
          );
      final screenProvider =
          NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
            () => _RoomScreenOverrideNotifier(RoomScreen.loading),
          );
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.loading,
        roomScreenProvider: screenProvider,
        statusProvider: statusProvider,
        showAdmissionOrientation: true,
        admissionReady: true,
        sessionStartedAtAdmission: false,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container.read(statusProvider.notifier).set(RoomStatus.active);
      container.read(screenProvider.notifier).set(RoomScreen.listening);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      check(
        container.read(connectionStateProvider),
      ).equals(RoomConnectionState.connected);
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
    });

    testWidgets('returning participant sees no orientation on tab resume', (
      tester,
    ) async {
      addTearDown(() {
        if (tester.binding.lifecycleState == AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        if (tester.binding.lifecycleState == AppLifecycleState.inactive) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
        PaintingBinding.instance.imageCache.clearLiveImages();
        PaintingBinding.instance.imageCache.clear();
      });
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        showAdmissionOrientation: true,
        admissionReady: true,
        isReturningParticipant: true,
        sessionStartedAtAdmission: true,
      );
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      check(
        container.read(connectionStateProvider),
      ).equals(RoomConnectionState.connected);
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
    });

    testWidgets('late admission survives initial waiting room fallback', (
      tester,
    ) async {
      addTearDown(() {
        PaintingBinding.instance.imageCache.clearLiveImages();
        PaintingBinding.instance.imageCache.clear();
      });
      final statusProvider =
          NotifierProvider<_RoomStatusOverrideNotifier, RoomStatus>(
            () => _RoomStatusOverrideNotifier(RoomStatus.waitingRoom),
          );
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        statusProvider: statusProvider,
        showAdmissionOrientation: true,
        admissionReady: true,
        sessionStartedAtAdmission: true,
      );
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container.read(statusProvider.notifier).set(RoomStatus.active);
      await tester.pump();
      check(
        tester.widgetList(find.byType(SessionOrientationNotice)),
      ).length.equals(1);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
    });

    testWidgets('orientation does not reappear after reconnecting', (
      tester,
    ) async {
      final connectionProvider =
          NotifierProvider<
            _ConnectionStateOverrideNotifier,
            RoomConnectionState
          >(
            () =>
                _ConnectionStateOverrideNotifier(RoomConnectionState.connected),
          );
      final screenProvider =
          NotifierProvider<_RoomScreenOverrideNotifier, RoomScreen>(
            () => _RoomScreenOverrideNotifier(RoomScreen.listening),
          );
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        roomScreenProvider: screenProvider,
        connectionProvider: connectionProvider,
        showAdmissionOrientation: true,
        admissionReady: true,
      );
      check(
        tester.widgetList(find.byType(SessionOrientationNotice)),
      ).length.equals(1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VideoSessionScreen)),
        listen: false,
      );
      container
          .read(connectionProvider.notifier)
          .set(RoomConnectionState.disconnected);
      container.read(screenProvider.notifier).set(RoomScreen.disconnected);
      await tester.pump();
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
      container
          .read(connectionProvider.notifier)
          .set(RoomConnectionState.connected);
      container.read(screenProvider.notifier).set(RoomScreen.listening);
      await tester.pump();
      check(tester.widgetList(find.byType(SessionOrientationNotice))).isEmpty();
      check(
        tester.widgetList(find.byType(ListeningTurnScreen)),
      ).length.equals(1);
    });

    testWidgets('mobile orientation leaves session controls uncovered', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        showAdmissionOrientation: true,
        admissionReady: true,
        admissionPrompt: 'What brought you here?',
      );

      final prompt = find.text('Current prompt: What brought you here?');
      final notice = find.byType(SessionOrientationNotice);
      final card = find.ancestor(of: notice, matching: find.byType(Card)).first;
      final controls = find.byType(SessionActionBar);
      check(tester.widgetList(prompt)).length.equals(1);
      check(tester.widgetList(find.text('Got it'))).length.equals(1);
      check(tester.getRect(card).overlaps(tester.getRect(controls))).isFalse();
      check(
        tester.getRect(notice).overlaps(tester.getRect(controls)),
      ).isFalse();

      await tester.tap(find.text('Got it'));
      await tester.pump();
      check(tester.widgetList(prompt)).isEmpty();
      await _unmountRoomScreen(tester);
    });

    testWidgets(
      'mobile orientation scrolls a long prompt and can be dismissed',
      (tester) async {
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final prompt = List.filled(
          40,
          'What brought you here today?',
        ).join(' ');

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.listening,
          showAdmissionOrientation: true,
          admissionReady: true,
          admissionPrompt: prompt,
        );

        final notice = find.byType(SessionOrientationNotice);
        check(
          tester.widgetList(find.text('Current prompt: $prompt')),
        ).length.equals(1);
        check(find.text('Got it').hitTestable().evaluate()).length.equals(1);
        final scrollable = find.descendant(
          of: notice,
          matching: find.byType(Scrollable),
        );
        await tester.drag(scrollable, const Offset(0, -300));
        await tester.pump();
        check(
          tester.state<ScrollableState>(scrollable).position.pixels > 0,
        ).isTrue();
        await tester.tap(find.text('Got it'));
        await tester.pump();
        check(tester.widgetList(notice)).isEmpty();
        await _unmountRoomScreen(tester);
      },
    );

    testWidgets(
      'does not expose the room before admission activation finishes',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.listening,
          showAdmissionOrientation: true,
          isReturningParticipant: true,
          admissionPrompt: 'What brought you here?',
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(VideoSessionScreen)),
          listen: false,
        );
        container
            .read(admittedSessionParticipantIdentitiesProvider.notifier)
            .update(['user-1']);
        await tester.pump();
        check(
          tester.widgetList(find.byKey(const ValueKey('loading-screen'))),
        ).length.equals(1);
        check(tester.widgetList(find.byType(ListeningTurnScreen))).isEmpty();
        await _unmountRoomScreen(tester);
      },
    );

    testWidgets(
      'disables session shortcuts while a dialog is open on the room navigator',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          var microphoneTurnOnCount = 0;
          when(() => devices.turnOn(MediaKind.microphone)).thenAnswer((
            _,
          ) async {
            microphoneTurnOnCount += 1;
            return const TurnedOn();
          });

          final event = _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 5),
          );

          await _pumpRoomScreenForResolvedScreen(
            tester,
            session: session,
            event: event,
            screen: RoomScreen.listening,
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();
          check(microphoneTurnOnCount).equals(1);

          final context = tester.element(find.byType(ListeningTurnScreen));

          showDialog<void>(
            context: context,
            useRootNavigator: false,
            builder: (context) => const AlertDialog(
              title: Text('Dialog'),
              content: Text('Session shortcut blocker'),
            ),
          );
          await tester.pumpAndSettle();

          check(tester.widgetList(find.text('Dialog'))).length.equals(1);

          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();

          check(microphoneTurnOnCount).equals(1);
          Navigator.of(
            tester.element(find.text('Session shortcut blocker')),
          ).pop();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();
          check(microphoneTurnOnCount).equals(2);
          await _unmountRoomScreen(tester);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });

  group('VideoRoomScreen - 5 minute warning', () {
    testWidgets('shows the warning notification when 5 minutes remain', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 5)),
        duration: 10,
      );

      await _pumpRoomScreen(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
      );

      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(1);
      check(
        tester.widgetList(
          find.text('Thanks for your participation in this session today'),
        ),
      ).length.equals(1);
    });

    testWidgets('does not show the warning when room is not active', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 5)),
        duration: 10,
      );

      await _pumpRoomScreen(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.waitingRoom,
      );

      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);
      check(
        tester.widgetList(
          find.text('Thanks for your participation in this session today'),
        ),
      ).length.equals(0);
    });

    testWidgets(
      'does not re-show warning after room rebuilds for same session slug',
      (tester) async {
        final now = _testNow(tester);
        final event = _createSessionEvent(
          slug: 'stable-session',
          start: now.subtract(const Duration(minutes: 9)),
          duration: 10,
        );

        final harness = await _pumpRoomScreenWithMutableState(
          tester,
          event: event,
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: RoomScreen.loading,
        );

        await tester.pump(const Duration(seconds: 1));
        check(
          tester.widgetList(find.text('Time Remaining 5 min')),
        ).length.equals(1);

        await tester.pump(const Duration(seconds: 8));
        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.text('Time Remaining 5 min')),
        ).length.equals(0);

        harness.container
            .read(harness.roomStatusProvider.notifier)
            .set(RoomStatus.waitingRoom);
        await tester.pump();
        harness.container
            .read(harness.roomStatusProvider.notifier)
            .set(RoomStatus.active);
        await tester.pump(const Duration(seconds: 2));

        check(
          tester.widgetList(find.text('Time Remaining 5 min')),
        ).length.equals(0);
      },
    );

    testWidgets('schedules warning and shows it only after threshold', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 2)),
        duration: 10,
      );

      await _pumpRoomScreen(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
      );

      await tester.pump(const Duration(minutes: 2, seconds: 50));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);

      await tester.pump(const Duration(seconds: 15));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(1);
    });

    testWidgets('shows warning immediately when threshold already passed', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 9)),
        duration: 10,
      );

      await _pumpRoomScreen(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
      );

      await tester.pump(const Duration(seconds: 1));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(1);
    });

    testWidgets('does not show warning when event has ended', (tester) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 9)),
        duration: 10,
        ended: true,
      );

      await _pumpRoomScreen(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
      );

      await tester.pump(const Duration(seconds: 2));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);
    });

    testWidgets('cancels scheduled warning when connection disconnects', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 4)),
        duration: 10,
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        roomScreen: RoomScreen.loading,
      );

      await tester.pump(const Duration(seconds: 30));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);

      harness.container
          .read(harness.connectionStateProvider.notifier)
          .set(RoomConnectionState.disconnected);
      await tester.pump();

      await tester.pump(const Duration(seconds: 45));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);
    });

    testWidgets('cancels scheduled warning when room ends before threshold', (
      tester,
    ) async {
      final now = _testNow(tester);
      final event = _createSessionEvent(
        start: now.subtract(const Duration(minutes: 4)),
        duration: 10,
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        roomScreen: RoomScreen.loading,
      );

      await tester.pump(const Duration(seconds: 30));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);

      harness.container
          .read(harness.roomStatusProvider.notifier)
          .set(RoomStatus.ended);
      await tester.pump();

      await tester.pump(const Duration(seconds: 45));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);
    });

    testWidgets('resets one-shot guard when session slug changes', (
      tester,
    ) async {
      final now = _testNow(tester);
      final eventA = _createSessionEvent(
        slug: 'session-a',
        start: now.subtract(const Duration(minutes: 9)),
        duration: 10,
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: eventA,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        roomScreen: RoomScreen.loading,
      );

      await tester.pump(const Duration(seconds: 1));
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(1);

      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(0);

      final eventB = _createSessionEvent(
        slug: 'session-b',
        start: _testNow(tester).subtract(const Duration(minutes: 9)),
        duration: 10,
      );

      harness.container.read(harness.sessionProvider.notifier).set(eventB);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text('Time Remaining 5 min')),
      ).length.equals(1);
    });

    testWidgets(
      'clears 5 minute warning notification when leaving room screen',
      (tester) async {
        final now = _testNow(tester);
        final event = _createSessionEvent(
          start: now.subtract(const Duration(minutes: 9)),
          duration: 10,
        );

        await _pumpRoomScreen(
          tester,
          event: event,
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
        );

        await tester.pump(const Duration(seconds: 1));
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);
        check(
          tester.widgetList(find.text('Time Remaining 5 min')),
        ).length.equals(1);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(0);
      },
    );
  });

  group('VideoRoomScreen - audio route notification', () {
    late MockSessionController session;
    late MockSessionDeviceController devices;

    setUp(() {
      session = MockSessionController();
      devices = MockSessionDeviceController();
      _TestSessionDeviceController.lastInstance = null;
      _TestSessionDeviceController.initialState = const SessionDeviceState(
        selectedCameraDeviceId: null,
        selectedAudioOutputDeviceId: null,
        isSpeakerphoneEnabled: true,
        isMicrophoneEnabled: false,
        isCameraEnabled: false,
      );

      final localParticipant = _buildMockParticipant('user-1');
      final room = FakeRoom(localParticipant);
      final transport = TestRoomTransport(room);
      addTearDown(transport.dispose);
      when(() => session.room).thenReturn(room);
      when(() => session.transport).thenReturn(transport);
      when(() => session.devices).thenReturn(devices);
      when(() => session.options).thenReturn(testSessionOptions);
      when(() => devices.isCameraEnabled).thenReturn(false);
      when(() => devices.isMicrophoneEnabled).thenReturn(false);
      when(() => devices.isSpeakerphoneEnabled).thenReturn(false);
      when(() => devices.selectedCameraDeviceId).thenReturn(null);
      when(() => devices.selectedAudioOutputDeviceId).thenReturn(null);
      when(() => session.isCurrentUserKeeper()).thenReturn(false);
      when(() => session.session).thenReturn(
        _createSessionEvent(
          start: _fallbackNow.subtract(const Duration(minutes: 5)),
          duration: 10,
        ),
      );
    });

    testWidgets('announces a change to the browser default output', (
      tester,
    ) async {
      final outputs = StreamController<List<MediaDeviceInfo>>.broadcast();
      addTearDown(outputs.close);
      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(_testNow(tester)),
        screen: RoomScreen.listening,
        extraOverrides: [
          sessionDeviceControllerProvider(
            session,
          ).overrideWith(_TestSessionDeviceController.new),
          mediaDevicesProvider.overrideWith((ref) => outputs.stream),
        ],
      );
      const headphones = MediaDeviceInfo(
        id: 'default',
        label: 'Headphones',
        kind: MediaDeviceKind.audioOutput,
      );
      const speakers = MediaDeviceInfo(
        id: 'default',
        label: 'Speakers',
        kind: MediaDeviceKind.audioOutput,
      );
      outputs.add([headphones]);
      await tester.pump();
      check(
        tester.widgetList(find.text('Audio switched to another device')),
      ).isEmpty();

      outputs.add([speakers]);
      await tester.pump();
      await tester.pump();
      check(
        tester.widgetList(find.text('Audio switched to another device')),
      ).length.equals(1);
    }, skip: !kIsWeb);

    testWidgets(
      'shows a notification when a native route changes without a speaker state change',
      (tester) async {
        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(_testNow(tester)),
          screen: RoomScreen.listening,
          extraOverrides: [
            sessionDeviceControllerProvider(
              session,
            ).overrideWith(_TestSessionDeviceController.new),
          ],
        );
        _TestSessionDeviceController.lastInstance!.emit(
          const SessionDeviceState(
            selectedCameraDeviceId: null,
            selectedAudioOutputDeviceId: null,
            isSpeakerphoneEnabled: true,
            isMicrophoneEnabled: false,
            isCameraEnabled: false,
            audioRouteRevision: 1,
          ),
        );
        await tester.pump();
        await tester.pump();
        check(
          tester.widgetList(find.text('Audio switched to another device')),
        ).length.equals(1);
      },
    );

    testWidgets('shows notification when audio route changes', (tester) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
        extraOverrides: [
          sessionDeviceControllerProvider(
            session,
          ).overrideWith(_TestSessionDeviceController.new),
        ],
      );

      check(
        tester.widgetList(find.text('Audio switched to another device')),
      ).length.equals(0);

      final controller = _TestSessionDeviceController.lastInstance;
      check(controller).isNotNull();

      controller?.emit(
        const SessionDeviceState(
          selectedCameraDeviceId: null,
          selectedAudioOutputDeviceId: 'headphones',
          isSpeakerphoneEnabled: false,
          isMicrophoneEnabled: false,
          isCameraEnabled: false,
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text('Audio switched to another device')),
      ).length.equals(1);
      check(
        tester.widgetList(find.text('Your audio output has changed.')),
      ).length.equals(1);
    });

    testWidgets(
      'preempts a device notice with the latest audio route change and resumes it afterward',
      (tester) async {
        final notices = StreamController<MediaKind>.broadcast();
        addTearDown(notices.close);
        devices.deviceNeedsAttentionStream = notices.stream;

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 5),
          ),
          screen: RoomScreen.listening,
          extraOverrides: [
            sessionDeviceControllerProvider(
              session,
            ).overrideWith(_TestSessionDeviceController.new),
          ],
        );

        notices.add(MediaKind.microphone);
        await tester.pump(const Duration(seconds: 1));

        final controller = _TestSessionDeviceController.lastInstance!;
        // A frame is pumped between route changes.
        // ignore: cascade_invocations
        controller.emit(
          const SessionDeviceState(
            selectedCameraDeviceId: null,
            selectedAudioOutputDeviceId: 'headphones',
            isSpeakerphoneEnabled: false,
            isMicrophoneEnabled: false,
            isCameraEnabled: false,
          ),
        );
        await tester.pump();
        controller.emit(
          const SessionDeviceState(
            selectedCameraDeviceId: null,
            selectedAudioOutputDeviceId: null,
            isSpeakerphoneEnabled: true,
            isMicrophoneEnabled: false,
            isCameraEnabled: false,
          ),
        );
        await tester.pump();

        check(
          tester.widgetList(find.text("Your microphone isn't on")),
        ).isEmpty();
        check(
          tester.widgetList(find.text('Audio switched to another device')),
        ).isEmpty();
        check(
          tester.widgetList(find.text('Audio switched to speakers')),
        ).length.equals(1);

        await tester.pump(const Duration(seconds: 8));
        await tester.pump(const Duration(milliseconds: 600));

        check(
          tester.widgetList(find.text("Your microphone isn't on")),
        ).length.equals(1);
      },
    );

    void testDeviceNeedsAttention(
      MediaKind kind,
      DeviceProblem? problem,
      String title,
    ) {
      testWidgets('X13: tells the user when the ${kind.name} needs attention '
          '(${problem?.name ?? 'not on'})', (tester) async {
        final notices = StreamController<MediaKind>.broadcast();
        addTearDown(notices.close);
        devices.deviceNeedsAttentionStream = notices.stream;
        _TestSessionDeviceController.initialState = SessionDeviceState(
          selectedCameraDeviceId: null,
          selectedAudioOutputDeviceId: null,
          isSpeakerphoneEnabled: true,
          isMicrophoneEnabled: false,
          isCameraEnabled: false,
          microphoneProblem: kind == MediaKind.microphone ? problem : null,
          cameraProblem: kind == MediaKind.camera ? problem : null,
        );

        await _pumpRoomScreenForResolvedScreen(
          tester,
          session: session,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 5),
          ),
          screen: RoomScreen.listening,
          extraOverrides: [
            sessionDeviceControllerProvider(
              session,
            ).overrideWith(_TestSessionDeviceController.new),
          ],
        );
        notices.add(kind);
        await tester.pump(const Duration(seconds: 1));

        check(tester.widgetList(find.text(title))).length.equals(1);
      });
    }

    testDeviceNeedsAttention(
      MediaKind.microphone,
      DeviceProblem.lost,
      'Your microphone stopped',
    );
    testDeviceNeedsAttention(
      MediaKind.camera,
      DeviceProblem.lost,
      'Your camera stopped',
    );
    testDeviceNeedsAttention(
      MediaKind.microphone,
      null,
      "Your microphone isn't on",
    );

    testWidgets('explains a turn-on blocked by connection', (tester) async {
      final blocked = StreamController<(MediaKind, TurnOnBlocker)>.broadcast();
      addTearDown(blocked.close);
      devices.turnOnBlockedStream = blocked.stream;

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.listening,
      );
      blocked.add((MediaKind.microphone, TurnOnBlocker.connection));
      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text("Couldn't turn on your microphone")),
      ).length.equals(1);
    });

    testWidgets('X13: tapping the notice turns the device on again', (
      tester,
    ) async {
      final notices = StreamController<MediaKind>.broadcast();
      addTearDown(notices.close);
      devices.deviceNeedsAttentionStream = notices.stream;
      var microphoneOn = false;
      when(() => devices.isMicrophoneEnabled).thenAnswer((_) => microphoneOn);
      when(() => devices.turnOn(MediaKind.microphone)).thenAnswer((_) async {
        microphoneOn = true;
        return const TurnedOn();
      });

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 5),
        ),
        screen: RoomScreen.listening,
        extraOverrides: grantedMediaPermissionOverrides(),
      );
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(ListeningTurnScreen)),
        ).read(mediaPermissionControllerProvider.notifier).refresh(),
      );
      notices.add(MediaKind.microphone);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text("Your microphone isn't on"));
      await tester.pump(const Duration(seconds: 1));

      check(session.devices.isMicrophoneEnabled).isTrue();
      verify(() => devices.turnOn(MediaKind.microphone)).called(1);
      await _unmountRoomScreen(tester);
    });

    testWidgets('does not show notification while disconnected', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 5),
      );

      await _pumpRoomScreenForResolvedScreen(
        tester,
        session: session,
        event: event,
        screen: RoomScreen.listening,
        connectionState: RoomConnectionState.disconnected,
        extraOverrides: [
          sessionDeviceControllerProvider(
            session,
          ).overrideWith(_TestSessionDeviceController.new),
        ],
      );

      final controller = _TestSessionDeviceController.lastInstance;
      check(controller).isNotNull();

      controller?.emit(
        const SessionDeviceState(
          selectedCameraDeviceId: null,
          selectedAudioOutputDeviceId: 'headphones',
          isSpeakerphoneEnabled: false,
          isMicrophoneEnabled: false,
          isCameraEnabled: false,
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      check(
        tester.widgetList(find.text('Audio switched to another device')),
      ).length.equals(0);
    });
  });

  group('VideoRoomScreen - reconnecting notification', () {
    Future<
      (
        _MutableRoomScreenHarness,
        NotifierProvider<_ReconnectingOverrideNotifier, bool>,
      )
    >
    pumpReconnectingRoom(WidgetTester tester, Stream<bool> connectivity) async {
      final reconnecting =
          NotifierProvider<_ReconnectingOverrideNotifier, bool>(
            _ReconnectingOverrideNotifier.new,
          );
      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 1),
        ),
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        extraOverrides: [
          isOfflineProvider.overrideWith((ref) => connectivity),
          isSessionReconnectingProvider.overrideWith(
            (ref) => ref.watch(reconnecting),
          ),
        ],
      );
      return (harness, reconnecting);
    }

    testWidgets(
      'tells the user while LiveKit reconnects, escalates, and clears on '
      'recovery',
      (tester) async {
        final (harness, reconnecting) = await pumpReconnectingRoom(
          tester,
          Stream.value(false),
        );

        harness.container.read(reconnecting.notifier).set(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

        await tester.pump(const Duration(seconds: 10));
        await tester.pump(const Duration(milliseconds: 500));
        check(tester.widgetList(find.text('Reconnecting…'))).isEmpty();
        check(
          tester.widgetList(find.text('Still trying to reconnect')),
        ).length.equals(1);

        harness.container.read(reconnecting.notifier).set(false);
        await tester.pumpAndSettle();
        check(tester.widgetList(find.byType(NotificationBanner))).isEmpty();
      },
    );

    testWidgets('clears when the connection is lost instead of recovering', (
      tester,
    ) async {
      final (harness, reconnecting) = await pumpReconnectingRoom(
        tester,
        Stream.value(false),
      );

      harness.container.read(reconnecting.notifier).set(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

      harness.container
          .read(harness.connectionStateProvider.notifier)
          .set(RoomConnectionState.disconnected);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).isEmpty();

      // The escalation timer must not resurrect the banner.
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.text('Still trying to reconnect')),
      ).isEmpty();
      harness.container.read(reconnecting.notifier).set(false);
      await tester.pump();
    });

    testWidgets('comes back after blocked banners closed it mid-reconnect', (
      tester,
    ) async {
      final (harness, reconnecting) = await pumpReconnectingRoom(
        tester,
        Stream.value(false),
      );
      final roomStatus = harness.container.read(
        harness.roomStatusProvider.notifier,
      );

      harness.container.read(reconnecting.notifier).set(true);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

      // Banners are blocked, which closes the reconnecting one.
      roomStatus.set(RoomStatus.ended);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).isEmpty();

      roomStatus.set(RoomStatus.active);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

      harness.container.read(reconnecting.notifier).set(false);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(NotificationBanner))).isEmpty();
    });

    testWidgets(
      'shows the first banner when the flag changes inside the session scope',
      (tester) async {
        // The app runs the room inside a ProviderScope below the navigator's
        // overlay, so Riverpod refreshes the flag while that scope builds and
        // the banner can't be inserted then.
        final reconnecting =
            NotifierProvider<_ReconnectingOverrideNotifier, bool>(
              _ReconnectingOverrideNotifier.new,
            );
        final harness = await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 1),
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => Stream.value(false)),
          ],
          nestedScopeOverrides: [
            isSessionReconnectingProvider.overrideWith(
              (ref) => ref.watch(reconnecting),
            ),
          ],
        );

        harness.container.read(reconnecting.notifier).set(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        check(tester.takeException()).isNull();
        check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);
      },
    );

    testWidgets('shows over the keeper-paused banner and restores it', (
      tester,
    ) async {
      final (harness, reconnecting) = await pumpReconnectingRoom(
        tester,
        Stream.value(false),
      );
      harness.container
          .read(harness.hasKeeperDisconnectedProvider.notifier)
          .set(true);
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.text('The session has been paused.')),
      ).length.equals(1);

      harness.container.read(reconnecting.notifier).set(true);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);
      check(
        tester.widgetList(find.text('The session has been paused.')),
      ).isEmpty();

      harness.container.read(reconnecting.notifier).set(false);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text('Reconnecting…'))).isEmpty();
      check(
        tester.widgetList(find.text('The session has been paused.')),
      ).length.equals(1);
    });

    testWidgets('the offline banner takes precedence while offline', (
      tester,
    ) async {
      final connectivity = StreamController<bool>();
      addTearDown(connectivity.close);
      final (harness, reconnecting) = await pumpReconnectingRoom(
        tester,
        connectivity.stream,
      );
      connectivity.add(false);
      await tester.pump();

      harness.container.read(reconnecting.notifier).set(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

      connectivity.add(true);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text("You're Offline"))).length.equals(1);
      check(tester.widgetList(find.text('Reconnecting…'))).isEmpty();

      connectivity.add(false);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.text("You're Offline"))).isEmpty();
      check(tester.widgetList(find.text('Reconnecting…'))).length.equals(1);

      harness.container.read(reconnecting.notifier).set(false);
      await tester.pumpAndSettle();
      check(tester.widgetList(find.byType(NotificationBanner))).isEmpty();
    });
  });

  group('VideoRoomScreen - offline notification lifecycle', () {
    testWidgets(
      'notifies when cached connectivity changes from online to offline',
      (tester) async {
        final connectivityChanges = StreamController<bool>();
        addTearDown(connectivityChanges.close);

        await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 1),
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: RoomScreen.loading,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => connectivityChanges.stream),
          ],
          beforeMount: (container) async {
            final subscription = container.listen(
              isOfflineProvider,
              (_, _) {},
              fireImmediately: true,
            );
            await container.pump();
            connectivityChanges.add(false);
            await container.pump();
            check(container.read(isOfflineProvider).value).equals(false);
            subscription.close();
          },
        );

        connectivityChanges.add(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);
        check(tester.widgetList(find.text("You're Offline"))).length.equals(1);
      },
    );

    testWidgets(
      'shows a persistent notification on connectivity loss and dismisses it '
      'on reconnection',
      (tester) async {
        final connectivityChanges = StreamController<bool>();
        addTearDown(connectivityChanges.close);

        await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 1),
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: RoomScreen.loading,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => connectivityChanges.stream),
          ],
        );

        connectivityChanges.add(false);
        await tester.pump();
        connectivityChanges.add(true);
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);
        check(tester.widgetList(find.text("You're Offline"))).length.equals(1);

        await tester.pump(const Duration(seconds: 5));
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);

        connectivityChanges.add(true);
        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);

        connectivityChanges.add(false);
        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(0);

        connectivityChanges.add(true);
        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);
      },
    );

    testWidgets('does not notify when the session starts offline', (
      tester,
    ) async {
      final connectivityChanges = StreamController<bool>();
      addTearDown(connectivityChanges.close);

      await _pumpRoomScreenWithMutableState(
        tester,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 1),
        ),
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        roomScreen: RoomScreen.loading,
        extraOverrides: [
          isOfflineProvider.overrideWith((ref) => connectivityChanges.stream),
        ],
      );

      connectivityChanges.add(true);
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(0);

      connectivityChanges.add(false);
      await tester.pump();
      connectivityChanges.add(true);
      await tester.pumpAndSettle();

      check(tester.widgetList(find.text("You're Offline"))).length.equals(1);
    });

    testWidgets(
      'shows the offline notification again when connectivity drops during '
      'dismissal',
      (tester) async {
        final connectivityChanges = StreamController<bool>();
        addTearDown(connectivityChanges.close);

        await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 1),
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: RoomScreen.loading,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => connectivityChanges.stream),
          ],
        );

        connectivityChanges.add(false);
        await tester.pump();
        connectivityChanges.add(true);
        await tester.pumpAndSettle();
        check(tester.widgetList(find.text("You're Offline"))).length.equals(1);

        connectivityChanges.add(false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        connectivityChanges.add(true);
        await tester.pumpAndSettle();

        check(tester.widgetList(find.text("You're Offline"))).length.equals(1);
      },
    );

    testWidgets(
      'dismisses the offline notification when the screen is disposed',
      (tester) async {
        final connectivityChanges = StreamController<bool>();
        addTearDown(connectivityChanges.close);

        await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEventWithElapsed(
            _testNow(tester),
            elapsed: const Duration(minutes: 1),
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: RoomScreen.loading,
          extraOverrides: [
            isOfflineProvider.overrideWith((ref) => connectivityChanges.stream),
          ],
        );

        connectivityChanges.add(false);
        await tester.pump();
        connectivityChanges.add(true);
        await tester.pumpAndSettle();
        check(tester.widgetList(find.text("You're Offline"))).length.equals(1);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(0);
        check(tester.widgetList(find.text("You're Offline"))).length.equals(0);
      },
    );
  });

  group('VideoRoomScreen - keeper disconnect notification lifecycle', () {
    testWidgets('shows keeper paused notification when starting disconnected', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 1),
      );

      await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        hasKeeperDisconnected: true,
        mountSession: true,
      );

      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(1);
      check(
        tester.widgetList(find.text('The session has been paused.')),
      ).length.equals(1);
      check(
        tester.widgetList(find.text('The keeper will be right back.')),
      ).length.equals(1);
    });

    testWidgets(
      'shows keeper paused notification when keeper disconnects in active',
      (tester) async {
        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 1),
        );

        final harness = await _pumpRoomScreenWithMutableState(
          tester,
          event: event,
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
        );

        harness.container
            .read(harness.hasKeeperDisconnectedProvider.notifier)
            .set(true);
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);
        check(
          tester.widgetList(find.text('The session has been paused.')),
        ).length.equals(1);
        check(
          tester.widgetList(find.text('The keeper will be right back.')),
        ).length.equals(1);
      },
    );

    testWidgets('hides keeper paused notification when keeper reconnects', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 1),
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
      );

      harness.container
          .read(harness.hasKeeperDisconnectedProvider.notifier)
          .set(true);
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(1);

      harness.container
          .read(harness.hasKeeperDisconnectedProvider.notifier)
          .set(false);
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(0);
    });

    testWidgets('clears keeper paused notification when room ends', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 1),
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
      );

      harness.container
          .read(harness.hasKeeperDisconnectedProvider.notifier)
          .set(true);
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(1);

      harness.container
          .read(harness.roomStatusProvider.notifier)
          .set(RoomStatus.ended);
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(0);
    });

    testWidgets(
      'clears keeper paused notification when connection disconnects',
      (tester) async {
        final event = _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 1),
        );

        final harness = await _pumpRoomScreenWithMutableState(
          tester,
          event: event,
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
        );

        harness.container
            .read(harness.hasKeeperDisconnectedProvider.notifier)
            .set(true);
        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(1);

        harness.container
            .read(harness.connectionStateProvider.notifier)
            .set(RoomConnectionState.disconnected);
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(0);
      },
    );

    testWidgets('clears keeper paused notification when leaving room screen', (
      tester,
    ) async {
      final event = _createSessionEventWithElapsed(
        _testNow(tester),
        elapsed: const Duration(minutes: 1),
      );

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: event,
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
      );

      harness.container
          .read(harness.hasKeeperDisconnectedProvider.notifier)
          .set(true);
      await tester.pumpAndSettle();
      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.byType(NotificationBanner)),
      ).length.equals(0);
    });
  });

  group('VideoRoomScreen - notification blocking on disconnected screens', () {
    void testDisconnectedScreenNotifications(RoomScreen screen) {
      testWidgets(
        'blocks Keeper pause notices on $screen, including later disconnect events',
        (tester) async {
          final harness = await _pumpRoomScreenWithMutableState(
            tester,
            event: _createSessionEventWithElapsed(
              _testNow(tester),
              elapsed: const Duration(minutes: 1),
            ),
            connectionState: RoomConnectionState.connected,
            roomStatus: RoomStatus.active,
            mountSession: true,
          );
          harness.container
              .read(harness.hasKeeperDisconnectedProvider.notifier)
              .set(true);
          await tester.pumpAndSettle();
          check(
            find.text('The session has been paused.').evaluate(),
          ).length.equals(1);
          harness.container
              .read(harness.roomScreenProvider.notifier)
              .set(screen);
          await tester.pumpAndSettle();
          check(find.text('The session has been paused.').evaluate()).isEmpty();
          harness.container
              .read(harness.hasKeeperDisconnectedProvider.notifier)
              .set(false);
          await tester.pump();
          harness.container
              .read(harness.hasKeeperDisconnectedProvider.notifier)
              .set(true);
          await tester.pumpAndSettle();
          check(find.text('The session has been paused.').evaluate()).isEmpty();
          await _unmountRoomScreen(tester);
        },
      );
      testWidgets('blocks the time warning on $screen', (tester) async {
        await _pumpRoomScreenWithMutableState(
          tester,
          event: _createSessionEvent(
            start: _testNow(tester).subtract(const Duration(minutes: 5)),
            duration: 10,
          ),
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          mountSession: true,
          roomScreen: screen,
        );
        await tester.pump(const Duration(seconds: 1));
        check(find.text('Time Remaining 5 min').evaluate()).isEmpty();
        await _unmountRoomScreen(tester);
      });
    }

    testDisconnectedScreenNotifications(RoomScreen.disconnected);
    testDisconnectedScreenNotifications(RoomScreen.error);

    testWidgets(
      'blocks keeper paused notification when event ended but screen active',
      (tester) async {
        final event = _createSessionEvent(
          start: _testNow(tester).subtract(const Duration(minutes: 1)),
          duration: 10,
          ended: true,
        );

        // Screen is still listening because roomStatus is active and
        // connection is connected — but event.ended is true, which triggers
        // the SessionDisconnectedScreen early return. blocked must be true.
        await _pumpRoomScreenWithMutableState(
          tester,
          event: event,
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          hasKeeperDisconnected: true,
          mountSession: true,
        );

        await tester.pumpAndSettle();
        check(
          tester.widgetList(find.byType(NotificationBanner)),
        ).length.equals(0);
      },
    );
  });

  group('VideoRoomScreen - session feedback cues', () {
    testWidgets('plays transition cue for waiting room to active', (
      tester,
    ) async {
      final feedbackService = _TestSessionCuesService();

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 2),
        ),
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.waitingRoom,
        mountSession: true,
        extraOverrides: [
          sessionCuesServiceProvider.overrideWithValue(feedbackService),
        ],
      );

      check(feedbackService.sessionTransitionCueCount).equals(0);

      harness.container
          .read(harness.roomStatusProvider.notifier)
          .set(RoomStatus.active);
      await tester.pump();

      check(feedbackService.sessionTransitionCueCount).equals(1);

      harness.container
          .read(harness.roomStatusProvider.notifier)
          .set(RoomStatus.active);
      await tester.pump();

      check(feedbackService.sessionTransitionCueCount).equals(1);
    });

    testWidgets('plays transition cue for active to ended', (tester) async {
      final feedbackService = _TestSessionCuesService();

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 2),
        ),
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        extraOverrides: [
          sessionCuesServiceProvider.overrideWithValue(feedbackService),
        ],
      );

      harness.container
          .read(harness.roomStatusProvider.notifier)
          .set(RoomStatus.ended);
      await tester.pump();

      check(feedbackService.sessionTransitionCueCount).equals(1);
    });

    testWidgets('plays totem arrived cue when receiving screen appears', (
      tester,
    ) async {
      final feedbackService = _TestSessionCuesService();

      final harness = await _pumpRoomScreenWithMutableState(
        tester,
        event: _createSessionEventWithElapsed(
          _testNow(tester),
          elapsed: const Duration(minutes: 2),
        ),
        connectionState: RoomConnectionState.connected,
        roomStatus: RoomStatus.active,
        mountSession: true,
        extraOverrides: [
          sessionCuesServiceProvider.overrideWithValue(feedbackService),
        ],
      );

      check(feedbackService.totemReceivedCueCount).equals(0);

      harness.container
          .read(harness.roomScreenProvider.notifier)
          .set(RoomScreen.receiving);
      await tester.pump();

      check(feedbackService.totemReceivedCueCount).equals(1);

      harness.container
          .read(harness.roomScreenProvider.notifier)
          .set(RoomScreen.receiving);
      await tester.pump();

      check(feedbackService.totemReceivedCueCount).equals(1);
    });
  });
}
