import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import '../../auth/controllers/auth_controller_mock.dart';
import 'media/test_participants.dart';

class TestAdmittedSessionParticipantIdentities
    extends AdmittedSessionParticipantIdentities {
  TestAdmittedSessionParticipantIdentities(this.identities);

  final Set<String> identities;

  @override
  Set<String> build() => Set.unmodifiable(identities);
}

AuthState testAuthenticatedState({
  String? slug = 'user-1',
  String email = 'test@test.com',
  String name = 'Test User',
  bool isStaff = false,
}) {
  return AuthState.authenticated(
    user: UserSchema(
      email: email,
      name: Omittable(name),
      slug: slug == null ? const Omittable.absent() : Omittable(slug),
      profileAvatarType: ProfileAvatarTypeEnum.td,
      circleCount: 0,
      dateCreated: DateTime.utc(2024),
      isStaff: isStaff,
    ),
  );
}

SessionDetailSchema testSessionEvent({
  String slug = 'test-session',
  String title = 'Test session',
  DateTime? start,
  int duration = 60,
  bool ended = false,
}) {
  return SessionDetailSchema(
    slug: slug,
    title: title,
    space: MobileSpaceDetailSchema(
      slug: 'test-space',
      title: 'Test Space',
      imageLink: null,
      shortDescription: 'A test space.',
      content: '',
      author: PublicUserSchema(
        profileAvatarType: ProfileAvatarTypeEnum.td,
        dateCreated: DateTime.utc(2024),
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
    start: start ?? DateTime.utc(2024, 6, 1),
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

SessionOptions testSessionOptions({String sessionSlug = 'test-session'}) =>
    SessionOptions(
      sessionSlug: sessionSlug,
      token: 'test-token',
      cameraEnabled: false,
      microphoneEnabled: false,
      speakerEnabled: true,
      cameraOptions: SessionController.defaultCameraCaptureOptions,
    );

SessionRoomState testSessionRoomState({
  RoomStatus status = RoomStatus.active,
  TurnState turnState = TurnState.idle,
  String keeper = 'keeper-1',
  String currentSpeaker = 'speaker-1',
  String? nextSpeaker = 'user-2',
  String sessionSlug = 'test-session',
  RoomState? roomState,
  List<String> talkingOrder = const [],
  List<ParticipantInfo>? participants,
  RoomConnectionState connectionState = RoomConnectionState.connected,
  SessionPhase phase = SessionPhase.connected,
  bool isReconnecting = false,
  DateTime? turnStartedAt,
}) {
  final statusDetail = switch (status) {
    RoomStatus.waitingRoom => const RoomStateStatusDetailWaitingRoom(
      WaitingRoomDetail(),
    ),
    RoomStatus.ended => const RoomStateStatusDetailEnded(
      EndedDetail(reason: EndReason.keeperEnded),
    ),
    _ => const RoomStateStatusDetailActive(ActiveDetail()),
  };
  final defaultParticipants = <String, ParticipantInfo>{
    'user-1': testParticipant('user-1', name: 'User One'),
    'user-2': testParticipant('user-2', name: 'User Two'),
    if (currentSpeaker.isNotEmpty)
      currentSpeaker: testParticipant(currentSpeaker, name: 'Current Speaker'),
    keeper: testParticipant(keeper, name: 'The Keeper'),
  }.values.toList();

  return SessionRoomState(
    connection: ConnectionState(
      phase: phase,
      state: connectionState,
      isReconnecting: isReconnecting,
    ),
    participants: ParticipantsState(
      participants: participants ?? defaultParticipants,
    ),
    turn: SessionTurnState(
      roomState:
          roomState ??
          RoomState(
            keeper: keeper,
            nextSpeaker: Omittable(nextSpeaker ?? ''),
            currentSpeaker: Omittable(currentSpeaker),
            status: status,
            turnState: turnState,
            sessionSlug: sessionSlug,
            statusDetail: statusDetail,
            talkingOrder: talkingOrder,
            version: 1,
            roundNumber: 1,
          ),
    ),
    turnStartedAt: turnStartedAt,
  );
}

SessionChatMessage testSessionMessage({
  required String id,
  required String message,
  bool sender = false,
  int timestamp = 0,
  ParticipantInfo? participant,
  String? recipientIdentity,
}) => SessionChatMessage(
  id: id,
  sender: sender,
  message: message,
  timestamp: timestamp,
  participant: participant,
  recipientIdentity: recipientIdentity,
);

MediaDeviceInfo testMediaDevice({
  String id = 'test-device',
  String label = 'Test device',
  MediaDeviceKind kind = MediaDeviceKind.audioOutput,
  String? groupId,
}) => MediaDeviceInfo(id: id, label: label, kind: kind, groupId: groupId);

List<Override> sessionTestOverrides({
  required SessionController session,
  required SessionRoomState state,
  String currentUserSlug = 'user-1',
  AuthState? authState,
  bool? isKeeper,
  Set<String>? admittedIdentities,
  Override? currentSessionStateOverride,
}) {
  final identities = <String>{
    state.roomState.keeper,
    ...(admittedIdentities ??
        state.participantsList.map((participant) => participant.identity)),
  };

  return [
    authControllerProvider.overrideWith(
      () => FakeAuthController(
        authState ?? testAuthenticatedState(slug: currentUserSlug),
      ),
    ),
    currentSessionProvider.overrideWith((ref) => session),
    currentSessionStateOverride ??
        currentSessionStateProvider.overrideWithValue(state),
    admittedSessionParticipantIdentitiesProvider.overrideWith(
      () => TestAdmittedSessionParticipantIdentities(identities),
    ),
    if (isKeeper != null)
      isCurrentUserKeeperProvider.overrideWith((ref) => isKeeper),
  ];
}
