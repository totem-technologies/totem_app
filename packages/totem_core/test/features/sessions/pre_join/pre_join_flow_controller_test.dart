import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, SessionOptions;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/permissions/adapters/media_permission_adapter.dart';

import 'package:totem_core/features/permissions/platform_info.dart';

import 'package:totem_core/features/sessions/admission/server_participant_admission.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_flow_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/repositories/participant_admission_repository.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../../../setup.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../livekit_mocks.dart';

const _slug = 'pre-join-flow-test';
final _defaultTime = DateTime(2024);

SessionDetailSchema _event({String? keeperSlug, DateTime? start}) =>
    SessionDetailSchema(
      slug: _slug,
      title: 'Test session',
      space: MobileSpaceDetailSchema(
        slug: 'test-space',
        title: 'Test Space',
        imageLink: null,
        shortDescription: 'A test space.',
        content: '',
        author: PublicUserSchema(
          slug: Omittable(keeperSlug),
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
      duration: 60,
      start: start ?? _defaultTime,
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

class _TrackFactory extends PreJoinPreviewTrackFactory {
  final videoTracks = <MockPreJoinLocalVideoTrack>[];
  final audioTracks = <MockPreJoinLocalAudioTrack>[];

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    final track = MockPreJoinLocalVideoTrack();
    videoTracks.add(track);
    return track;
  }

  @override
  Future<LocalAudioTrack?> createAudioTrack() async {
    final track = MockPreJoinLocalAudioTrack();
    audioTracks.add(track);
    return track;
  }
}

class _DelayedTrackFactory extends _TrackFactory {
  final started = Completer<void>();
  final gate = Completer<void>();

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions options,
  ) async {
    started.complete();
    await gate.future;
    return await super.createVideoTrack(options);
  }
}

class _UnavailableTrackFactory extends PreJoinPreviewTrackFactory {
  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) => throw Exception('NotFoundError: no camera is available');

  @override
  Future<LocalAudioTrack?> createAudioTrack() =>
      throw Exception('Audio engine returned error code: -9001');
}

class _RuntimeOwnership extends Mock implements SessionRuntime {
  ServerParticipantAdmission? admission;

  @override
  ServerParticipantAdmission? get serverAdmission => admission;
}

class _SuccessfulSessionController extends SessionController {
  final _RuntimeOwnership ownership = _RuntimeOwnership();

  @override
  SessionRuntime get runtime => ownership;
  static SessionJoinMedia? receivedMedia;
  static Room? activatedRoom;
  static int activationCalls = 0;
  static ServerParticipantAdmission? receivedServerAdmission;
  static Completer<SessionJoinResult>? activationGate;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
    ServerParticipantAdmission? serverAdmission,
  }) async {
    receivedMedia = joinMedia;
    activatedRoom = room;
    receivedServerAdmission = serverAdmission;
    ownership.admission = serverAdmission;
    activationCalls++;
    return await activationGate?.future ?? SessionJoinResult.success;
  }
}

class _ResettableSessionController extends _SuccessfulSessionController {
  int resets = 0;
  Completer<void>? resetGate;

  @override
  Future<void> sendAdmissionJoined(AdmissionRequest request) {
    receivedRequest = request;
    return receiptGate.future;
  }

  @override
  Future<bool> resetAfterFailedJoin() async {
    resets++;
    await resetGate?.future;
    return true;
  }
}

class _PendingReceiptSessionController extends _SuccessfulSessionController {
  static _PendingReceiptMessagingController? receiptMessaging;

  @override
  SessionMessagingController get messaging => receiptMessaging!;
}

class _RetryableSessionController extends SessionController {
  static int resets = 0;
  static Completer<void>? resetStarted;
  static Completer<void>? resetGate;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) async =>
      SessionJoinResult.retryableFailure;

  @override
  Future<bool> resetAfterFailedJoin() async {
    resets++;
    resetStarted?.complete();
    await resetGate?.future;
    return true;
  }
}

class _FailureReceiptMessaging extends SessionMessagingController {
  final requests = <AdmissionRequest>[];
  final joinedRequests = <AdmissionRequest>[];
  Completer<void>? finished;
  Completer<void>? gate;

  @override
  Future<void> sendAdmissionJoined(AdmissionRequest request) async {
    joinedRequests.add(request);
    finished?.complete();
  }

  @override
  Future<void> sendAdmissionJoinFailed(AdmissionRequest request) {
    requests.add(request);
    _FailureReceiptSession.events.add('failure receipt');
    return gate?.future ?? Future<void>.value();
  }
}

class _FailureReceiptSession extends _RetryableSessionController {
  static late _FailureReceiptMessaging receiptMessaging;
  static SessionJoinResult result = SessionJoinResult.retryableFailure;
  static bool throwActivation = false;
  static bool throwReset = false;
  static final events = <String>[];
  Room? adoptedRoom;
  @override
  Room? get room => adoptedRoom;
  @override
  SessionMessagingController get messaging => receiptMessaging;
  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
  }) async {
    adoptedRoom = room;
    if (throwActivation) throw StateError('activation failed');
    return result;
  }

  @override
  Future<bool> resetAfterFailedJoin() async {
    events.add('reset');
    if (throwReset) throw StateError('reset failed');
    return true;
  }
}

class _PendingActivationSession extends _FailureReceiptSession {
  static late Completer<void> started;
  static late Completer<SessionJoinResult> gate;

  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
  }) {
    adoptedRoom = room;
    started.complete();
    return gate.future;
  }

  @override
  Future<bool> resetAfterFailedJoin() async {
    final applied = await super.resetAfterFailedJoin();
    _FailureReceiptSession.receiptMessaging.finished?.complete();
    return applied;
  }
}

class _FatalSessionController extends _RetryableSessionController {
  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
  }) async {
    joinMedia?.onBeforeDispose?.call();
    await JoinMediaOwner().retain(joinMedia).dispose();
    await room.disconnect();
    await room.dispose();
    return SessionJoinResult.fatalFailure;
  }
}

class _AdmissionTransport extends LiveKitAdmissionTransport {
  _AdmissionTransport(super.room);

  final eventsController = StreamController<AdmissionEvent>.broadcast(
    sync: true,
  );
  AdmissionRequest? request;
  bool disposed = false;
  bool ended = false;
  bool endWhenRequestSent = false;
  bool keepEventsOpenAfterDispose = false;
  Completer<void>? cancelSendGate;
  int cancelSends = 0;
  void Function(AdmissionPacket)? onSend;

  @override
  bool get hasEnded => ended;

  void end() {
    ended = true;
    eventsController.add(const AdmissionRoomEnded());
  }

  void fail() => eventsController.add(const AdmissionRoomDisconnected(null));

  @override
  String get localIdentity => 'guest';

  @override
  bool isPresent(String identity) => true;

  @override
  Stream<AdmissionEvent> get events => eventsController.stream;

  @override
  Future<void> send(AdmissionPacket packet) async {
    onSend?.call(packet);
    if (packet is AdmissionRequest) {
      request = packet;
      if (endWhenRequestSent) end();
    } else if (packet is AdmissionCancel) {
      cancelSends++;
      await cancelSendGate?.future;
    }
  }

  void decide(
    bool approved, {
    bool isReturningParticipant = false,
    bool? sessionStartedAtAdmission,
  }) {
    final packet = request!;
    eventsController.add(
      AdmissionPacketReceived(
        AdmissionDecision(
          id: packet.id,
          senderIdentity: packet.recipientIdentity,
          recipientIdentity: packet.senderIdentity,
          expiresAt: packet.expiresAt,
          approved: approved,
          isReturningParticipant: isReturningParticipant,
          sessionStartedAtAdmission: sessionStartedAtAdmission,
        ),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    if (!keepEventsOpenAfterDispose) await eventsController.close();
    disposed = true;
  }
}

class _AdmissionRoom extends Room {
  bool disconnected = false;
  bool disposed = false;
  bool throwOnDisconnect = false;
  bool throwOnDispose = false;

  @override
  Future<void> disconnect() async {
    disconnected = true;
    if (throwOnDisconnect) throw StateError('Admission room disconnect failed');
  }

  @override
  Future<bool> dispose() async {
    disposed = true;
    if (throwOnDispose) throw StateError('Admission room dispose failed');
    return await super.dispose();
  }
}

class _DefaultFlow extends PreJoinFlowController {
  @override
  DateTime now() => _defaultTime;
}

class _AdmissionFlow extends _DefaultFlow {
  static int connections = 0;
  static Completer<void>? connectionStarted;
  static Completer<void>? connectionGate;
  static bool failConnection = false;
  @override
  Room createAdmissionRoom() => _AdmissionRoom();

  @override
  Future<void> connectAdmissionRoom(Room room, String token) async {
    connections++;
    connectionStarted?.complete();
    await connectionGate?.future;
    if (failConnection) throw StateError('connection failed');
  }
}

AdmissionJoinState _serverInitial({bool admitted = false}) =>
    AdmissionJoinState.fromJson({
      'request_id': 'request',
      'attempt_id': 'attempt',
      'status': 'pending',
      'durable_state': 'pending',
      'approval_required': true,
      'expires_at': _defaultTime
          .add(const Duration(minutes: 10))
          .toIso8601String(),
      'permissions': admitted ? 'admitted' : 'waiting',
      'permission_sync': 'pending',
      'revision': 1,
      'observed_at': _defaultTime.toIso8601String(),
      'readiness': const {'state': 'waiting_for_approval'},
    });

AdmissionMeSnapshot _serverSnapshot(String status, {bool returning = false}) =>
    AdmissionMeSnapshot.fromJson({
      'session_slug': _slug,
      'keeper': 'keeper',
      'room_version': 1,
      'room_state': _sessionState.turn.roomState.toJson(),
      'room_status': 'active',
      'approval_required': true,
      'settings_revision': 1,
      'version': status == 'pending' ? 1 : 2,
      'observed_at': _defaultTime.toIso8601String(),
      'admitted_count': 0,
      'activated_count': 0,
      'pending_count': 1,
      'readiness': switch (status) {
        'approved' => {'state': 'ready_to_activate'},
        'activated' => {'state': 'activated'},
        'revoked' => {
          'state': 'requires_new_attempt',
          'reason': 'request_revoked',
        },
        'declined' || 'cancelled' => {
          'state': 'requires_new_attempt',
          'reason': 'request_$status',
        },
        _ => {'state': 'waiting_for_approval', 'reason': 'approval_required'},
      },
      'me': {
        'identity': 'guest',
        'user': {
          'profile_avatar_type': 'boring',
          'date_created': _defaultTime.toIso8601String(),
        },
        'admission_state': status == 'approved' || status == 'activated'
            ? 'admitted'
            : 'none',
        'admission_version': 1,
        'request_id': 'request',
        'attempt_id': 'attempt',
        'attempt_version': status == 'pending' ? 1 : 2,
        'status': status,
        'connection_state': 'connected',
        'eligible': true,
        'returning': returning,
        'session_started': returning,
        'late_arrival': false,
        'permission_status': 'applied',
        'permission_revision': 1,
        'applied_permission_revision': 1,
      },
    });

class _ServerRepository implements ParticipantAdmissionRepository {
  AdmissionMeSnapshot current = _serverSnapshot('pending');
  Completer<AdmissionMeSnapshot>? waiting;
  int activations = 0;
  Completer<AdmissionMeSnapshot>? activationWaiting;
  AdmissionMeSnapshot? activationResponse;
  int cancellations = 0;
  int reads = 0;

  @override
  Future<AdmissionMeSnapshot> request({
    required String sessionSlug,
    required String requestId,
    required String attemptId,
    bool connected = false,
  }) async => current;

  @override
  Future<AdmissionMeSnapshot> me({required String sessionSlug}) {
    reads++;
    return waiting?.future ?? Future.value(current);
  }

  @override
  Future<AdmissionMeSnapshot> activated({
    required String sessionSlug,
    required AttemptReceiptInput receipt,
  }) async {
    activations++;
    return await activationWaiting?.future ??
        activationResponse ??
        _serverSnapshot('activated');
  }

  @override
  Future<AdmissionMeSnapshot> cancel({
    required String sessionSlug,
    required AttemptReceiptInput receipt,
  }) async {
    cancellations++;
    return _serverSnapshot('cancelled');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ServerConnection implements ServerAdmissionConnection {
  final events = StreamController<ServerAdmissionConnectionEvent>.broadcast(
    sync: true,
  );
  bool disposed = false;
  @override
  bool isConnected = true;
  @override
  bool hasMediaPermissions = false;
  @override
  String localSid = 'sid';
  @override
  bool isPresent(String identity) => true;
  @override
  Stream<ServerAdmissionConnectionEvent> get admissionEvents => events.stream;
  @override
  Future<void> dispose() {
    disposed = true;
    return events.close();
  }
}

class _ServerFlow extends _AdmissionFlow {
  _ServerFlow(this.repository, this.connection);
  final _ServerRepository repository;
  final _ServerConnection connection;
  ServerParticipantAdmission? admission;
  Room? admissionRoom;

  @override
  ServerParticipantAdmission createServerAdmission(
    Room room,
    AdmissionJoinState initial,
  ) {
    admissionRoom = room;
    return admission = ServerParticipantAdmission(
      repository: repository,
      sessionSlug: _slug,
      initial: initial,
      connection: connection,
      now: () => _defaultTime,
    );
  }
}

ProviderContainer _container({
  required PreJoinPreviewTrackFactory factory,
  required JoinResponse response,
  required ValueGetter<SessionController> sessionController,
  Future<JoinResponse> Function()? getToken,

  SessionOptions sessionOptions = _options,
  bool Function()? shouldFailPrecache,
  String? keeperSlug,
  DateTime? sessionStart,
  String userSlug = 'guest',
  PreJoinFlowController Function()? flowController,
  Future<void>? precacheGate,
  bool stableSession = false,
  ParticipantAdmissionRepository? admissionRepository,
}) {
  return ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        platformInfoProvider.overrideWithValue(
          const WebPlatform(browser: WebBrowser.chrome, os: HostOs.macos),
        ),
        mediaPermissionAdapterProvider.overrideWithValue(
          FakeMediaPermissionAdapter(),
        ),
        preJoinPreviewTrackFactoryProvider.overrideWithValue(factory),
        if (admissionRepository != null)
          participantAdmissionRepositoryProvider.overrideWith(
            (_) => admissionRepository,
          ),

        sessionTokenProvider(
          _slug,
        ).overrideWith((_) => getToken?.call() ?? Future.value(response)),
        if (stableSession) ...[
          sessionProvider(_slug).overrideWithValue(
            AsyncData(
              _event(keeperSlug: keeperSlug ?? userSlug, start: sessionStart),
            ),
          ),
          roomStateProvider(
            _slug,
          ).overrideWith((_) async => _sessionState.roomState),
        ] else
          sessionProvider(_slug).overrideWith((_) async {
            await precacheGate;
            if (shouldFailPrecache?.call() ?? false) {
              throw StateError('Precache failed');
            }
            return _event(
              keeperSlug: keeperSlug ?? userSlug,
              start: sessionStart,
            );
          }),
        sessionControllerProvider(
          sessionOptions,
        ).overrideWith(sessionController),
        preJoinFlowControllerProvider(
          _slug,
        ).overrideWith(flowController ?? _DefaultFlow.new),
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(
              user: UserSchema(
                email: 'guest@example.com',
                slug: Omittable(userSlug),
                name: const Omittable('Guest'),
                profileAvatarType: ProfileAvatarTypeEnum.td,
                circleCount: 0,
                dateCreated: DateTime(2024),
              ),
            ),
          ),
        ),
      ],
    )
    ..listen(
      preJoinMediaControllerProvider(_slug),
      (_, _) {},
      fireImmediately: true,
    )
    ..listen(
      preJoinFlowControllerProvider(_slug),
      (_, _) {},
      fireImmediately: true,
    );
}

Future<void> _waitForMedia(ProviderContainer container) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    if (container
        .read(preJoinMediaControllerProvider(_slug))
        .initializationComplete) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
  }
  throw StateError('Media did not initialize');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupAppConfig);

  group('server admission', () {
    for (final reason in [
      'request_cancelled',
      'request_expired',
      'request_failed',
      'request_declined',
      'request_revoked',
      'request_permanently_declined',
      'request_superseded',
      'future_reason',
    ]) {
      test(
        'terminal join recovery checks readiness $reason before asking for confirmation',
        () async {
          final repository = _ServerRepository()
            ..current = _serverSnapshot('cancelled').copyWith(
              readiness: AdmissionReadiness(
                state: ReadinessState.requiresNewAttempt,
                reason: Omittable(ReadinessReason.fromJson(reason)),
              ),
            );
          final flow = _ServerFlow(repository, _ServerConnection());
          var calls = 0;
          final container = _container(
            factory: _TrackFactory(),
            response: JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
              admission: Omittable(_serverInitial()),
            ),
            sessionController: _SuccessfulSessionController.new,
            flowController: () => flow,
            admissionRepository: repository,
            getToken: () async {
              calls++;
              if (calls > 1) throw StateError('uncertain fresh join');
              throw const ApiError<JoinResponse, RoomErrorResponse>(
                statusCode: 403,
                error: RoomErrorResponse(
                  code: ErrorCode.notJoinable,
                  message: 'Invalid attempt',
                  detail: Omittable('invalid_attempt'),
                ),
              );
            },
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final operation = container.read(joinOperationProvider(_slug));
          final originalId = operation.id;
          final outcome = await flow.requestJoin();
          final recoverable = [
            'request_cancelled',
            'request_expired',
            'request_failed',
          ].contains(reason);
          expect(
            outcome,
            recoverable
                ? PreJoinJoinOutcome.newAttemptConfirmationRequired
                : PreJoinJoinOutcome.retryableFailure,
          );
          expect(operation.id, originalId);
          expect(operation.fresh, false);
          expect(repository.reads, 1);
          expect(calls, 1);
          if (recoverable) {
            expect(
              await flow.requestJoin(replaceExistingSession: true),
              PreJoinJoinOutcome.retryableFailure,
            );
            expect(operation.id, isNot(originalId));
            expect(operation.fresh, true);
            final freshId = operation.id;
            expect(
              await flow.requestJoin(),
              PreJoinJoinOutcome.retryableFailure,
            );
            expect(operation.id, freshId);
          }
        },
      );
    }

    test(
      'unavailable readiness does not start a fresh attempt and can be retried',
      () async {
        final repository = _ServerRepository()
          ..current = _serverSnapshot('cancelled')
          ..waiting = Completer<AdmissionMeSnapshot>();
        final flow = _ServerFlow(repository, _ServerConnection());
        final container = _container(
          factory: _TrackFactory(),
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: _SuccessfulSessionController.new,
          flowController: () => flow,
          admissionRepository: repository,
          getToken: () async =>
              throw const ApiError<JoinResponse, RoomErrorResponse>(
                statusCode: 403,
                error: RoomErrorResponse(
                  code: ErrorCode.notJoinable,
                  message: 'Invalid attempt',
                  detail: Omittable('invalid_attempt'),
                ),
              ),
        );
        addTearDown(container.dispose);
        await _waitForMedia(container);
        final operation = container.read(joinOperationProvider(_slug));
        final originalId = operation.id;
        final joining = flow.requestJoin();
        await pumpEventQueue();
        repository.waiting!.completeError(StateError('snapshot unavailable'));
        expect(await joining, PreJoinJoinOutcome.retryableFailure);
        expect(operation.fresh, false);
        expect(operation.id, originalId);
        repository.waiting = null;
        expect(
          await flow.requestJoin(),
          PreJoinJoinOutcome.newAttemptConfirmationRequired,
        );
        expect(operation.id, originalId);
      },
    );

    test(
      'replacement is fresh only after confirmation and remains stable on retry',
      () async {
        final flow = _ServerFlow(_ServerRepository(), _ServerConnection());
        final response = JoinResponse(
          token: 'token',
          isAlreadyPresent: true,
          admission: Omittable(_serverInitial()),
        );
        var calls = 0;
        final container = _container(
          factory: _TrackFactory(),
          response: response,
          sessionController: _SuccessfulSessionController.new,
          flowController: () => flow,
          getToken: () async {
            if (++calls > 1) throw StateError('uncertain join');
            return response;
          },
        );
        addTearDown(container.dispose);
        await _waitForMedia(container);
        expect(
          await flow.requestJoin(),
          PreJoinJoinOutcome.confirmationRequired,
        );
        final operation = container.read(joinOperationProvider(_slug));
        final initialId = operation.id;
        expect(operation.fresh, false);
        expect(
          await flow.requestJoin(replaceExistingSession: true),
          PreJoinJoinOutcome.retryableFailure,
        );
        final replacementId = operation.id;
        expect(replacementId, isNot(initialId));
        expect(operation.fresh, true);
        expect(await flow.requestJoin(), PreJoinJoinOutcome.retryableFailure);
        expect(operation.id, replacementId);
        expect(operation.fresh, true);
      },
    );

    for (final admission in [
      const Omittable<AdmissionJoinState?>.absent(),
      const Omittable<AdmissionJoinState?>(null),
      Omittable<AdmissionJoinState?>(
        _serverInitial().copyWith(
          readiness: AdmissionReadiness(
            state: ReadinessState.fromJson('future_state'),
          ),
        ),
      ),
      for (final status in ['future_status', 'declined', 'expired'])
        Omittable<AdmissionJoinState?>(
          AdmissionJoinState(
            requestId: 'request-1',
            attemptId: 'attempt-1',
            status: AdmissionJoinStateStatus.fromJson(status),
            durableState: AdmissionJoinStateDurableState.none,
            approvalRequired: true,
            expiresAt: DateTime(2025),
            permissions: AdmissionJoinStatePermissions.fromJson('waiting'),
            permissionSync: AdmissionJoinStatePermissionSync.pending,
            revision: 1,
            observedAt: DateTime(2025),
            readiness: const AdmissionReadiness(
              state: ReadinessState.waitingForApproval,
            ),
          ),
        ),
      Omittable<AdmissionJoinState?>(
        AdmissionJoinState(
          requestId: 'request-1',
          attemptId: 'attempt-1',
          status: AdmissionJoinStateStatus.pending,
          durableState: AdmissionJoinStateDurableState.none,
          approvalRequired: true,
          expiresAt: DateTime(2025),
          permissions: AdmissionJoinStatePermissions.fromJson('unsupported'),
          permissionSync: AdmissionJoinStatePermissionSync.pending,
          revision: 1,
          observedAt: DateTime(2025),
          readiness: const AdmissionReadiness(
            state: ReadinessState.waitingForApproval,
          ),
        ),
      ),
    ]) {
      test(
        'rejects missing or unsupported admission before connecting',
        () async {
          final flow = _ServerFlow(_ServerRepository(), _ServerConnection());
          _AdmissionFlow.connections = 0;
          final container = _container(
            factory: _TrackFactory(),
            response: JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
              admission: admission,
            ),
            sessionController: _SuccessfulSessionController.new,
            flowController: () => flow,
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          check(
            await flow.requestJoin(),
          ).equals(PreJoinJoinOutcome.retryableFailure);
          check(_AdmissionFlow.connections).equals(0);
          check(
            container.read(preJoinFlowControllerProvider(_slug)).error,
          ).isNotNull();
        },
      );
    }

    const serverOptions = SessionOptions(
      sessionSlug: _slug,
      token: 'token',
      cameraEnabled: true,
      microphoneEnabled: true,
      speakerEnabled: true,
      cameraOptions: SessionController.defaultCameraCaptureOptions,
    );

    test(
      'admitted profile stays joining while authorization is confirmed',
      () async {
        final repository = _ServerRepository();
        final connection = _ServerConnection();
        final flow = _ServerFlow(repository, connection);
        _SuccessfulSessionController.activationCalls = 0;
        final container = _container(
          factory: _TrackFactory(),
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial(admitted: true)),
          ),
          sessionController: _SuccessfulSessionController.new,
          sessionOptions: serverOptions,
          flowController: () => flow,
        );
        addTearDown(() async {
          container.dispose();
          await pumpEventQueue();
          await flow.admission?.dispose();
        });
        await _waitForMedia(container);
        await flow.requestJoin();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joining);
        check(_SuccessfulSessionController.activationCalls).equals(0);
        repository.current = _serverSnapshot('approved');
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joining);
        check(_SuccessfulSessionController.activationCalls).equals(0);
      },
    );

    test(
      'approval waits for permissions and transfers the connected room and preview once',
      () async {
        final factory = _TrackFactory();
        final repository = _ServerRepository();
        final connection = _ServerConnection();
        final flow = _ServerFlow(repository, connection);
        _AdmissionFlow.connections = 0;
        _SuccessfulSessionController.activationCalls = 0;

        _SuccessfulSessionController.activationGate =
            Completer<SessionJoinResult>();
        final container = _container(
          factory: factory,
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: _SuccessfulSessionController.new,
          sessionOptions: serverOptions,
          flowController: () => flow,
        );
        addTearDown(() async {
          container.dispose();
          await flow.admission?.dispose();
          _SuccessfulSessionController.activationGate = null;
        });
        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        repository.current = _serverSnapshot('approved', returning: true);
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.pending);
        check(_SuccessfulSessionController.activationCalls).equals(0);
        check(repository.activations).equals(0);

        connection.hasMediaPermissions = true;
        connection.events.add(
          ServerAdmissionConnectionEvent.permissionsChanged,
        );
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(_SuccessfulSessionController.activationCalls).equals(1);
        check(
          identical(
            _SuccessfulSessionController.activatedRoom,
            flow.admissionRoom,
          ),
        ).isTrue();
        check(
          identical(
            _SuccessfulSessionController.receivedServerAdmission,
            flow.admission,
          ),
        ).isTrue();
        check(
          _SuccessfulSessionController.receivedMedia?.cameraTrack,
        ).equals(factory.videoTracks.single);
        check(
          _SuccessfulSessionController.receivedMedia?.microphoneTrack,
        ).equals(factory.audioTracks.single);
        check(_AdmissionFlow.connections).equals(1);

        check(factory.videoTracks.length).equals(1);
        check(factory.audioTracks.length).equals(1);
        check(repository.activations).equals(0);
        _SuccessfulSessionController.activationGate!.complete(
          SessionJoinResult.success,
        );
        await pumpEventQueue();
        check(repository.activations).equals(1);
        final state = container.read(preJoinFlowControllerProvider(_slug));
        check(state.phase).equals(PreJoinFlowPhase.joined);
        check(state.isReturningParticipant).isTrue();
        check(state.sessionStartedAtAdmission).equals(true);
      },
    );

    test(
      'return to pre-join restores preview and permits a new server join',
      () async {
        final factory = _TrackFactory();
        final repository = _ServerRepository();
        final connection = _ServerConnection()..hasMediaPermissions = true;
        final flow = _ServerFlow(repository, connection);
        final session = _ResettableSessionController()
          ..resetGate = Completer<void>();
        _AdmissionFlow.connections = 0;
        _SuccessfulSessionController.activationCalls = 0;
        final container = _container(
          factory: factory,
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: () => session,
          sessionOptions: serverOptions,
          flowController: () => flow,
        );
        ServerParticipantAdmission? firstAdmission;
        addTearDown(() async {
          container.dispose();
          await firstAdmission?.dispose();
          await flow.admission?.dispose();
        });

        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        repository.current = _serverSnapshot('approved');
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joined);
        check(
          container.read(preJoinMediaControllerProvider(_slug)).transferred,
        ).isTrue();
        firstAdmission = flow.admission;

        final returning = flow.returnToPreJoin();
        await pumpEventQueue();
        await flow.returnToPreJoin();
        check(session.resets).equals(1);
        check(factory.videoTracks.length).equals(1);
        check(factory.audioTracks.length).equals(1);
        session.resetGate!.complete();
        await returning;

        final state = container.read(preJoinFlowControllerProvider(_slug));
        final media = container.read(preJoinMediaControllerProvider(_slug));
        check(state.phase).equals(PreJoinFlowPhase.idle);
        check(state.sessionOptions).isNull();
        check(media.transferred).isFalse();
        check(factory.videoTracks.length).equals(2);
        check(factory.audioTracks.length).equals(2);
        check(media.camera.track).equals(factory.videoTracks.last);
        check(media.microphone.track).equals(factory.audioTracks.last);

        repository.current = _serverSnapshot('pending');
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        check(_AdmissionFlow.connections).equals(2);
        repository.current = _serverSnapshot('approved');
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joined);
        check(_SuccessfulSessionController.activationCalls).equals(2);
        check(
          _SuccessfulSessionController.receivedMedia?.cameraTrack,
        ).equals(factory.videoTracks.last);
        check(
          _SuccessfulSessionController.receivedMedia?.microphoneTrack,
        ).equals(factory.audioTracks.last);
        check(session.resets).equals(1);
      },
    );

    test(
      'permission and notification during an HTTP approval join only once',
      () async {
        final repository = _ServerRepository();
        final connection = _ServerConnection();
        final flow = _ServerFlow(repository, connection);
        _AdmissionFlow.connections = 0;
        _SuccessfulSessionController.activationCalls = 0;
        final container = _container(
          factory: _TrackFactory(),
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: _SuccessfulSessionController.new,
          sessionOptions: serverOptions,
          flowController: () => flow,
        );
        addTearDown(() async {
          container.dispose();
          await flow.admission?.dispose();
        });
        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        repository.waiting = Completer<AdmissionMeSnapshot>();
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        connection.hasMediaPermissions = true;
        connection.events.add(
          ServerAdmissionConnectionEvent.permissionsChanged,
        );
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        check(repository.reads).equals(1);
        check(_SuccessfulSessionController.activationCalls).equals(0);
        repository.current = _serverSnapshot('approved');
        repository.waiting!.complete(repository.current);
        await pumpEventQueue();
        check(_SuccessfulSessionController.activationCalls).equals(1);
        check(repository.activations).equals(1);
        check(_AdmissionFlow.connections).equals(1);
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joined);
      },
    );

    test(
      'a transient activation receipt failure preserves the session until retry succeeds',
      () async {
        final repository = _ServerRepository()
          ..activationWaiting = Completer<AdmissionMeSnapshot>();
        final connection = _ServerConnection()..hasMediaPermissions = true;
        final flow = _ServerFlow(repository, connection);
        final session = _ResettableSessionController();
        final container = _container(
          factory: _TrackFactory(),
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: () => session,
          sessionOptions: serverOptions,
          flowController: () => flow,
        );
        addTearDown(() async {
          container.dispose();
          await flow.admission?.dispose();
        });
        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        repository.current = _serverSnapshot('approved');
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        repository.activationWaiting!.completeError(
          Exception('network failure'),
        );
        repository.activationWaiting = null;
        await pumpEventQueue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.pending);
        check(
          container.read(preJoinFlowControllerProvider(_slug)).error,
        ).isNotNull();
        check(session.resets).equals(0);
        check(connection.disposed).isFalse();
        check(
          _SuccessfulSessionController.activatedRoom,
        ).equals(flow.admissionRoom);
        final media = _SuccessfulSessionController.receivedMedia;
        final activationCalls = _SuccessfulSessionController.activationCalls;

        await flow.admission!.refresh(confirm: true);
        await pumpEventQueue();
        check(repository.activations).equals(2);
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.joined);
        check(session.resets).equals(0);
        check(
          _SuccessfulSessionController.activationCalls,
        ).equals(activationCalls);
        check(_SuccessfulSessionController.receivedMedia).equals(media);
        check(
          container.read(preJoinFlowControllerProvider(_slug)).error,
        ).isNull();
      },
    );

    test('receipt must report activated readiness before joining', () async {
      final repository = _ServerRepository()
        ..activationResponse = _serverSnapshot('approved');
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _ResettableSessionController.new,
        sessionOptions: serverOptions,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);
      await flow.requestJoin();
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      check(repository.activations).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);
      repository.activationResponse = _serverSnapshot('activated');
      await flow.admission!.refresh(confirm: true);
      await pumpEventQueue();
      check(repository.activations).equals(2);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
    });

    test('stale handoff completion does not reset a newer session', () async {
      final repository = _ServerRepository();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      final session = _ResettableSessionController();
      final gate = Completer<SessionJoinResult>();
      _SuccessfulSessionController.activationGate = gate;
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: () => session,
        sessionOptions: serverOptions,
        flowController: () => flow,
      );
      addTearDown(() async {
        _SuccessfulSessionController.activationGate = null;
        container.dispose();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);
      await flow.requestJoin();
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      final cancellation = flow.cancelAdmission();
      session.ownership.admission = ServerParticipantAdmission(
        repository: repository,
        sessionSlug: _slug,
        initial: _serverInitial(),
        connection: _ServerConnection(),
      );
      gate.complete(SessionJoinResult.success);
      await cancellation;
      check(session.resets).equals(0);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
    });

    test('cancelling an outstanding receipt fences its late success', () async {
      final repository = _ServerRepository()
        ..activationWaiting = Completer<AdmissionMeSnapshot>();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      final session = _ResettableSessionController();
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: () => session,
        sessionOptions: serverOptions,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);
      await flow.requestJoin();
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      check(repository.activations).equals(1);
      await flow.cancelAdmission();
      repository.activationWaiting!.complete(repository.current);
      await pumpEventQueue();
      check(session.resets).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.cancelled);
    });

    test('revocation during receipt recovery resets the session', () async {
      final repository = _ServerRepository()
        ..activationWaiting = Completer<AdmissionMeSnapshot>();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      final session = _ResettableSessionController();
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: () => session,
        sessionOptions: serverOptions,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);
      await flow.requestJoin();
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      repository.activationWaiting!.completeError(Exception('offline'));
      repository.activationWaiting = null;
      await pumpEventQueue();
      repository.current = _serverSnapshot('revoked');
      await flow.admission!.refresh(confirm: true);
      await pumpEventQueue();
      check(session.resets).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.denied);
    });

    test('a stale activation receipt never marks the flow joined', () async {
      final repository = _ServerRepository()
        ..activationWaiting = Completer<AdmissionMeSnapshot>();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _ResettableSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      check(repository.activations).equals(1);
      connection.isConnected = false;
      connection.events.add(ServerAdmissionConnectionEvent.disconnected);
      repository.activationWaiting!.complete(repository.current);
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);
    });

    test(
      'cancellation closes the waiting room and sends a server receipt',
      () async {
        final repository = _ServerRepository();
        final connection = _ServerConnection();
        final flow = _ServerFlow(repository, connection);
        final container = _container(
          factory: _TrackFactory(),
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: _SuccessfulSessionController.new,
          flowController: () => flow,
        );
        addTearDown(container.dispose);
        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        final room = flow.admissionRoom! as _AdmissionRoom;
        await flow.cancelAdmission();
        check(repository.cancellations).equals(1);
        check(connection.disposed).isTrue();
        check(room.disconnected).isTrue();
        check(room.disposed).isTrue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
        ).equals(AdmissionStatus.cancelled);
        check(repository.activations).equals(0);
      },
    );

    for (final failOldToken in [false, true]) {
      test(
        'cancelled token response cannot affect a newer admission (error: $failOldToken)',
        () async {
          final oldToken = Completer<JoinResponse>();
          final response = JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          );
          var calls = 0;
          final repository = _ServerRepository();
          final connection = _ServerConnection();
          final flow = _ServerFlow(repository, connection);
          _AdmissionFlow.connections = 0;
          final container = _container(
            factory: _TrackFactory(),
            response: response,
            getToken: () =>
                ++calls == 1 ? oldToken.future : Future.value(response),
            sessionController: _SuccessfulSessionController.new,
            flowController: () => flow,
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final oldJoin = flow.requestJoin();
          await pumpEventQueue();
          await flow.cancelAdmission();
          check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
          final room = flow.admissionRoom! as _AdmissionRoom;
          if (failOldToken) {
            oldToken.completeError(StateError('old token failed'));
          } else {
            oldToken.complete(response);
          }
          check(await oldJoin).equals(PreJoinJoinOutcome.ignored);
          check(_AdmissionFlow.connections).equals(1);
          check(room.disposed).isFalse();
          check(
            container.read(preJoinFlowControllerProvider(_slug)).phase,
          ).equals(PreJoinFlowPhase.pending);
          await flow.cancelAdmission();
        },
      );
    }

    test(
      'cancelled readiness cannot start a second room after retry',
      () async {
        final factory = _DelayedTrackFactory();
        final flow = _ServerFlow(_ServerRepository(), _ServerConnection());
        final response = JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        );
        _AdmissionFlow.connections = 0;
        final container = _container(
          factory: factory,
          response: response,
          sessionController: _SuccessfulSessionController.new,
          flowController: () => flow,
        );
        addTearDown(container.dispose);
        await factory.started.future;
        final oldJoin = flow.requestJoin();
        await pumpEventQueue();
        await flow.cancelAdmission();
        final newJoin = flow.requestJoin();
        factory.gate.complete();
        check(await oldJoin).equals(PreJoinJoinOutcome.ignored);
        check(await newJoin).equals(PreJoinJoinOutcome.pending);
        check(_AdmissionFlow.connections).equals(1);
        check((flow.admissionRoom! as _AdmissionRoom).disposed).isFalse();
        await flow.cancelAdmission();
      },
    );

    test('setup failure during cancellation still disposes the room', () async {
      final flow = _ServerFlow(_ServerRepository(), _ServerConnection());
      _AdmissionFlow.connectionStarted = Completer<void>();
      _AdmissionFlow.connectionGate = Completer<void>();
      _AdmissionFlow.failConnection = true;
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() {
        container.dispose();
        _AdmissionFlow.connectionStarted = null;
        _AdmissionFlow.connectionGate = null;
        _AdmissionFlow.failConnection = false;
      });
      await _waitForMedia(container);
      final joining = flow.requestJoin();
      await _AdmissionFlow.connectionStarted!.future;
      final room = flow.admissionRoom! as _AdmissionRoom;
      final cancelling = flow.cancelAdmission();
      _AdmissionFlow.connectionGate!.complete();
      check(await joining).equals(PreJoinJoinOutcome.ignored);
      await cancelling;
      check(room.disposed).isTrue();
      check(flow.connection.disposed).isTrue();
    });

    test('cancellation during connection setup closes the room', () async {
      final repository = _ServerRepository();
      final connection = _ServerConnection();
      final flow = _ServerFlow(repository, connection);
      _AdmissionFlow.connectionStarted = Completer<void>();
      _AdmissionFlow.connectionGate = Completer<void>();
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() {
        container.dispose();
        _AdmissionFlow.connectionStarted = null;
        _AdmissionFlow.connectionGate = null;
      });
      await _waitForMedia(container);
      final joining = flow.requestJoin();
      await _AdmissionFlow.connectionStarted!.future;
      final room = flow.admissionRoom! as _AdmissionRoom;
      final cancelling = flow.cancelAdmission();
      _AdmissionFlow.connectionGate!.complete();
      check(await joining).equals(PreJoinJoinOutcome.ignored);
      await cancelling;
      check(room.disposed).isTrue();
      check(connection.disposed).isTrue();
      check(repository.activations).equals(0);
    });

    test('server decline releases preview and prevents another join', () async {
      final factory = _TrackFactory();
      final repository = _ServerRepository();
      final connection = _ServerConnection();
      final flow = _ServerFlow(repository, connection);
      final container = _container(
        factory: factory,
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final room = flow.admissionRoom! as _AdmissionRoom;
      repository.current = _serverSnapshot('declined');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.denied);
      check(room.disposed).isTrue();
      verify(factory.videoTracks.single.dispose).called(1);
      verify(factory.audioTracks.single.dispose).called(1);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
    });

    test(
      'microphone lost while waiting prevents activation and closes room',
      () async {
        final factory = _TrackFactory();
        final repository = _ServerRepository();
        final connection = _ServerConnection()..hasMediaPermissions = true;
        final flow = _ServerFlow(repository, connection);
        _SuccessfulSessionController.activationCalls = 0;
        final container = _container(
          factory: factory,
          response: JoinResponse(
            token: 'token',
            isAlreadyPresent: false,
            admission: Omittable(_serverInitial()),
          ),
          sessionController: _SuccessfulSessionController.new,
          flowController: () => flow,
        );
        addTearDown(container.dispose);
        await _waitForMedia(container);
        check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
        final room = flow.admissionRoom! as _AdmissionRoom;
        factory.audioTracks.single.mockMediaStreamTrack.onEnded?.call();
        repository.current = _serverSnapshot('approved');
        connection.events.add(ServerAdmissionConnectionEvent.notification);
        await pumpEventQueue();
        check(_SuccessfulSessionController.activationCalls).equals(0);
        check(repository.activations).equals(0);
        check(room.disposed).isTrue();
        check(
          container.read(preJoinFlowControllerProvider(_slug)).phase,
        ).equals(PreJoinFlowPhase.idle);
      },
    );

    test('failed session preload leaves preview tracks available', () async {
      final factory = _TrackFactory();
      final repository = _ServerRepository();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      _SuccessfulSessionController.activationCalls = 0;
      final container = _container(
        factory: factory,
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
        shouldFailPrecache: () => true,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final room = flow.admissionRoom! as _AdmissionRoom;
      repository.current = _serverSnapshot('approved');
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();
      check(_SuccessfulSessionController.activationCalls).equals(0);
      check(repository.activations).equals(0);
      check(room.disposed).isTrue();
      check(
        container.read(preJoinMediaControllerProvider(_slug)).transferred,
      ).isFalse();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isNotNull();
      verifyNever(factory.videoTracks.single.dispose);
      verifyNever(factory.audioTracks.single.dispose);
    });

    test('disposal fences a pending HTTP approval', () async {
      final repository = _ServerRepository();
      final connection = _ServerConnection()..hasMediaPermissions = true;
      final flow = _ServerFlow(repository, connection);
      _SuccessfulSessionController.activationCalls = 0;
      final container = _container(
        factory: _TrackFactory(),
        response: JoinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: Omittable(_serverInitial()),
        ),
        sessionController: _SuccessfulSessionController.new,
        sessionOptions: serverOptions,
        flowController: () => flow,
      );
      await _waitForMedia(container);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      repository.waiting = Completer<AdmissionMeSnapshot>();
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      check(repository.reads).equals(1);
      final room = flow.admissionRoom! as _AdmissionRoom;
      container.dispose();
      await pumpEventQueue();
      repository.waiting!.complete(_serverSnapshot('approved'));
      await pumpEventQueue();
      check(connection.disposed).isTrue();
      check(room.disconnected).isTrue();
      check(room.disposed).isTrue();
      check(_SuccessfulSessionController.activationCalls).equals(0);
      check(repository.activations).equals(0);
    });
  });

  test(
    'already-present response requires confirmation before joining',
    () async {
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: true),
        sessionController: _SuccessfulSessionController.new,
      );
      addTearDown(container.dispose);

      final outcome = await container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();

      check(outcome).equals(PreJoinJoinOutcome.confirmationRequired);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).sessionOptions,
      ).isNull();
    },
  );

  test(
    'terminal token error on Join releases preview and prevents retry',
    () async {
      const terminalError = ApiError<JoinResponse, RoomErrorResponse>(
        statusCode: 409,
        error: RoomErrorResponse(
          code: ErrorCode.roomAlreadyEnded,
          message: 'Session already ended',
        ),
      );
      var tokenCalls = 0;
      final factory = _TrackFactory();
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        getToken: () async {
          tokenCalls++;
          throw terminalError;
        },
        sessionController: _SuccessfulSessionController.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(
        await flow.requestJoin(),
      ).equals(PreJoinJoinOutcome.retryableFailure);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).equals(terminalError);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      verify(factory.videoTracks.single.stop).called(1);
      verify(factory.videoTracks.single.dispose).called(1);
      verify(factory.audioTracks.single.stop).called(1);
      verify(factory.audioTracks.single.dispose).called(1);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
      check(tokenCalls).equals(1);
    },
  );

  for (final (minutesAfterStart, waitMinutes) in [
    (-10, 30),
    (0, 20),
    (10, 20),
    (30, 20),
  ]) {
    test(
      'admission waits ${waitMinutes}m when joining at ${minutesAfterStart}m from start',
      () async {
        final async = FakeAsync();
        await runZoned(
          () async {
            final clock = async.getClock(
              DateTime(2024).add(Duration(minutes: minutesAfterStart)),
            );
            final factory = _TrackFactory();
            _SuccessfulSessionController.activationCalls = 0;
            final container = _container(
              factory: factory,
              response: const JoinResponse(
                token: 'token',
                isAlreadyPresent: false,
              ),
              sessionController: _SuccessfulSessionController.new,
              keeperSlug: 'keeper',
              sessionStart: DateTime(2024),
              flowController: () => _AdmissionFlow(currentTime: clock.now),
            );
            addTearDown(container.dispose);
            await _waitForMedia(container);
            final flow = container.read(
              preJoinFlowControllerProvider(_slug).notifier,
            );
            await flow.requestJoin();
            await pumpEventQueue();

            check(
              container.read(preJoinFlowControllerProvider(_slug)).phase,
            ).equals(PreJoinFlowPhase.pending);
            async.elapse(
              Duration(minutes: waitMinutes) - const Duration(milliseconds: 1),
            );
            check(
              container.read(preJoinFlowControllerProvider(_slug)).phase,
            ).equals(PreJoinFlowPhase.pending);
            async.elapse(const Duration(milliseconds: 1));
            await pumpEventQueue();

            check(
              container
                  .read(preJoinFlowControllerProvider(_slug))
                  .admissionStatus,
            ).equals(AdmissionStatus.expired);
            check(_AdmissionFlow.room!.disconnected).isTrue();
            check(_AdmissionFlow.room!.disposed).isTrue();
            verify(factory.videoTracks.single.stop).called(1);
            verify(factory.videoTracks.single.dispose).called(1);
            verify(factory.audioTracks.single.stop).called(1);
            verify(factory.audioTracks.single.dispose).called(1);
            check(_SuccessfulSessionController.activationCalls).equals(0);
            check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
          },
          zoneSpecification: ZoneSpecification(
            createTimer: (self, parent, zone, duration, callback) {
              if (duration >= const Duration(minutes: 1)) {
                return async.run((_) => Timer(duration, callback));
              }
              return parent.createTimer(zone, duration, callback);
            },
          ),
        );
      },
    );
  }

  test(
    'returning participant can be admitted 30 minutes after start',
    () async {
      final async = FakeAsync();
      await runZoned(
        () async {
          final clock = async.getClock(DateTime(2024, 1, 1, 0, 30));
          _AdmissionFlow.transport = null;
          _SuccessfulSessionController.activationCalls = 0;
          final container = _container(
            factory: _TrackFactory(),
            response: const JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
            ),
            sessionController: _SuccessfulSessionController.new,
            keeperSlug: 'keeper',
            sessionStart: DateTime(2024),
            flowController: () => _AdmissionFlow(currentTime: clock.now),
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final flow = container.read(
            preJoinFlowControllerProvider(_slug).notifier,
          );

          check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
          final transport = _AdmissionFlow.transport!;
          check(transport.request).isNotNull();
          transport.decide(true, isReturningParticipant: true);
          await pumpEventQueue();

          final state = container.read(preJoinFlowControllerProvider(_slug));
          check(state.phase).equals(PreJoinFlowPhase.joined);
          check(state.isReturningParticipant).isTrue();
          check(_SuccessfulSessionController.activationCalls).equals(1);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration >= const Duration(minutes: 1)) {
              return async.run((_) => Timer(duration, callback));
            }
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
    },
  );

  test(
    'expired admission preflight releases media without creating a room',
    () async {
      final async = FakeAsync();
      await runZoned(
        () async {
          final clock = async.getClock(DateTime(2024));
          var clockReads = 0;
          final factory = _TrackFactory();
          _AdmissionFlow.room = null;
          _AdmissionFlow.transport = null;
          _AdmissionFlow.connections = 0;
          final container = _container(
            factory: factory,
            response: const JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
            ),
            sessionController: _SuccessfulSessionController.new,
            keeperSlug: 'keeper',
            sessionStart: DateTime(2024),
            flowController: () => _AdmissionFlow(
              currentTime: () => clock.now().add(
                Duration(minutes: clockReads++ == 0 ? 0 : 20),
              ),
            ),
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final flow = container.read(
            preJoinFlowControllerProvider(_slug).notifier,
          );

          await flow.requestJoin();
          await pumpEventQueue();

          check(
            container
                .read(preJoinFlowControllerProvider(_slug))
                .admissionStatus,
          ).equals(AdmissionStatus.expired);
          check(_AdmissionFlow.room).isNull();
          check(_AdmissionFlow.transport).isNull();
          check(_AdmissionFlow.connections).equals(0);
          verify(factory.videoTracks.single.stop).called(1);
          verify(factory.videoTracks.single.dispose).called(1);
          verify(factory.audioTracks.single.stop).called(1);
          verify(factory.audioTracks.single.dispose).called(1);
          check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration >= const Duration(minutes: 1)) {
              return async.run((_) => Timer(duration, callback));
            }
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
    },
  );

  test(
    'approval before the admission deadline is not interrupted by timeout',
    () async {
      final async = FakeAsync();
      await runZoned(
        () async {
          final clock = async.getClock(DateTime(2024));
          final container = _container(
            factory: _TrackFactory(),
            response: const JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
            ),
            sessionController: _SuccessfulSessionController.new,
            keeperSlug: 'keeper',
            sessionStart: DateTime(2024),
            flowController: () => _AdmissionFlow(currentTime: clock.now),
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final flow = container.read(
            preJoinFlowControllerProvider(_slug).notifier,
          );
          await flow.requestJoin();
          async.elapse(const Duration(minutes: 19, seconds: 59));
          final room = _AdmissionFlow.room!;
          _AdmissionFlow.transport!.decide(true);
          await pumpEventQueue();
          async.elapse(const Duration(seconds: 2));
          await pumpEventQueue();

          check(
            container.read(preJoinFlowControllerProvider(_slug)).phase,
          ).equals(PreJoinFlowPhase.joined);
          check(room.disconnected).isFalse();
          check(room.disposed).isFalse();
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration >= const Duration(minutes: 1)) {
              return async.run((_) => Timer(duration, callback));
            }
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
    },
  );

  test(
    'approval hands the connected admission room to the session without recapturing media',
    () async {
      final factory = _TrackFactory();
      var tokenRequests = 0;
      _AdmissionFlow.connections = 0;
      _AdmissionFlow.failConnection = false;
      _AdmissionFlow.transport = null;
      _SuccessfulSessionController.receivedMedia = null;
      _SuccessfulSessionController.activatedRoom = null;
      _SuccessfulSessionController.activationCalls = 0;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        getToken: () async {
          tokenRequests++;
          return const JoinResponse(token: 'token', isAlreadyPresent: false);
        },
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).keeperAvailability,
      ).equals(AdmissionKeeperAvailability.checking);
      _AdmissionFlow.transport!.eventsController.add(
        const AdmissionPresenceChanged('keeper', false),
      );
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).keeperAvailability,
      ).equals(AdmissionKeeperAvailability.absent);
      check(_AdmissionFlow.transport!.request!.displayName).equals('Guest');
      check(
        _AdmissionFlow.transport!.request!.recipientIdentity,
      ).equals('keeper');
      check(_AdmissionFlow.connections).equals(1);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
      check(_AdmissionFlow.connections).equals(1);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      check(
        container.read(preJoinMediaControllerProvider(_slug)).transferred,
      ).equals(false);

      final room = _AdmissionFlow.room!;
      _AdmissionFlow.transport!.decide(
        true,
        isReturningParticipant: true,
        sessionStartedAtAdmission: true,
      );
      await pumpEventQueue();
      check(
        container
            .read(preJoinFlowControllerProvider(_slug))
            .isReturningParticipant,
      ).isTrue();
      final approvedState = container.read(
        preJoinFlowControllerProvider(_slug),
      );
      check(approvedState.sessionStartedAtAdmission).equals(true);
      final clearedState = approvedState.copyWith(clearAdmissionStatus: true);
      check(clearedState.isReturningParticipant).isFalse();
      check(clearedState.sessionStartedAtAdmission).isNull();
      check(_AdmissionFlow.connections).equals(1);
      check(tokenRequests).equals(1);
      check(_SuccessfulSessionController.activationCalls).equals(1);
      check(
        identical(_SuccessfulSessionController.activatedRoom, room),
      ).isTrue();
      check(room.disconnected).isFalse();
      check(room.disposed).isFalse();
      check(factory.videoTracks).length.equals(1);
      check(factory.audioTracks).length.equals(1);
      check(
        _SuccessfulSessionController.receivedMedia?.cameraTrack,
      ).equals(factory.videoTracks.single);
      check(
        _SuccessfulSessionController.receivedMedia?.microphoneTrack,
      ).equals(factory.audioTracks.single);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
    },
  );

  test(
    'microphone lost after approval reports failure before room closes',
    () async {
      final factory = _TrackFactory();
      _AdmissionFlow.failConnection = false;
      _SuccessfulSessionController.receivedMedia = null;
      _SuccessfulSessionController.activationCalls = 0;
      _SuccessfulSessionController.joinCalls = 0;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = _AdmissionFlow.transport!;
      final room = _AdmissionFlow.room!;
      final request = transport.request!;
      final receipts = <AdmissionPacket>[];
      var connectedAtSend = false;
      _AdmissionFlow.onTransportCreated = (receiptTransport) {
        receiptTransport.onSend = (packet) {
          if (packet is AdmissionJoinFailed) {
            receipts.add(packet);
            connectedAtSend =
                !receiptTransport.disposed &&
                !room.disconnected &&
                !room.disposed;
          }
        };
      };
      addTearDown(() => _AdmissionFlow.onTransportCreated = null);

      transport.decide(true);
      factory.audioTracks.single.mockMediaStreamTrack.onEnded?.call();
      await pumpEventQueue();

      check(_SuccessfulSessionController.activationCalls).equals(0);
      check(_SuccessfulSessionController.joinCalls).equals(0);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(room.disconnected).isTrue();
      check(room.disposed).isTrue();
      check(transport.disposed).isTrue();
      check(receipts).length.equals(1);
      check(receipts.single.id).equals(request.id);
      check(receipts.single.senderIdentity).equals('guest');
      check(receipts.single.recipientIdentity).equals('keeper');
      check(connectedAtSend).isTrue();
    },
  );

  test(
    'a pending receipt send does not hold an activated participant on pre-join',
    () async {
      final messaging = _PendingReceiptMessagingController();
      _PendingReceiptSessionController.receiptMessaging = messaging;
      addTearDown(
        () => _PendingReceiptSessionController.receiptMessaging = null,
      );
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _PendingReceiptSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      _AdmissionFlow.transport!.decide(true);
      await pumpEventQueue();

      check(
        messaging.receivedRequest?.id,
      ).equals(_AdmissionFlow.transport!.request!.id);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
      messaging.receiptGate.complete();
    },
  );

  test(
    'cancellation during approved room activation rejects late success',
    () async {
      final messaging = _FailureReceiptMessaging()
        ..finished = Completer<void>();
      _FailureReceiptSession.receiptMessaging = messaging;
      _FailureReceiptSession.throwReset = false;
      _FailureReceiptSession.events.clear();
      _PendingActivationSession.started = Completer<void>();
      _PendingActivationSession.gate = Completer<SessionJoinResult>();
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _PendingActivationSession.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final phases = <PreJoinFlowPhase>[];
      container.listen(preJoinFlowControllerProvider(_slug), (_, next) {
        phases.add(next.phase);
      });
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = _AdmissionFlow.transport!;
      final request = transport.request!;
      transport.decide(true);
      await _PendingActivationSession.started.future;

      await flow.cancelAdmission();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.cancelled);
      _PendingActivationSession.gate.complete(SessionJoinResult.success);
      await messaging.finished!.future;
      await pumpEventQueue();

      check(phases.contains(PreJoinFlowPhase.joined)).isFalse();
      check(messaging.joinedRequests).isEmpty();
      check(messaging.requests).length.equals(1);
      check(messaging.requests.single.id).equals(request.id);
      check(
        _FailureReceiptSession.events,
      ).deepEquals(['failure receipt', 'reset']);
      check(transport.disposed).isTrue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.cancelled);
    },
  );

  for (final scenario in [
    'retryable',
    'fatal',
    'thrown',
    'reset throws',
    'stalled',
  ]) {
    test('approval $scenario failure reports before reset', () async {
      final clock = FakeAsync();
      await runZoned(
        () async {
          final messaging = _FailureReceiptMessaging();
          if (scenario == 'stalled') messaging.gate = Completer<void>();
          _FailureReceiptSession.receiptMessaging = messaging;
          _FailureReceiptSession.result = scenario == 'fatal'
              ? SessionJoinResult.fatalFailure
              : SessionJoinResult.retryableFailure;
          _FailureReceiptSession.throwActivation = scenario == 'thrown';
          _FailureReceiptSession.throwReset = scenario == 'reset throws';
          _FailureReceiptSession.events.clear();
          var tokenRequests = 0;
          _AdmissionFlow.connections = 0;
          final container = _container(
            factory: _TrackFactory(),
            response: const JoinResponse(
              token: 'token',
              isAlreadyPresent: false,
            ),
            getToken: () async {
              tokenRequests++;
              return const JoinResponse(
                token: 'token',
                isAlreadyPresent: false,
              );
            },
            sessionController: _FailureReceiptSession.new,
            keeperSlug: 'keeper',
            flowController: _AdmissionFlow.new,
          );
          addTearDown(container.dispose);
          await _waitForMedia(container);
          final flow = container.read(
            preJoinFlowControllerProvider(_slug).notifier,
          );
          check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
          final request = _AdmissionFlow.transport!.request!;
          _AdmissionFlow.transport!.decide(true);
          await pumpEventQueue();
          check(messaging.requests).length.equals(1);
          check(messaging.requests.single.id).equals(request.id);
          check(messaging.requests.single.recipientIdentity).equals('keeper');
          if (scenario == 'stalled') {
            check(
              _FailureReceiptSession.events,
            ).deepEquals(['failure receipt']);
            clock.elapse(const Duration(milliseconds: 501));
          }
          await pumpEventQueue();
          check(
            _FailureReceiptSession.events.take(2).toList(),
          ).deepEquals(['failure receipt', 'reset']);
          check(
            container.read(preJoinFlowControllerProvider(_slug)).phase ==
                PreJoinFlowPhase.joined,
          ).isFalse();
          check(messaging.requests).length.equals(1);
          messaging.gate?.complete();
          check(tokenRequests).equals(1);
          check(_AdmissionFlow.connections).equals(1);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration == const Duration(milliseconds: 500)) {
              return clock.run((_) => Timer(duration, callback));
            }
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
    });
  }

  test(
    'replacing an existing session joins after immediate approval',
    () async {
      const options = SessionOptions(
        sessionSlug: _slug,
        token: 'token',
        cameraEnabled: false,
        microphoneEnabled: false,
        speakerEnabled: true,
        cameraOptions: SessionController.defaultCameraCaptureOptions,
      );
      _ObservedSessionController.instances.clear();
      _AdmissionFlow.failConnection = false;
      _AdmissionFlow.endWhenRequestSent = false;
      _AdmissionFlow.onTransportCreated = (transport) {
        final room = transport.room as _ConnectedAdmissionRoom;
        when(room.participant.unpublishAllTracks).thenAnswer((_) async {});
        when(
          () => room.participant.setMicrophoneEnabled(
            false,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) async => null);
        when(
          () => room.participant.publishData(
            any(),
            reliable: any(named: 'reliable'),
            topic: any(named: 'topic'),
            destinationIdentities: any(named: 'destinationIdentities'),
          ),
        ).thenAnswer((_) async {});
        transport.onSend = (packet) {
          if (packet is AdmissionRequest) {
            transport.eventsController.add(
              AdmissionPacketReceived(
                AdmissionDecision(
                  id: packet.id,
                  senderIdentity: packet.recipientIdentity,
                  recipientIdentity: packet.senderIdentity,
                  expiresAt: packet.expiresAt,
                  approved: true,
                ),
              ),
            );
          }
        };
      };
      addTearDown(() => _AdmissionFlow.onTransportCreated = null);
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: true),
        sessionController: _ObservedSessionController.new,
        sessionOptions: options,
        keeperSlug: 'keeper',
        flowController: _RealSessionAdmissionFlow.new,
        stableSession: true,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      await container.read(sessionProvider(_slug).future);
      final media = container.read(
        preJoinMediaControllerProvider(_slug).notifier,
      );
      await media.turnOff(MediaKind.camera);
      await media.turnOff(MediaKind.microphone);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(
        await flow.requestJoin(),
      ).equals(PreJoinJoinOutcome.confirmationRequired);
      await flow.requestJoin(replaceExistingSession: true);
      await pumpEventQueue();
      final room = _AdmissionFlow.room! as _ConnectedAdmissionRoom;
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
      check(_ObservedSessionController.instances.length).equals(1);
      final session = _ObservedSessionController.instances.single;
      check(identical(session.room, room)).isTrue();
      check(
        session.state.connectionState,
      ).equals(RoomConnectionState.connected);
      check(room.disposed).isFalse();
      container.invalidate(preJoinFlowControllerProvider(_slug));
      await pumpEventQueue();
      check(session.disposed).isTrue();
      check(room.disposed).isTrue();
    },
  );

  for (final (camera, microphone) in [
    (false, false),
    (false, true),
    (true, false),
    (true, true),
  ]) {
    test('approved session stays connected until pre-join flow is disposed '
        '(camera: $camera, microphone: $microphone)', () async {
      final options = SessionOptions(
        sessionSlug: _slug,
        token: 'token',
        cameraEnabled: camera,
        microphoneEnabled: microphone,
        speakerEnabled: true,
        cameraOptions: SessionController.defaultCameraCaptureOptions,
      );
      _ObservedSessionController.instances.clear();
      _AdmissionFlow.failConnection = false;
      _AdmissionFlow.endWhenRequestSent = false;
      _AdmissionFlow.onTransportCreated = null;
      final factory = _TrackFactory();
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _ObservedSessionController.new,
        sessionOptions: options,
        keeperSlug: 'keeper',
        flowController: _RealSessionAdmissionFlow.new,
        stableSession: true,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      await container.read(sessionProvider(_slug).future);
      final media = container.read(
        preJoinMediaControllerProvider(_slug).notifier,
      );
      if (!camera) await media.turnOff(MediaKind.camera);
      if (!microphone) await media.turnOff(MediaKind.microphone);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final room = _AdmissionFlow.room! as _ConnectedAdmissionRoom;
      if (camera) {
        when(
          () => room.participant.publishVideoTrack(
            factory.videoTracks.last,
            publishOptions: SessionController.defaultVideoPublishOptions,
          ),
        ).thenAnswer((_) async => MockLocalTrackPublication());
      }
      if (microphone) {
        when(
          () => room.participant.publishAudioTrack(factory.audioTracks.last),
        ).thenAnswer((_) async => MockLocalAudioTrackPublication());
      }
      when(room.participant.unpublishAllTracks).thenAnswer((_) async {});
      when(
        () => room.participant.setMicrophoneEnabled(
          false,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).thenAnswer((_) async => null);
      when(
        () => room.participant.publishData(
          any(),
          reliable: any(named: 'reliable'),
          topic: any(named: 'topic'),
          destinationIdentities: any(named: 'destinationIdentities'),
        ),
      ).thenAnswer((_) async {});
      _AdmissionFlow.transport!.decide(true);
      await pumpEventQueue();
      final flowState = container.read(preJoinFlowControllerProvider(_slug));
      check(flowState.phase).equals(PreJoinFlowPhase.joined);
      check(flowState.sessionOptions).equals(options);
      check(_ObservedSessionController.instances.length).equals(1);
      final session = _ObservedSessionController.instances.single;
      check(session.disposed).isFalse();
      check(identical(session.room, room)).isTrue();
      check(
        session.state.connectionState,
      ).equals(RoomConnectionState.connected);
      check(room.disposed).isFalse();

      container.invalidate(preJoinFlowControllerProvider(_slug));
      await pumpEventQueue();
      check(session.disposed).isTrue();
      check(room.disposed).isTrue();
    });
  }

  test('camera-off approval enters the session with the same room', () async {
    const cameraOffOptions = SessionOptions(
      sessionSlug: _slug,
      token: 'token',
      cameraEnabled: false,
      microphoneEnabled: true,
      speakerEnabled: true,
      cameraOptions: SessionController.defaultCameraCaptureOptions,
    );
    final factory = _TrackFactory();
    _SuccessfulSessionController.activationCalls = 0;
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      sessionOptions: cameraOffOptions,
      keeperSlug: 'keeper',
      flowController: _AdmissionFlow.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);
    await container
        .read(preJoinMediaControllerProvider(_slug).notifier)
        .turnOff(MediaKind.camera);

    final flow = container.read(preJoinFlowControllerProvider(_slug).notifier);
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
    _AdmissionFlow.transport!.decide(true);
    await pumpEventQueue();

    check(_SuccessfulSessionController.activationCalls).equals(1);
    check(_SuccessfulSessionController.receivedMedia?.cameraTrack).isNull();
    check(
      _SuccessfulSessionController.receivedMedia?.microphoneTrack,
    ).equals(factory.audioTracks.single);
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
  });

  test(
    'first approval waits for in-flight preview capture before activating the room',
    () async {
      final factory = _DelayedTrackFactory();
      _AdmissionFlow.connections = 0;
      _SuccessfulSessionController.activationCalls = 0;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await factory.cameraStarted.future;

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      final joining = flow.requestJoin();
      await pumpEventQueue();
      check(_AdmissionFlow.connections).equals(0);
      factory.cameraGate.complete();
      check(await joining).equals(PreJoinJoinOutcome.pending);
      _AdmissionFlow.transport!.decide(true);
      await pumpEventQueue();
      check(_SuccessfulSessionController.activationCalls).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
      check(factory.videoTracks).length.equals(1);
    },
  );

  test(
    'decline releases preview after room teardown and does not allow retry',
    () async {
      final factory = _TrackFactory();
      _AdmissionFlow.failConnection = false;
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final declinedTransport = _AdmissionFlow.transport!;
      var roomClosedBeforePreviewStopped = false;
      when(factory.videoTracks.single.stop).thenAnswer((_) async {
        roomClosedBeforePreviewStopped = declinedTransport.disposed;
        return true;
      });
      declinedTransport.decide(false);
      await pumpEventQueue();
      check(declinedTransport.disposed).equals(true);
      check(roomClosedBeforePreviewStopped).equals(true);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.denied);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      verify(factory.videoTracks.single.stop).called(1);
      verify(factory.videoTracks.single.dispose).called(1);
      verify(factory.audioTracks.single.stop).called(1);
      verify(factory.audioTracks.single.dispose).called(1);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
      check(_SuccessfulSessionController.receivedMedia).isNull();
    },
  );

  test('already-ended room never sends an admission request', () async {
    final factory = _TrackFactory();
    _AdmissionFlow.failConnection = false;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      keeperSlug: 'keeper',
      flowController: _AlreadyEndedFlow.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);
    final flow = container.read(preJoinFlowControllerProvider(_slug).notifier);
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
    check(_AdmissionFlow.transport!.request).isNull();
    check(_AdmissionFlow.room!.disposed).equals(true);
    check(
      container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
    ).equals(AdmissionStatus.ended);
    verify(factory.videoTracks.single.dispose).called(1);
    verify(factory.audioTracks.single.dispose).called(1);
  });

  test(
    'room cleanup errors do not override a denied admission outcome',
    () async {
      final factory = _TrackFactory();
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final room = _AdmissionFlow.room!
        ..throwOnDisconnect = true
        ..throwOnDispose = true;
      _AdmissionFlow.transport!.decide(false);
      await pumpEventQueue();

      final state = container.read(preJoinFlowControllerProvider(_slug));
      check(room.disconnected).isTrue();
      check(room.disposed).isTrue();
      check(state.phase).equals(PreJoinFlowPhase.idle);
      check(state.admissionStatus).equals(AdmissionStatus.denied);
      check(state.error).isNull();
      verify(factory.videoTracks.single.dispose).called(1);
      verify(factory.audioTracks.single.dispose).called(1);
    },
  );

  test(
    'a synchronously ended admission publishes one terminal transition',
    () async {
      _AdmissionFlow.endWhenRequestSent = true;
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(() {
        _AdmissionFlow.endWhenRequestSent = false;
        container.dispose();
      });
      await _waitForMedia(container);
      var endedTransitions = 0;
      final subscription = container.listen<PreJoinFlowState>(
        preJoinFlowControllerProvider(_slug),
        (_, next) {
          if (next.admissionStatus == AdmissionStatus.ended) {
            endedTransitions++;
          }
        },
      );
      addTearDown(subscription.close);

      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      final joining = flow.requestJoin();
      check(await joining).equals(PreJoinJoinOutcome.ignored);
      await pumpEventQueue();

      check(endedTransitions).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.ended);
    },
  );

  test(
    'room ended while waiting releases preview and prevents another join',
    () async {
      final factory = _TrackFactory();
      _AdmissionFlow.failConnection = false;
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = _AdmissionFlow.transport!..end();
      await pumpEventQueue();
      check(transport.disposed).equals(true);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.ended);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      verify(factory.videoTracks.single.stop).called(1);
      verify(factory.videoTracks.single.dispose).called(1);
      verify(factory.audioTracks.single.stop).called(1);
      verify(factory.audioTracks.single.dispose).called(1);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.ignored);
      check(_SuccessfulSessionController.receivedMedia).isNull();
    },
  );

  test(
    'disconnect leaves preview retryable and old events cannot end the retry',
    () async {
      final factory = _TrackFactory();
      _AdmissionFlow.failConnection = false;
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final first = _AdmissionFlow.transport!
        ..keepEventsOpenAfterDispose = true;
      addTearDown(first.eventsController.close);
      first.fail();
      await pumpEventQueue();
      check(first.disposed).equals(true);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.failed);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error.toString(),
      ).contains('try again');
      check(
        container.read(preJoinMediaControllerProvider(_slug)).transferred,
      ).equals(false);
      verifyNever(factory.videoTracks.single.stop);
      verifyNever(factory.audioTracks.single.stop);

      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final second = _AdmissionFlow.transport!;
      check(identical(first, second)).equals(false);
      first.end();
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isNull();
      check(factory.videoTracks).length.equals(1);
      check(factory.audioTracks).length.equals(1);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      await flow.cancelAdmission();
    },
  );

  test(
    'cancelled admission disposes the connected room without joining',
    () async {
      _AdmissionFlow.failConnection = false;
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = _AdmissionFlow.transport!;
      final room = _AdmissionFlow.room!;
      final cancelSendGate = Completer<void>();
      transport.cancelSendGate = cancelSendGate;
      var cancelled = false;
      final cancellation = flow.cancelAdmission().then((_) => cancelled = true);
      await pumpEventQueue();
      check(cancelled).isTrue();
      check(transport.cancelSends).equals(1);
      check(transport.disposed).equals(true);
      check(room.disconnected).isTrue();
      check(room.disposed).isTrue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.cancelled);
      check(_SuccessfulSessionController.receivedMedia).isNull();
      cancelSendGate.completeError(StateError('send failed after cleanup'));
      await cancellation;
      await pumpEventQueue();
    },
  );

  test(
    'fatal approval join never reports joined and releases its media',
    () async {
      final factory = _TrackFactory();
      _AdmissionFlow.failConnection = false;
      _RetryableSessionController.resets = 0;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _FatalSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      _AdmissionFlow.transport!.decide(true);
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isA<SessionJoinFailure>();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).sessionOptions,
      ).isNull();
      check(_RetryableSessionController.resets).equals(1);
      check(_AdmissionFlow.room!.disconnected).isTrue();
      check(_AdmissionFlow.room!.disposed).isTrue();
      verify(factory.videoTracks.first.dispose).called(1);
      check(factory.videoTracks).length.equals(2);
    },
  );

  test(
    'teardown during connection setup disposes the admission room',
    () async {
      _AdmissionFlow.failConnection = false;
      final started = Completer<void>();
      final gate = Completer<void>();
      _AdmissionFlow.connectionStarted = started;
      _AdmissionFlow.connectionGate = gate;
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(() {
        _AdmissionFlow.connectionStarted = null;
        _AdmissionFlow.connectionGate = null;
        container.dispose();
      });
      final attempt = container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();
      await started.future;
      final room = _AdmissionFlow.room!;
      container.dispose();
      gate.complete();
      check(await attempt).equals(PreJoinJoinOutcome.ignored);
      await pumpEventQueue();
      check(room.disposed).equals(true);
      check(_SuccessfulSessionController.receivedMedia).isNull();
    },
  );

  test(
    'admission connection error is visible and retry can request again',
    () async {
      _AdmissionFlow.failConnection = true;
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        keeperSlug: 'keeper',
        flowController: _AdmissionFlow.new,
      );
      addTearDown(() {
        _AdmissionFlow.failConnection = false;
        container.dispose();
      });
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(
        await flow.requestJoin(),
      ).equals(PreJoinJoinOutcome.retryableFailure);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isA<StateError>();
      check(_AdmissionFlow.room!.disposed).equals(true);
      check(_SuccessfulSessionController.receivedMedia).isNull();

      _AdmissionFlow.failConnection = false;
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isNull();
      final transport = _AdmissionFlow.transport!;
      container.dispose();
      await pumpEventQueue();
      check(transport.disposed).equals(true);
    },
  );

  test('keeper joins directly without an admission connection', () async {
    _AdmissionFlow.connections = 0;
    _AdmissionFlow.failConnection = false;
    final container = _container(
      factory: _TrackFactory(),
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      keeperSlug: 'keeper',
      userSlug: 'keeper',
      flowController: _AdmissionFlow.new,
    );
    addTearDown(container.dispose);
    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();
    check(outcome).equals(PreJoinJoinOutcome.joined);
    check(_AdmissionFlow.connections).equals(0);
  });

  test('successful join transfers the initialized preview tracks', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();

    check(outcome).equals(PreJoinJoinOutcome.joined);
    check(
      _SuccessfulSessionController.receivedMedia?.cameraTrack,
    ).equals(factory.videoTracks.single);
    check(
      _SuccessfulSessionController.receivedMedia?.microphoneTrack,
    ).equals(factory.audioTracks.single);
  });

  test(
    'failed session creation disposes unclaimed tracks before recapture',
    () async {
      final factory = _TrackFactory();
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: () =>
            throw StateError('Session unavailable before media handoff'),
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final outcome = await container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();
      check(outcome).equals(PreJoinJoinOutcome.retryableFailure);
      verify(factory.videoTracks.first.stop).called(1);
      verify(factory.videoTracks.first.dispose).called(1);
      verify(factory.audioTracks.first.stop).called(1);
      verify(factory.audioTracks.first.dispose).called(1);
      check(factory.videoTracks).length.equals(2);
      check(factory.audioTracks).length.equals(2);
      check(
        container.read(preJoinMediaControllerProvider(_slug)).transferred,
      ).equals(false);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
    },
  );

  test('X3: a lost camera still joins, without it', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      sessionOptions: const SessionOptions(
        sessionSlug: _slug,
        token: 'token',
        cameraEnabled: false,
        microphoneEnabled: true,
        speakerEnabled: true,
        cameraOptions: SessionController.defaultCameraCaptureOptions,
      ),
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    factory.videoTracks.single.mockMediaStreamTrack.onEnded?.call();
    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();

    check(outcome).equals(PreJoinJoinOutcome.joined);
    check(_SuccessfulSessionController.receivedMedia?.cameraTrack).isNull();
    check(
      _SuccessfulSessionController.receivedMedia?.microphoneTrack,
    ).equals(factory.audioTracks.single);
  });

  test('W9: a lost microphone prevents joining with stale tracks', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    factory.audioTracks.single.mockMediaStreamTrack.onEnded?.call();
    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();

    check(outcome).equals(PreJoinJoinOutcome.microphoneNeeded);
    check(_SuccessfulSessionController.receivedMedia).isNull();
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.idle);
  });

  test('X4: no microphone prevents joining', () async {
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: _UnavailableTrackFactory(),
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final mediaState = container.read(preJoinMediaControllerProvider(_slug));
    check(mediaState.camera.phase).equals(PreJoinCapturePhase.unavailable);
    check(mediaState.microphone.phase).equals(PreJoinCapturePhase.unavailable);

    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();

    check(outcome).equals(PreJoinJoinOutcome.microphoneNeeded);
    check(_SuccessfulSessionController.receivedMedia).isNull();
  });

  test(
    'joining uses the settled camera preference when initial capture fails',
    () async {
      final factory = _DelayedUnavailableTrackFactory();
      _SuccessfulSessionController.receivedMedia = null;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
      );
      addTearDown(container.dispose);

      final join = container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();
      await factory.cameraStarted.future;

      check(
        container.read(preJoinFlowControllerProvider(_slug)).sessionOptions,
      ).isNull();

      factory.cameraGate.complete();
      check(await join).equals(PreJoinJoinOutcome.joined);
      check(
        container
            .read(preJoinFlowControllerProvider(_slug))
            .sessionOptions
            ?.cameraEnabled,
      ).equals(false);
      check(_SuccessfulSessionController.receivedMedia?.cameraTrack).isNull();
    },
  );

  test('failed precache leaves preview media available for a retry', () async {
    var failPrecache = true;
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: const JoinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      shouldFailPrecache: () => failPrecache,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final flow = container.read(preJoinFlowControllerProvider(_slug).notifier);
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.retryableFailure);
    check(
      container.read(preJoinMediaControllerProvider(_slug)).transferred,
    ).equals(false);

    failPrecache = false;
    container.invalidate(sessionProvider(_slug));
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.joined);
    check(_SuccessfulSessionController.receivedMedia?.cameraTrack).isNotNull();
  });

  test(
    'retryable failure tears down first and opens fresh preview media',
    () async {
      final factory = _TrackFactory();
      _RetryableSessionController.resets = 0;
      final resetStarted = Completer<void>();
      final resetGate = Completer<void>();
      _RetryableSessionController.resetStarted = resetStarted;
      _RetryableSessionController.resetGate = resetGate;
      final container = _container(
        factory: factory,
        response: const JoinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _RetryableSessionController.new,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);

      final outcomeFuture = container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();
      await resetStarted.future;

      final detached = container.read(preJoinMediaControllerProvider(_slug));
      check(detached.transferred).equals(true);
      check(detached.camera.track).isNull();
      check(detached.microphone.track).isNull();
      check(factory.videoTracks).length.equals(1);
      check(factory.audioTracks).length.equals(1);

      resetGate.complete();
      final outcome = await outcomeFuture;

      check(outcome).equals(PreJoinJoinOutcome.retryableFailure);
      // The join note needs an error; a silent reset leaves no feedback.
      check(
        container.read(preJoinFlowControllerProvider(_slug)).error,
      ).isA<SessionJoinFailure>();
      check(_RetryableSessionController.resets).equals(1);
      check(factory.videoTracks).length.equals(2);
      check(factory.audioTracks).length.equals(2);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
      _RetryableSessionController.resetStarted = null;
      _RetryableSessionController.resetGate = null;
    },
  );
}
