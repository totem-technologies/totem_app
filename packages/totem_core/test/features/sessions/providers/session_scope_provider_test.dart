import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, SessionOptions;
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart'
    show RoomScreen;
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import '../livekit_mocks.dart';
import '../media/test_participants.dart';
import '../session_test_mocks.dart';

RoomState _roomState({
  RoomStatus status = RoomStatus.waitingRoom,
  TurnState turnState = TurnState.idle,
  String keeper = 'keeper',
  String? currentSpeaker,
  String? nextSpeaker,
  String? roundMessage,
  List<String> talkingOrder = const [],
}) {
  return RoomState(
    keeper: keeper,
    nextSpeaker: Omittable(nextSpeaker ?? ''),
    currentSpeaker: Omittable(currentSpeaker ?? ''),
    status: status,
    turnState: turnState,
    sessionSlug: 'session-1',
    statusDetail: const RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
    talkingOrder: talkingOrder,
    version: 1,
    roundNumber: 1,
    roundMessage: roundMessage == null
        ? const Omittable.absent()
        : Omittable(roundMessage),
  );
}

SessionRoomState _state({
  RoomConnectionState connectionState = RoomConnectionState.connecting,
  SessionPhase phase = SessionPhase.connecting,
  RoomError? error,
  RoomStatus roomStatus = RoomStatus.waitingRoom,
  TurnState turnState = TurnState.idle,
  List<ParticipantInfo> participants = const <ParticipantInfo>[],
  String keeper = 'keeper',
  String? currentSpeaker,
  String? nextSpeaker,
  String? roundMessage,
  bool wasJoining = false,
  List<String> talkingOrder = const [],
}) {
  return SessionRoomState(
    connection: ConnectionState(
      phase: phase,
      state: connectionState,
      error: error,
      wasJoining: wasJoining,
    ),
    participants: ParticipantsState(participants: participants),
    turn: SessionTurnState(
      roomState: _roomState(
        status: roomStatus,
        turnState: turnState,
        keeper: keeper,
        currentSpeaker: currentSpeaker,
        nextSpeaker: nextSpeaker,
        roundMessage: roundMessage,
        talkingOrder: talkingOrder,
      ),
    ),
  );
}

void main() {
  group('SessionParticipantKeys', () {
    SessionOptions options(String slug) => SessionOptions(
      sessionSlug: slug,
      token: 'token',
      cameraEnabled: true,
      microphoneEnabled: true,
      speakerEnabled: true,
      cameraOptions: const CameraCaptureOptions(),
    );

    test('returns same key for same identity', () {
      final keys = SessionParticipantKeys();

      final first = keys.getKey('alice');
      final second = keys.getKey('alice');

      check(identical(first, second)).equals(true);
    });

    test('returns different keys for different identities', () {
      final keys = SessionParticipantKeys();

      final alice = keys.getKey('alice');
      final bob = keys.getKey('bob');

      check(identical(alice, bob)).equals(false);
    });

    test('recreates keys when the session scope changes', () {
      final container = ProviderContainer(
        overrides: [sessionScopeProvider.overrideWithValue(options('first'))],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        sessionParticipantKeysProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final first = subscription.read().getKey('alice');

      container.updateOverrides([
        sessionScopeProvider.overrideWithValue(options('second')),
      ]);

      final second = subscription.read().getKey('alice');
      check(identical(first, second)).isFalse();
    });
  });

  group('session chat unread threads', () {
    test('persists unread threads until the visible panel marks them read', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller =
          container.read(sessionChatUnreadThreadsProvider.notifier)
            ..markUnread('lucas')
            ..markUnread(null);

      check(container.read(sessionChatUnreadThreadsProvider)).contains('lucas');
      check(container.read(sessionChatUnreadThreadsProvider)).contains(null);
      final everyoneUnread = container.read(
        latestUnreadSessionChatThreadProvider,
      );
      check(everyoneUnread).isNotNull();
      check(everyoneUnread?.thread).isNull();

      controller.markRead(null);

      check(container.read(sessionChatUnreadThreadsProvider)).contains('lucas');
      check(
        container.read(sessionChatUnreadThreadsProvider).contains(null),
      ).isFalse();
      check(
        container.read(latestUnreadSessionChatThreadProvider)?.thread,
      ).equals('lucas');

      controller.markRead('lucas');

      check(container.read(latestUnreadSessionChatThreadProvider)).isNull();
    });
  });

  group('session panel visibility', () {
    test('opens exactly one of chat, prompts, or admission at a time', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.admission);
      check(container.read(sessionAdmissionSelectedProvider)).isTrue();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(container.read(sessionPromptsSelectedProvider)).isFalse();

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.chat);
      check(container.read(sessionAdmissionSelectedProvider)).isFalse();
      check(container.read(sessionChatSelectedProvider)).isTrue();
      check(container.read(sessionPromptsSelectedProvider)).isFalse();

      container
          .read(sessionPresentationProvider.notifier)
          .openPanel(SessionPanel.prompts);
      check(container.read(sessionAdmissionSelectedProvider)).isFalse();
      check(container.read(sessionChatSelectedProvider)).isFalse();
      check(container.read(sessionPromptsSelectedProvider)).isTrue();
    });
  });

  group('session scope selectors', () {
    test(
      'hides unknown participants and speaker presentations until admitted',
      () {
        final state = _state(
          connectionState: RoomConnectionState.connected,
          roomStatus: RoomStatus.active,
          turnState: TurnState.passing,
          currentSpeaker: 'alice',
          nextSpeaker: 'bob',
          talkingOrder: const ['keeper', 'alice', 'bob'],
          participants: [
            testParticipant('keeper'),
            testParticipant('alice'),
            testParticipant('bob'),
          ],
        );
        final container = ProviderContainer(
          overrides: [currentSessionStateProvider.overrideWithValue(state)],
        );
        addTearDown(container.dispose);

        final layout = container.read(visibleSessionParticipantLayoutProvider);
        check(
          layout.participants.map((p) => p.identity),
        ).deepEquals(['keeper']);
        check(layout.talkingOrder).deepEquals(['keeper']);
        check(layout.speakingNow).isEmpty();
        check(layout.nextSpeaker).isNull();
        check(
          container.read(featuredParticipantProvider)?.identity,
        ).equals('keeper');
        check(container.read(speakingNextParticipantProvider)).isNull();
        check(
          state.roomState.talkingOrder,
        ).deepEquals(['keeper', 'alice', 'bob']);
        check(
          state.participants.participants.map(
            (participant) => participant.identity,
          ),
        ).deepEquals(['keeper', 'alice', 'bob']);
      },
    );

    test('reveals admitted participants and resets on a new room scope', () {
      SessionOptions roomOptions(String slug) => SessionOptions(
        sessionSlug: slug,
        token: 'token',
        cameraEnabled: true,
        microphoneEnabled: true,
        speakerEnabled: true,
        cameraOptions: const CameraCaptureOptions(),
      );
      final state = _state(
        currentSpeaker: 'alice',
        nextSpeaker: 'bob',
        talkingOrder: const ['keeper', 'alice', 'bob'],
        participants: [
          testParticipant('keeper'),
          testParticipant('alice'),
          testParticipant('bob'),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          sessionScopeProvider.overrideWithValue(roomOptions('first')),
          currentSessionStateProvider.overrideWithValue(state),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(admittedSessionParticipantIdentitiesProvider.notifier)
          .update(['alice', 'bob']);
      check(
        container.read(sessionParticipantsProvider).map((p) => p.identity),
      ).deepEquals(['keeper', 'alice', 'bob']);
      check(
        container.read(featuredParticipantProvider)?.identity,
      ).equals('alice');
      check(
        container.read(speakingNextParticipantProvider)?.identity,
      ).equals('bob');

      container.updateOverrides([
        sessionScopeProvider.overrideWithValue(roomOptions('second')),
        currentSessionStateProvider.overrideWithValue(state),
      ]);

      check(
        container.read(sessionParticipantsProvider).map((p) => p.identity),
      ).deepEquals(['keeper']);
    });

    test('chat updates do not mutate participant state', () {
      final participant = testParticipant('alice', name: 'Alice');
      final state = _state(participants: [participant]);
      final fixture = FakeSessionControllerFixture()..mockState = state;
      final chat = FakeSessionController(fixture: fixture);
      final before = sessionParticipantLayout(state);
      fixture.chat.add(
        const SessionChatMessage(
          message: 'Hello',
          timestamp: 1,
          id: 'message-1',
          sender: false,
        ),
      );
      final previousMessages = fixture.chat.messages;
      fixture.chat.add(
        const SessionChatMessage(
          message: 'Another message',
          timestamp: 2,
          id: 'message-2',
          sender: false,
        ),
      );
      check(sessionParticipantLayout(chat.state)).equals(before);
      check(chat.state).identicalTo(state);
      check(
        previousMessages.map((message) => message.id),
      ).deepEquals(['message-1']);
      check(fixture.chat.messages).length.equals(2);
      fixture.chat.dispose();
    });

    test('defaults when scope is not overridden', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      check(container.read(currentSessionProvider)).isNull();
      check(container.read(currentSessionStateProvider)).isNull();
      check(
        container.read(connectionStateProvider),
      ).equals(RoomConnectionState.connecting);
      check(
        container.read(sessionPhaseProvider),
      ).equals(SessionPhase.connecting);
      check(container.read(sessionErrorProvider)).isNull();
      check(container.read(roomStatusProvider)).equals(RoomStatus.waitingRoom);
      check(container.read(turnStateProvider)).equals(TurnState.idle);
      check(container.read(sessionParticipantsProvider)).isEmpty();
      check(container.read(sessionMessagesProvider)).isEmpty();
      check(container.read(lastSessionMessageProvider)).isNull();
      check(container.read(hasKeeperDisconnectedProvider)).equals(false);
      check(container.read(hasKeeperProvider)).equals(false);
      check(container.read(featuredParticipantProvider)).isNull();
      check(container.read(speakingNextParticipantProvider)).isNull();
      check(container.read(currentSessionEventProvider)).isNull();
      check(container.read(isCurrentUserKeeperProvider)).equals(false);
      check(container.read(isMyTurnProvider)).equals(false);
      check(container.read(amNextSpeakerProvider)).equals(false);
    });

    test('maps livekit and disconnect errors correctly', () {
      final livekitError = RoomLiveKitError(
        ConnectException(
          'livekit failed',
          reason: ConnectionErrorReason.NotAllowed,
        ),
      );
      const disconnectError = RoomDisconnectionError(DisconnectReason.unknown);

      final livekitContainer = ProviderContainer(
        overrides: [
          currentSessionStateProvider.overrideWithValue(
            _state(error: livekitError),
          ),
        ],
      );
      addTearDown(livekitContainer.dispose);

      check(livekitContainer.read(sessionErrorProvider)).equals(livekitError);
      check(livekitContainer.read(sessionLivekitErrorProvider)).isNotNull();
      check(livekitContainer.read(disconnectionReasonProvider)).isNull();

      final disconnectContainer = ProviderContainer(
        overrides: [
          currentSessionStateProvider.overrideWithValue(
            _state(error: disconnectError),
          ),
        ],
      );
      addTearDown(disconnectContainer.dispose);

      check(
        disconnectContainer.read(sessionErrorProvider),
      ).equals(disconnectError);
      check(disconnectContainer.read(sessionLivekitErrorProvider)).isNull();
      check(
        disconnectContainer.read(disconnectionReasonProvider),
      ).equals(DisconnectReason.unknown);
    });

    test('computes selectors from state', () {
      const chatMessage = SessionChatMessage(
        message: 'hello',
        timestamp: 1,
        id: 'm1',
        sender: true,
      );

      final participants = <ParticipantInfo>[];

      final container = ProviderContainer(
        overrides: [
          sessionMessagesProvider.overrideWithValue(const [chatMessage]),
          currentSessionStateProvider.overrideWithValue(
            _state(
              connectionState: RoomConnectionState.connected,
              phase: SessionPhase.connected,
              roomStatus: RoomStatus.active,
              turnState: TurnState.passing,
              participants: participants,
              keeper: 'keeper',
              currentSpeaker: 'alice',
              nextSpeaker: 'keeper',
              roundMessage: 'focus',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      check(
        container.read(connectionStateProvider),
      ).equals(RoomConnectionState.connected);
      check(
        container.read(sessionPhaseProvider),
      ).equals(SessionPhase.connected);
      check(container.read(roomStatusProvider)).equals(RoomStatus.active);
      check(container.read(turnStateProvider)).equals(TurnState.passing);
      check(container.read(sessionParticipantsProvider)).isEmpty();
      check(container.read(hasKeeperDisconnectedProvider)).equals(true);
      check(container.read(sessionMessagesProvider)).length.equals(1);
      check(container.read(lastSessionMessageProvider)?.id).equals('m1');
      check(container.read(currentSessionPromptProvider)).equals('focus');
      check(container.read(hasKeeperProvider)).equals(false);
      check(container.read(featuredParticipantProvider)).isNull();
      check(container.read(speakingNextParticipantProvider)).isNull();
    });

    test('computes active session properties correctly', () {
      final alice = MockLocalParticipant('alice');

      final participants = [
        testParticipant('alice', isLocal: true),
        testParticipant('bob'),
        testParticipant('keeper'),
      ];

      final fixture = FakeSessionControllerFixture()
        ..mockRoom = FakeRoom(alice)
        ..isCurrentUserKeeperValue = true;
      final fakeSession = FakeSessionController(fixture: fixture);

      final container = ProviderContainer(
        overrides: [
          currentSessionStateProvider.overrideWithValue(
            _state(
              connectionState: RoomConnectionState.connected,
              phase: SessionPhase.connected,
              roomStatus: RoomStatus.waitingRoom,
              turnState: TurnState.idle,
              participants: participants,
              keeper: 'keeper',
              currentSpeaker: 'keeper',
              nextSpeaker: 'alice',
            ),
          ),
          currentSessionProvider.overrideWithValue(fakeSession),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(admittedSessionParticipantIdentitiesProvider.notifier)
          .update(['alice', 'bob']);

      check(container.read(hasKeeperProvider)).equals(true);
      check(
        container.read(featuredParticipantProvider)?.identity,
      ).equals('keeper');
      check(
        container.read(speakingNextParticipantProvider)?.identity,
      ).equals('alice');

      check(container.read(isCurrentUserKeeperProvider)).equals(true);
      check(container.read(isMyTurnProvider)).equals(false);
      check(container.read(amNextSpeakerProvider)).equals(true);
      check(
        container.read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.listening);
    });

    test('resolveCurrentScreen resolves different states', () {
      final alice = MockLocalParticipant('alice');
      final fixture = FakeSessionControllerFixture();
      final fakeSession = FakeSessionController(fixture: fixture);

      ProviderContainer containerForState(
        RoomConnectionState connState,
        RoomStatus status,
        TurnState turnState,
        String? currentSpeaker,
        String? nextSpeaker, {
        bool noRoom = false,
        bool noLocalParticipant = false,
        RoomError? error,
        bool wasJoining = false,
      }) {
        if (noRoom) {
          fixture.mockRoom = null;
        } else if (noLocalParticipant) {
          fixture.mockRoom = FakeRoom(MockLocalParticipant('other'));
        } else {
          fixture.mockRoom = FakeRoom(alice);
        }

        final container = ProviderContainer(
          overrides: [
            connectionStateProvider.overrideWithValue(connState),
            currentSessionStateProvider.overrideWithValue(
              _state(
                connectionState: connState,
                error: error,
                roomStatus: status,
                turnState: turnState,
                participants: [testParticipant('alice', isLocal: true)],
                keeper: 'keeper',
                currentSpeaker: currentSpeaker,
                nextSpeaker: nextSpeaker,
                wasJoining: wasJoining,
              ),
            ),
            currentSessionProvider.overrideWithValue(fakeSession),
          ],
        );
        addTearDown(container.dispose);
        return container;
      }

      // No room -> disconnected
      check(
        containerForState(
          RoomConnectionState.connected,
          RoomStatus.active,
          TurnState.idle,
          'alice',
          'alice',
          noRoom: true,
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.disconnected);

      // error -> RoomScreen.error
      check(
        containerForState(
          RoomConnectionState.error,
          RoomStatus.active,
          TurnState.idle,
          'alice',
          'alice',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.error);

      // loading -> RoomScreen.loading
      check(
        containerForState(
          RoomConnectionState.connecting,
          RoomStatus.active,
          TurnState.idle,
          'alice',
          'alice',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.loading);

      // connecting without room (fast-join race) -> RoomScreen.loading
      check(
        containerForState(
          RoomConnectionState.connecting,
          RoomStatus.active,
          TurnState.idle,
          'alice',
          'alice',
          noRoom: true,
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.loading);

      // Transient disconnect
      // disconnected -> RoomScreen.loading
      check(
        containerForState(
          RoomConnectionState.disconnected,
          RoomStatus.waitingRoom,
          TurnState.idle,
          'alice',
          'alice',
          wasJoining: true,
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.loading);

      // disconnected with join-failure -> RoomScreen.loading
      check(
        containerForState(
          RoomConnectionState.disconnected,
          RoomStatus.waitingRoom,
          TurnState.idle,
          'alice',
          'alice',
          error: const RoomDisconnectionError(DisconnectReason.joinFailure),
          wasJoining: true,
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.loading);

      // disconnected with clientInitiated -> RoomScreen.loading
      check(
        containerForState(
          RoomConnectionState.disconnected,
          RoomStatus.waitingRoom,
          TurnState.idle,
          'alice',
          'alice',
          error: const RoomDisconnectionError(DisconnectReason.clientInitiated),
          wasJoining: true,
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.loading);

      // connected, RoomStatus.ended -> RoomScreen.disconnected
      check(
        containerForState(
          RoomConnectionState.connected,
          RoomStatus.ended,
          TurnState.idle,
          'alice',
          'alice',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.disconnected);

      // Waiting rooms never show turn-taking controls, even when stale room
      // metadata names the local participant as current or next speaker.
      check(
        containerForState(
          RoomConnectionState.connected,
          RoomStatus.waitingRoom,
          TurnState.passing,
          'alice',
          'alice',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.listening);

      // TurnState.passing and amNextSpeaker -> RoomScreen.receiving
      check(
        containerForState(
          RoomConnectionState.connected,
          RoomStatus.active,
          TurnState.passing,
          'keeper',
          'alice',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.receiving);

      // My turn
      check(
        containerForState(
          RoomConnectionState.connected,
          RoomStatus.active,
          TurnState.idle,
          'alice',
          'keeper',
        ).read(resolveCurrentScreenProvider),
      ).equals(RoomScreen.speaking);
    });
  });
}
