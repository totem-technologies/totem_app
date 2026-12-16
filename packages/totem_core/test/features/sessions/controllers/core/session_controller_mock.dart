import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, SessionOptions;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';

import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';

import 'package:totem_core/features/sessions/services/session_chat_service.dart';

import 'package:totem_core/features/sessions/services/session_moderation_service.dart';

import 'package:totem_core/features/sessions/services/session_reactions_service.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../../media/fake_local_media.dart';
import '../../media/fake_room_media.dart';
import '../../media/test_participants.dart';
import '../../media/test_room_transport.dart';
import '../../transport/fake_session_transport.dart';
import '../features/session_device_controller_mock.dart';

const testSessionOptions = SessionOptions(
  sessionSlug: 'test-session',
  token: 'test-token',
  cameraEnabled: false,
  microphoneEnabled: false,
  speakerEnabled: true,
  cameraOptions: SessionController.defaultCameraCaptureOptions,
);

class _FixtureTransportFactory implements SessionTransportFactory {
  _FixtureTransportFactory(this.localMedia, this.roomMedia);

  @override
  final FakeLocalMedia localMedia;
  @override
  final FakeRoomMedia roomMedia;

  @override
  FakeSessionTransport create() =>
      FakeSessionTransport(localMedia: localMedia, roomMedia: roomMedia);
}

class MockSessionRuntime extends Mock implements SessionRuntime {}

class MockSessionChatService extends Mock implements SessionChatService {
  @override
  bool canUnsend(SessionChatMessage message) => false;
}

class MockSessionReactionsService extends Mock
    implements SessionReactionsService {}

class MockSessionController extends Mock implements SessionController {
  MockSessionController() {
    registerSessionRuntime(this, _runtime);
    when(
      () => _runtime.factory,
    ).thenReturn(_FixtureTransportFactory(_localMedia, _roomMedia));
    when(shouldEnableMicrophone).thenReturn(true);
    when(() => options).thenReturn(testSessionOptions);
  }

  final _runtime = MockSessionRuntime();
  final _localMedia = FakeLocalMedia();
  final _roomMedia = FakeRoomMedia();
}

MockSessionRuntime sessionRuntimeMock(MockSessionController session) =>
    session._runtime;

FakeLocalMedia mockSessionLocalMedia(MockSessionController session) =>
    session._localMedia;

FakeRoomMedia mockSessionRoomMedia(MockSessionController session) =>
    session._roomMedia;

RoomState _createRoomState({RoomStatus status = RoomStatus.waitingRoom}) {
  return RoomState(
    keeper: 'keeper-1',
    nextSpeaker: const Omittable('user-2'),
    currentSpeaker: const Omittable('user-1'),
    status: status,
    turnState: TurnState.idle,
    sessionSlug: 'test-session',
    statusDetail: const RoomStateStatusDetailWaitingRoom(WaitingRoomDetail()),
    talkingOrder: const [],
    version: 1,
    roundNumber: 1,
  );
}

SessionRoomState _createSessionState({
  RoomStatus roomStatus = RoomStatus.waitingRoom,
}) {
  return SessionRoomState(
    connection: const ConnectionState(
      phase: SessionPhase.connected,
      state: RoomConnectionState.connected,
    ),
    participants: ParticipantsState(
      participants: [
        testParticipant('user-1'),
        testParticipant('user-2'),
        testParticipant('keeper-1'),
      ],
    ),

    turn: SessionTurnState(roomState: _createRoomState(status: roomStatus)),
  );
}

class FakeSessionControllerFixture {
  SessionRoomState mockState = _createSessionState();
  SessionDeviceController mockDevices = FakeSessionDeviceController();
  bool disconnectFromRoomCalled = false;
  bool isCurrentUserKeeperValue = false;
  SessionOptions mockOptions = testSessionOptions;
  Room? mockRoom;
  FakeLocalMedia mockLocalMedia = FakeLocalMedia();
  FakeRoomMedia mockRoomMedia = FakeRoomMedia();
  SessionTransport? mockTransport;
  bool mockShouldEnableMicrophone = true;
  SessionAdmissionService admission = FakeAdmissionService();
  Set<String> mediaRecipients = {};
  final receivedReactions = <(String, String)>[];
  late SessionChatService chat;
  late SessionReactionsService reactions;

  List<SessionChatMessage> get addedChatMessages => chat.messages;
}

class FakeSessionController implements SessionController {
  FakeSessionController({FakeSessionControllerFixture? fixture})
    : _fixture = fixture ?? FakeSessionControllerFixture() {
    _runtime = MockSessionRuntime();
    registerSessionRuntime(this, _runtime);
    _fixture.chat = SessionChatService(
      sessionSlug: _fixture.mockState.roomState.sessionSlug,
      transport: () => _transport,
      keeperIdentity: () => _fixture.mockState.roomState.keeper,
      isKeeper: isCurrentUserKeeper,
      isChatOpen: () => _fixture.mockState.roomState.status != RoomStatus.ended,
    );
    addTearDown(_fixture.chat.dispose);
    _fixture.reactions = SessionReactionsService(
      transport: () => _transport,
      hasKeeper: () => _fixture.mockState.hasKeeper,
      emit: (identity, emoji) async {
        _fixture.receivedReactions.add((identity, emoji));
        return true;
      },
      onError: (_, _) {},
    );
    addTearDown(_fixture.reactions.dispose);
    when(() => _runtime.factory).thenReturn(
      _FixtureTransportFactory(_fixture.mockLocalMedia, _fixture.mockRoomMedia),
    );
    when(() => _runtime.transport).thenAnswer((_) => _transport);
    when(() => _runtime.legacyRoom).thenAnswer((_) => _fixture.mockRoom);
    when(() => _runtime.chat).thenAnswer((_) => _fixture.chat);
    when(() => _runtime.reactions).thenAnswer((_) => _fixture.reactions);
    when(() => _runtime.admission).thenAnswer((_) => _fixture.admission);
    when(() => _runtime.session).thenReturn(null);
  }

  final FakeSessionControllerFixture _fixture;
  late final MockSessionRuntime _runtime;
  Room? _bridgedRoom;
  TestRoomTransport? _roomTransport;

  SessionTransport? get _transport {
    if (_fixture.mockTransport != null) return _fixture.mockTransport;
    final room = _fixture.mockRoom;
    if (room == null) return null;
    if (!identical(_bridgedRoom, room)) {
      _bridgedRoom = room;
      final value = TestRoomTransport(
        room,
        extraParticipants: () => _fixture.mockState.participantsList,
      );
      _roomTransport = value;
      addTearDown(value.dispose);
    }
    return _roomTransport;
  }

  @override
  bool shouldEnableMicrophone() =>
      _fixture.mockOptions.microphoneEnabled &&
      _fixture.mockShouldEnableMicrophone;

  @override
  SessionOptions get options => _fixture.mockOptions;

  @override
  SessionRoomState get state => _fixture.mockState;

  @override
  void applyRoomState(RoomState roomState) {
    _fixture.mockState = SessionRoomState(
      connection: _fixture.mockState.connection,
      participants: _fixture.mockState.participants,
      turn: SessionTurnState(roomState: roomState),
    );
  }

  @override
  Future<void> disconnectFromRoom() async {
    _fixture.disconnectFromRoomCalled = true;
  }

  @override
  void addSessionChatMessage(SessionChatMessage message) {
    _fixture.chat.add(message);
  }

  @override
  bool isCurrentUserKeeper() => _fixture.isCurrentUserKeeperValue;

  @override
  void markParticipantRemoved(RemoveReason reason) {}

  @override
  void updateAdmittedMediaRecipients(Set<String> identities) {
    _fixture.mediaRecipients = Set.of(identities);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAdmissionService extends Fake implements SessionAdmissionService {
  @override
  Future<void> close() async {}

  @override
  Future<void> disconnect() async {}

  @override
  bool get approvalRequired => true;

  @override
  bool get mounted => true;

  @override
  void setApprovalRequired(bool value) {}

  Future<void> Function(String)? onRevoke;
  @override
  bool get busy => false;
  @override
  Set<String> get unresolvedRemovals => const {};
  @override
  Set<String> get admittedIdentities => const {};
  @override
  String? get error => null;
  @override
  String? get recoveryError => null;
  @override
  bool get hasCorruptRemovalJournal => false;
  @override
  KeeperAdmissionController? get keeperController => null;
  @override
  void addListener(void Function() listener) {}
  @override
  void removeListener(void Function() listener) {}
  @override
  void requireRemovalReady() {
    if (onRevoke == null) throw StateError('Admission is not ready');
  }

  @override
  Future<PreparedAdmissionRemoval> prepareRemoval(String identity) async {
    requireRemovalReady();
    return PreparedAdmissionRemoval(
      commit: () => revokeRemovedParticipant(identity),
      reject: () async {},
      unknown: () async {},
    );
  }

  @override
  Future<void> revokeRemovedParticipant(String identity) async {
    await onRevoke!(identity);
  }
}
