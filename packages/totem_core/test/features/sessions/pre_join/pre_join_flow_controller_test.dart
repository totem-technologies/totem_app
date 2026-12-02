import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:degenerate_runtime/testing.dart';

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
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/permissions/adapters/media_permission_adapter.dart';

import 'package:totem_core/features/permissions/platform_info.dart';

import 'package:totem_core/features/sessions/admission/server_participant_admission.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_flow_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';

import 'package:totem_core/features/sessions/repositories/session_repository.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../../../setup.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../livekit_mocks.dart';

const _slug = 'pre-join-flow-test';
final _defaultTime = DateTime(2024);
const _admittedAdmission = AdmissionView(state: AdmissionViewState.admitted);

JoinResponse _joinResponse({
  required String token,
  required bool isAlreadyPresent,
  AdmissionView admission = _admittedAdmission,
}) => JoinResponse(
  token: token,
  isAlreadyPresent: isAlreadyPresent,
  admission: admission,
);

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

class _DelayedUnavailableTrackFactory extends _TrackFactory {
  final cameraStarted = Completer<void>();
  final cameraGate = Completer<void>();

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    cameraStarted.complete();
    await cameraGate.future;
    return null;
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
  static Completer<SessionJoinResult>? activationGate;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) async {
    receivedMedia = joinMedia;
    return SessionJoinResult.success;
  }

  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
    ServerParticipantAdmission? serverAdmission,
  }) async {
    receivedMedia = joinMedia;
    activatedRoom = room;
    ownership.admission = serverAdmission;
    return await activationGate?.future ?? SessionJoinResult.success;
  }
}

class _RetryableSessionController extends SessionController {
  final _RuntimeOwnership ownership = _RuntimeOwnership();
  static int resets = 0;
  static Completer<void>? resetStarted;
  static Completer<void>? resetGate;

  @override
  SessionRuntime get runtime => ownership;

  @override
  SessionRoomState build(SessionOptions options) => _sessionState;

  @override
  Future<SessionJoinResult> join({SessionJoinMedia? joinMedia}) async =>
      SessionJoinResult.retryableFailure;

  @override
  Future<SessionJoinResult> activateConnectedRoom({
    required Room room,
    SessionJoinMedia? joinMedia,
    ServerParticipantAdmission? serverAdmission,
  }) async {
    ownership.admission = serverAdmission;
    return SessionJoinResult.retryableFailure;
  }

  @override
  Future<bool> resetAfterFailedJoin() async {
    resets++;
    resetStarted?.complete();
    await resetGate?.future;
    return true;
  }
}

class _ServerAdmissionRoom extends Room {
  bool disconnected = false;
  bool disposed = false;
  @override
  Future<void> disconnect() async {
    disconnected = true;
  }

  @override
  Future<bool> dispose() async {
    disposed = true;
    return await super.dispose();
  }
}

class _DefaultFlow extends PreJoinFlowController {
  @override
  DateTime now() => _defaultTime;
}

class _ServerFlow extends _DefaultFlow {
  _ServerFlow(this.connection, {AdmissionView? admission, this.onSync})
    : currentAdmission = admission ?? _admittedAdmission;

  final _ServerConnection connection;

  final void Function()? onSync;
  AdmissionView currentAdmission;

  final cancelledRequestIds = <String>[];
  late final client = RecordingClient(
    onRequest: (request) {
      if (request.path.endsWith('/admission/me')) {
        return ApiResponse(
          statusCode: 200,
          body: jsonEncode(currentAdmission.toJson()),
        );
      }
      if (request.path.endsWith('/admission/sync')) {
        onSync?.call();
        return ApiResponse(statusCode: 204, body: '');
      }
      if (request.path.contains('/admission/entries/')) {
        final requestId = request.path.split('/').last;
        cancelledRequestIds.add(requestId);
        return ApiResponse(statusCode: 204, body: '');
      }
      return ApiResponse(
        statusCode: 500,
        body: 'unexpected request: ${request.path}',
      );
    },
  );
  late final apiService = ClientApi(ApiConfig(client: client));

  ServerParticipantAdmission? admission;
  Room? admissionRoom;
  int connectionCount = 0;

  @override
  Room createAdmissionRoom() => admissionRoom = _ServerAdmissionRoom();

  @override
  Future<void> connectAdmissionRoom(Room room, String token) async {
    connectionCount++;
  }

  @override
  ServerParticipantAdmission createServerAdmission(
    Room room,
    JoinResponse initial,
  ) => admission = ServerParticipantAdmission(
    apiService: apiService,
    sessionSlug: _slug,
    initial: initial,
    connection: connection,
    now: () => _defaultTime,
  );
}

class _ServerConnection implements ServerAdmissionConnection {
  final events = StreamController<ServerAdmissionConnectionEvent>.broadcast(
    sync: true,
  );
  bool disposed = false;
  @override
  bool isConnected = true;
  @override
  bool hasMediaPermissions = true;
  @override
  Stream<ServerAdmissionConnectionEvent> get admissionEvents => events.stream;
  @override
  Future<void> dispose() {
    disposed = true;
    return events.close();
  }
}

ProviderContainer _container({
  required PreJoinPreviewTrackFactory factory,
  required JoinResponse response,
  required ValueGetter<SessionController> sessionController,
  Future<JoinResponse> Function()? getToken,

  SessionOptions sessionOptions = _options,
  List<SessionOptions> additionalSessionOptions = const [],
  bool Function()? shouldFailPrecache,
  String? keeperSlug,
  DateTime? sessionStart,
  String userSlug = 'guest',
  PreJoinFlowController Function()? flowController,
  Future<void>? precacheGate,
  bool stableSession = false,
  _ServerFlow? flow,
}) {
  final defaultFlow = flow ?? _ServerFlow(_ServerConnection());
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
        apiServiceProvider.overrideWithValue(defaultFlow.apiService),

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
        for (final options in additionalSessionOptions)
          sessionControllerProvider(options).overrideWith(sessionController),
        preJoinFlowControllerProvider(
          _slug,
        ).overrideWith(flowController ?? () => defaultFlow),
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

  test(
    'waiting_full observes and cancels the retained request without joining',
    () async {
      const waiting = AdmissionView(
        state: AdmissionViewState.waiting,
        requestId: Omittable('request-1'),
      );
      const waitingFull = ApiError<JoinResponse, RoomErrorResponse>(
        statusCode: 409,
        error: RoomErrorResponse(
          code: ErrorCode.waitingFull,
          message: 'Waiting room is full',
        ),
      );
      final flow = _ServerFlow(_ServerConnection(), admission: waiting);
      final container = _container(
        factory: _TrackFactory(),
        response: _joinResponse(token: 'unused', isAlreadyPresent: false),
        getToken: () async => throw waitingFull,
        flow: flow,
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await pumpEventQueue();
        await flow.admission?.dispose();
        await flow.connection.dispose();
      });
      await _waitForMedia(container);

      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      check(flow.connectionCount).equals(0);
      check(flow.admissionRoom).isNull();
      check(flow.admission).isNull();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);

      await flow.cancelAdmission();
      check(flow.cancelledRequestIds).deepEquals(['request-1']);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.idle);
    },
  );

  test(
    'tokenless waiting admission becomes an explicit retry after approval',
    () async {
      const waiting = AdmissionView(
        state: AdmissionViewState.waiting,
        requestId: Omittable('request-1'),
      );
      const admitted = AdmissionView(state: AdmissionViewState.admitted);
      const waitingFull = ApiError<JoinResponse, RoomErrorResponse>(
        statusCode: 409,
        error: RoomErrorResponse(
          code: ErrorCode.waitingFull,
          message: 'Waiting room is full',
        ),
      );
      final flow = _ServerFlow(_ServerConnection(), admission: waiting);
      final container = _container(
        factory: _TrackFactory(),
        response: _joinResponse(token: 'unused', isAlreadyPresent: false),
        getToken: () async => throw waitingFull,
        flow: flow,
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await pumpEventQueue();
        await flow.connection.dispose();
      });
      await _waitForMedia(container);

      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      flow.currentAdmission = admitted;
      await flow.refreshAdmission();

      final state = container.read(preJoinFlowControllerProvider(_slug));
      check(state.phase).equals(PreJoinFlowPhase.idle);
      check(state.admissionStatus).equals(AdmissionStatus.approved);
      check(flow.connectionCount).equals(0);
      check(flow.admissionRoom).isNull();
    },
  );

  test('initial tokenless admission state can already be admitted', () async {
    const waitingFull = ApiError<JoinResponse, RoomErrorResponse>(
      statusCode: 409,
      error: RoomErrorResponse(
        code: ErrorCode.waitingFull,
        message: 'Waiting room is full',
      ),
    );
    final flow = _ServerFlow(
      _ServerConnection(),
      admission: _admittedAdmission,
    );
    final container = _container(
      factory: _TrackFactory(),
      response: _joinResponse(token: 'unused', isAlreadyPresent: false),
      getToken: () async => throw waitingFull,
      flow: flow,
      sessionController: _SuccessfulSessionController.new,
      flowController: () => flow,
    );
    addTearDown(() async {
      container.dispose();
      await pumpEventQueue();
      await flow.connection.dispose();
    });
    await _waitForMedia(container);

    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
    final state = container.read(preJoinFlowControllerProvider(_slug));
    check(state.phase).equals(PreJoinFlowPhase.idle);
    check(state.admissionStatus).equals(AdmissionStatus.approved);
    check(flow.connectionCount).equals(0);
    check(flow.admissionRoom).isNull();
  });

  test('blocked admission does not connect the room', () async {
    final flow = _ServerFlow(_ServerConnection());
    final container = _container(
      factory: _TrackFactory(),
      response: _joinResponse(
        token: 'token',
        isAlreadyPresent: false,
        admission: const AdmissionView(state: AdmissionViewState.blocked),
      ),
      flow: flow,
      sessionController: _SuccessfulSessionController.new,
      flowController: () => flow,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.retryableFailure);
    check(flow.connectionCount).equals(0);
    check(flow.admissionRoom).isNull();
  });

  test(
    'already admitted entry hands off without waiting for attendance sync',
    () async {
      final syncStarted = Completer<void>();
      final flow = _ServerFlow(
        _ServerConnection(),
        admission: _admittedAdmission,
        onSync: syncStarted.complete,
      );
      final container = _container(
        factory: _TrackFactory(),
        response: _joinResponse(token: 'token', isAlreadyPresent: false),
        flow: flow,
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await pumpEventQueue();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);

      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      await syncStarted.future;
      await pumpEventQueue();

      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
      check(
        identical(
          _SuccessfulSessionController.activatedRoom,
          flow.admissionRoom,
        ),
      ).isTrue();
      check(syncStarted.isCompleted).isTrue();
    },
  );

  test(
    'server admission transitions from waiting to an activated session',
    () async {
      final connection = _ServerConnection();
      final flow = _ServerFlow(
        connection,
        admission: const AdmissionView(state: AdmissionViewState.waiting),
      );
      final factory = _TrackFactory();
      final container = _container(
        factory: factory,
        response: _joinResponse(
          token: 'token',
          isAlreadyPresent: false,
          admission: const AdmissionView(state: AdmissionViewState.waiting),
        ),
        flow: flow,
        sessionController: _SuccessfulSessionController.new,
        flowController: () => flow,
      );
      addTearDown(() async {
        container.dispose();
        await pumpEventQueue();
        await flow.admission?.dispose();
      });
      await _waitForMedia(container);

      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.pending);
      flow.currentAdmission = _admittedAdmission;
      connection.events.add(ServerAdmissionConnectionEvent.notification);
      await pumpEventQueue();

      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
      check(flow.connectionCount).equals(1);
      check(
        identical(
          _SuccessfulSessionController.activatedRoom,
          flow.admissionRoom,
        ),
      ).isTrue();
      check(
        _SuccessfulSessionController.receivedMedia?.cameraTrack,
      ).equals(factory.videoTracks.single);
    },
  );

  test(
    'already-present response requires confirmation before joining',
    () async {
      final container = _container(
        factory: _TrackFactory(),
        response: _joinResponse(token: 'token', isAlreadyPresent: true),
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

  test('confirmed replacement joins through server admission', () async {
    final container = _container(
      factory: _TrackFactory(),
      response: _joinResponse(token: 'token', isAlreadyPresent: true),
      sessionController: _SuccessfulSessionController.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);
    final flow = container.read(preJoinFlowControllerProvider(_slug).notifier);

    check(
      await flow.requestJoin(),
    ).equals(PreJoinJoinOutcome.confirmationRequired);
    check(
      await flow.requestJoin(replaceExistingSession: true),
    ).equals(PreJoinJoinOutcome.pending);
    await pumpEventQueue();

    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
    check(_SuccessfulSessionController.activatedRoom).isNotNull();
  });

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
        response: _joinResponse(token: 'token', isAlreadyPresent: false),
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

  test('keeper verifies admission through one room before joining', () async {
    final flow = _ServerFlow(_ServerConnection());
    final container = _container(
      factory: _TrackFactory(),
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
      flow: flow,
      sessionController: _SuccessfulSessionController.new,
      keeperSlug: 'keeper',
      userSlug: 'keeper',
      flowController: () => flow,
    );
    addTearDown(container.dispose);
    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();
    check(outcome).equals(PreJoinJoinOutcome.pending);
    check(flow.connectionCount).equals(1);
    await pumpEventQueue();
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
  });

  test('successful join transfers the initialized preview tracks', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final outcome = await container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();

    check(outcome).equals(PreJoinJoinOutcome.pending);
    await pumpEventQueue();
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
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
        response: _joinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: () =>
            throw StateError('Session unavailable before media handoff'),
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final outcome = await container
          .read(preJoinFlowControllerProvider(_slug).notifier)
          .requestJoin();
      check(outcome).equals(PreJoinJoinOutcome.pending);
      await pumpEventQueue();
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
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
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

    check(outcome).equals(PreJoinJoinOutcome.pending);
    await pumpEventQueue();
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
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
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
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
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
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
        response: _joinResponse(token: 'token', isAlreadyPresent: false),
        sessionController: _SuccessfulSessionController.new,
        additionalSessionOptions: [
          const SessionOptions(
            sessionSlug: _slug,
            token: 'token',
            cameraEnabled: false,
            microphoneEnabled: true,
            speakerEnabled: true,
            cameraOptions: SessionController.defaultCameraCaptureOptions,
          ),
        ],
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
      check(await join).equals(PreJoinJoinOutcome.pending);
      await pumpEventQueue();
      check(
        container.read(preJoinFlowControllerProvider(_slug)).phase,
      ).equals(PreJoinFlowPhase.joined);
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
      response: _joinResponse(token: 'token', isAlreadyPresent: false),
      sessionController: _SuccessfulSessionController.new,
      shouldFailPrecache: () => failPrecache,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final flow = container.read(preJoinFlowControllerProvider(_slug).notifier);
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
    await pumpEventQueue();
    check(
      container.read(preJoinMediaControllerProvider(_slug)).transferred,
    ).equals(false);

    failPrecache = false;
    container.invalidate(sessionProvider(_slug));
    check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
    await pumpEventQueue();
    check(
      container.read(preJoinFlowControllerProvider(_slug)).phase,
    ).equals(PreJoinFlowPhase.joined);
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
        response: _joinResponse(token: 'token', isAlreadyPresent: false),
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

      check(outcome).equals(PreJoinJoinOutcome.pending);
      await pumpEventQueue();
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
