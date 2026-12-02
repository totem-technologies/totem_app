import 'dart:async';
import 'dart:convert';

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
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/permissions/adapters/media_permission_adapter.dart';
import 'package:totem_core/features/permissions/platform_info.dart';
import 'package:totem_core/features/sessions/admission/participant_admission.dart';
import 'package:totem_core/features/sessions/controllers/core/join_media_owner.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/media/session_transport_factory_provider.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_flow_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../../../auth/controllers/auth_controller_mock.dart';
import '../../../setup.dart';
import '../../permissions/fake_media_permission_adapter.dart';
import '../livekit_mocks.dart';
import '../transport/fake_session_transport.dart';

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

class _UnavailableTrackFactory extends PreJoinPreviewTrackFactory {
  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) => throw Exception('NotFoundError: no camera is available');

  @override
  Future<LocalAudioTrack?> createAudioTrack() =>
      throw Exception('Audio engine returned error code: -9001');
}

class _DelayedUnavailableTrackFactory extends PreJoinPreviewTrackFactory {
  final cameraStarted = Completer<void>();
  final cameraGate = Completer<void>();

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    cameraStarted.complete();
    await cameraGate.future;
    throw Exception('NotFoundError: no camera is available');
  }

  @override
  Future<LocalAudioTrack?> createAudioTrack() async =>
      MockPreJoinLocalAudioTrack();
}

const _admitted = AdmissionView(state: AdmissionViewState.admitted);
const _admittedResponse = JoinResponse(
  token: 'token',
  isAlreadyPresent: false,
  admission: _admitted,
);
const _waitingResponse = JoinResponse(
  token: 'token',
  isAlreadyPresent: false,
  admission: AdmissionView(
    state: AdmissionViewState.waiting,
    requestId: Omittable('request-uuid'),
  ),
);

class _AdmissionApi implements ApiClient {
  AdmissionView view = _admitted;
  bool failCancellation = false;
  final requests = <ApiRequest>[];

  @override
  Uri get baseUrl => Uri.parse('https://example.test');
  @override
  Future<ApiResponse> send(ApiRequest request) async {
    requests.add(request);
    if (request.method == 'DELETE' && failCancellation) {
      return ApiResponse(
        statusCode: 500,
        body: '{"code":"livekit_error","message":"Unavailable"}',
      );
    }
    return request.path.endsWith('/me')
        ? ApiResponse(statusCode: 200, body: jsonEncode(view.toJson()))
        : ApiResponse(statusCode: 204, body: '');
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) =>
      throw UnsupportedError('Not streaming');
  @override
  Future<void> close() async {}
}

class _SuccessfulSessionController extends SessionController {
  static SessionJoinMedia? receivedMedia;
  static SessionTransport? receivedTransport;
  static ParticipantAdmission? observation;

  @override
  SessionRoomState build(SessionOptions options) {
    ref.onDispose(() {
      observation?.dispose();
      unawaited(receivedTransport?.dispose());
    });
    return _sessionState;
  }

  @override
  Future<SessionJoinResult> adoptConnectedSession(
    ConnectedSessionLease lease, {
    SessionJoinMedia? joinMedia,
    ParticipantAdmission? participantAdmission,
  }) async {
    receivedMedia = joinMedia;
    receivedTransport = lease.claim();
    observation = participantAdmission;
    return SessionJoinResult.success;
  }
}

class _RetryableSessionController extends _SuccessfulSessionController {
  static int resets = 0;
  static Completer<void>? resetStarted;
  static Completer<void>? resetGate;

  @override
  Future<SessionJoinResult> adoptConnectedSession(
    ConnectedSessionLease lease, {
    SessionJoinMedia? joinMedia,
    ParticipantAdmission? participantAdmission,
  }) async {
    await super.adoptConnectedSession(
      lease,
      joinMedia: joinMedia,
      participantAdmission: participantAdmission,
    );
    await JoinMediaOwner().retain(joinMedia).dispose();
    return SessionJoinResult.retryableFailure;
  }

  @override
  Future<bool> resetAfterFailedJoin() async {
    resets++;
    resetStarted?.complete();
    await resetGate?.future;
    _SuccessfulSessionController.observation?.dispose();
    await _SuccessfulSessionController.receivedTransport?.dispose();
    return true;
  }
}

ProviderContainer _container({
  required PreJoinPreviewTrackFactory factory,
  required JoinResponse response,
  required ValueGetter<SessionController> sessionController,
  Future<JoinResponse> Function()? getToken,
  bool Function()? shouldFailPrecache,
  Future<void>? precacheGate,
  FakeSessionTransportFactory? transportFactory,
  _AdmissionApi? api,
}) {
  final transport = transportFactory ?? FakeSessionTransportFactory();
  return ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        apiServiceProvider.overrideWithValue(
          ClientApi(ApiConfig(client: api ?? _AdmissionApi())),
        ),
        sessionTransportFactoryProvider.overrideWith((_, _) => transport),
        platformInfoProvider.overrideWithValue(
          const WebPlatform(browser: WebBrowser.chrome, os: HostOs.macos),
        ),
        mediaPermissionAdapterProvider.overrideWithValue(
          FakeMediaPermissionAdapter(),
        ),
        preJoinPreviewTrackFactoryProvider.overrideWithValue(factory),
        sessionTokenProvider(
          _slug,
        ).overrideWith((_) => getToken?.call() ?? Future.value(response)),
        sessionProvider(_slug).overrideWith((_) async {
          await precacheGate;
          if (shouldFailPrecache?.call() ?? false) {
            throw StateError('Precache failed');
          }
          return _event(keeperSlug: 'local');
        }),
        sessionControllerProvider.overrideWith2((_) => sessionController()),
        authControllerProvider.overrideWith(
          () => FakeAuthController(
            AuthState.authenticated(
              user: UserSchema(
                email: 'guest@example.com',
                slug: const Omittable('local'),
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
    ..listen(preJoinMediaControllerProvider(_slug), (_, _) {})
    ..listen(preJoinFlowControllerProvider(_slug), (_, _) {});
}

Future<void> _waitForMedia(ProviderContainer container) =>
    container.read(preJoinMediaControllerProvider(_slug).notifier).settled();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupAppConfig);
  setUp(() {
    _SuccessfulSessionController.receivedMedia = null;
    _SuccessfulSessionController.receivedTransport = null;
    _SuccessfulSessionController.observation = null;
  });

  test(
    'approval hands the same connected room and preview tracks to the session',
    () async {
      final factory = _TrackFactory();
      const restricted = ParticipantInfo(
        sid: 'local',
        identity: 'local',
        name: 'Guest',
        isLocal: true,
      );
      final transportFactory = FakeSessionTransportFactory(
        configure: (t) => t.participants = [restricted],
      );
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final container = _container(
        factory: factory,
        response: _waitingResponse,
        sessionController: _SuccessfulSessionController.new,
        transportFactory: transportFactory,
        api: api,
      );
      addTearDown(container.dispose);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = transportFactory.created.single;
      check(_SuccessfulSessionController.receivedTransport).isNull();
      final joined = Completer<void>();
      container.listen(preJoinFlowControllerProvider(_slug), (_, state) {
        if (state.phase == PreJoinFlowPhase.joined) joined.complete();
      });
      api.view = _admitted;
      transport.emit(
        TransportPacketReceived(
          SessionTransportPacket(
            bytes: Uint8List(0),
            topic: sessionAdmissionV2Topic,
          ),
        ),
      );
      await pumpEventQueue();
      check(_SuccessfulSessionController.receivedTransport).isNull();
      transport.emit(
        const TransportParticipantUpdated(
          ParticipantInfo(
            sid: 'local',
            identity: 'local',
            name: 'Guest',
            isLocal: true,
            canPublish: true,
            canSubscribe: true,
            canPublishData: true,
          ),
        ),
      );
      await joined.future;
      check(transport.connectCalls).equals(1);
      check(transport.autoSubscribe).equals(true);
      check(_SuccessfulSessionController.receivedTransport).equals(transport);
      check(
        _SuccessfulSessionController.receivedMedia?.cameraTrack,
      ).equals(factory.videoTracks.single);
      check(
        _SuccessfulSessionController.receivedMedia?.microphoneTrack,
      ).equals(factory.audioTracks.single);
    },
  );

  test(
    'temporary decline releases the waiting-room connection as a retryable outcome',
    () async {
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final factory = FakeSessionTransportFactory();
      final container = _container(
        factory: _TrackFactory(),
        response: _waitingResponse,
        sessionController: _SuccessfulSessionController.new,
        transportFactory: factory,
        api: api,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final provider = preJoinFlowControllerProvider(_slug);
      final flow = container.read(provider.notifier);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = factory.created.single;
      await pumpEventQueue();

      api.view = const AdmissionView(
        state: AdmissionViewState.notWaiting,
        reason: Omittable('declined'),
      );
      transport.emit(
        TransportPacketReceived(
          SessionTransportPacket(
            bytes: Uint8List(0),
            topic: sessionAdmissionV2Topic,
          ),
        ),
      );
      await pumpEventQueue();

      check(
        container.read(provider).admissionStatus,
      ).equals(AdmissionStatus.declined);
      check(container.read(provider).phase).equals(PreJoinFlowPhase.idle);
      check(transport.underlyingDisposals).equals(1);
      check(
        api.requests.where((request) => request.method == 'DELETE'),
      ).isEmpty();
    },
  );

  test(
    'a disconnect before its admission notification resolves the server outcome first',
    () async {
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final factory = FakeSessionTransportFactory();
      final container = _container(
        factory: _TrackFactory(),
        response: _waitingResponse,
        sessionController: _SuccessfulSessionController.new,
        transportFactory: factory,
        api: api,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final provider = preJoinFlowControllerProvider(_slug);
      final flow = container.read(provider.notifier);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final transport = factory.created.single;
      await pumpEventQueue();

      api.view = const AdmissionView(
        state: AdmissionViewState.notWaiting,
        reason: Omittable('declined'),
      );
      transport.emit(
        const TransportConnectionChanged(
          SessionTransportConnectionState.disconnected,
          reason: SessionTransportDisconnectReason.participantRemoved,
        ),
      );
      await pumpEventQueue();

      check(
        container.read(provider).admissionStatus,
      ).equals(AdmissionStatus.declined);

      check(transport.underlyingDisposals).equals(1);
    },
  );

  test(
    'a declined participant can re-enter with a fresh token and connection',
    () async {
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final factory = FakeSessionTransportFactory();
      var tokenRequests = 0;
      final container = _container(
        factory: _TrackFactory(),
        response: _waitingResponse,
        getToken: () async {
          tokenRequests++;
          return JoinResponse(
            token: 'token-$tokenRequests',
            isAlreadyPresent: false,
            admission: AdmissionView(
              state: AdmissionViewState.waiting,
              requestId: Omittable('request-$tokenRequests'),
              reason: const Omittable('requires_reapproval'),
            ),
          );
        },
        sessionController: _SuccessfulSessionController.new,
        transportFactory: factory,
        api: api,
      );
      addTearDown(container.dispose);
      await _waitForMedia(container);
      final provider = preJoinFlowControllerProvider(_slug);
      final flow = container.read(provider.notifier);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final first = factory.created.single;
      await pumpEventQueue();

      api.view = const AdmissionView(
        state: AdmissionViewState.notWaiting,
        reason: Omittable('declined'),
      );
      first.emit(
        TransportPacketReceived(
          SessionTransportPacket(
            bytes: Uint8List(0),
            topic: sessionAdmissionV2Topic,
          ),
        ),
      );
      await pumpEventQueue();
      check(first.underlyingDisposals).equals(1);

      api.view = const AdmissionView(
        state: AdmissionViewState.waiting,
        requestId: Omittable('request-2'),
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      final second = factory.created.last;
      check(tokenRequests).equals(2);
      check(second.lastConnectedToken).equals('token-2');
      check(identical(second, first)).isFalse();
      final joined = Completer<void>();
      container.listen(provider, (_, state) {
        if (state.phase == PreJoinFlowPhase.joined && !joined.isCompleted) {
          joined.complete();
        }
      });

      api.view = const AdmissionView(state: AdmissionViewState.admitted);
      second.emit(
        TransportPacketReceived(
          SessionTransportPacket(
            bytes: Uint8List(0),
            topic: sessionAdmissionV2Topic,
          ),
        ),
      );
      await joined.future;

      check(container.read(provider).phase).equals(PreJoinFlowPhase.joined);
      check(
        factory.created.map((t) => t.lastConnectedToken),
      ).deepEquals(['token-1', 'token-2']);
      check(_SuccessfulSessionController.receivedTransport).equals(second);
    },
  );

  test(
    'explicit entry again gets a fresh token and waits for reapproval',
    () async {
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final factory = FakeSessionTransportFactory();
      var authorizations = 0;
      final container = _container(
        factory: _TrackFactory(),
        response: _waitingResponse,
        getToken: () async {
          authorizations++;
          return _waitingResponse.copyWith(
            token: 'token-$authorizations',
            admission: const AdmissionView(
              state: AdmissionViewState.waiting,
              requestId: Omittable('request-uuid'),
              reason: Omittable('requires_reapproval'),
            ),
          );
        },
        sessionController: _SuccessfulSessionController.new,
        transportFactory: factory,
        api: api,
      );
      addTearDown(container.dispose);
      final provider = preJoinFlowControllerProvider(_slug);
      check(
        await container.read(provider.notifier).requestJoin(),
      ).equals(PreJoinJoinOutcome.pending);
      // The router recreates the pre-join flow. Django may reuse the waiting UUID.
      container.invalidate(provider);
      final rejoin = container.read(provider.notifier);
      check(await rejoin.requestJoin()).equals(PreJoinJoinOutcome.pending);
      check(container.read(provider).phase).equals(PreJoinFlowPhase.pending);
      check(
        factory.created.map((transport) => transport.lastConnectedToken),
      ).deepEquals(['token-1', 'token-2']);
      check(factory.created.first.underlyingDisposals).equals(1);
      check(_SuccessfulSessionController.receivedTransport).isNull();
      check(
        api.requests.where((request) => request.method == 'DELETE'),
      ).isEmpty();

      await rejoin.cancelAdmission();
      check(
        api.requests
            .where((request) => request.method == 'DELETE')
            .single
            .path
            .endsWith('/entries/request-uuid'),
      ).isTrue();
      check(factory.created.last.underlyingDisposals).equals(1);
    },
  );

  test(
    'failed cancellation leaves locally without claiming server cancellation',
    () async {
      final tracks = _TrackFactory();
      final api = _AdmissionApi()
        ..view = _waitingResponse.admission
        ..failCancellation = true;
      final factory = FakeSessionTransportFactory();
      final container = _container(
        factory: tracks,
        response: _waitingResponse,
        sessionController: _SuccessfulSessionController.new,
        transportFactory: factory,
        api: api,
      );
      addTearDown(container.dispose);
      final provider = preJoinFlowControllerProvider(_slug);
      final flow = container.read(provider.notifier);
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);

      await flow.cancelAdmission();
      check(container.read(provider).phase).equals(PreJoinFlowPhase.idle);
      check(container.read(provider).admissionStatus).isNull();
      check(
        api.requests
            .where((request) => request.method == 'DELETE')
            .single
            .path
            .endsWith('/entries/request-uuid'),
      ).isTrue();
      check(factory.created.single.underlyingDisposals).equals(1);
      verify(tracks.videoTracks.single.dispose).called(1);
      verify(tracks.audioTracks.single.dispose).called(1);
    },
  );

  test(
    'cancelling while waiting deletes the original request and releases the connection',
    () async {
      final api = _AdmissionApi()..view = _waitingResponse.admission;
      final transportFactory = FakeSessionTransportFactory();
      final container = _container(
        factory: _TrackFactory(),
        response: _waitingResponse,
        sessionController: _SuccessfulSessionController.new,
        transportFactory: transportFactory,
        api: api,
      );
      addTearDown(container.dispose);
      final flow = container.read(
        preJoinFlowControllerProvider(_slug).notifier,
      );
      check(await flow.requestJoin()).equals(PreJoinJoinOutcome.pending);
      await flow.cancelAdmission();
      check(
        api.requests
            .where((request) => request.method == 'DELETE')
            .single
            .path
            .endsWith('/entries/request-uuid'),
      ).isTrue();
      check(transportFactory.created.single.underlyingDisposals).equals(1);
      check(
        container.read(preJoinFlowControllerProvider(_slug)).admissionStatus,
      ).equals(AdmissionStatus.cancelled);
    },
  );

  test(
    'already-present response requires confirmation before joining',
    () async {
      final container = _container(
        factory: _TrackFactory(),
        response: const JoinResponse(
          token: 'token',
          isAlreadyPresent: true,
          admission: _admitted,
        ),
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
        response: _admittedResponse,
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

  test('successful join transfers the initialized preview tracks', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: _admittedResponse,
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

  test('X3: a lost camera still joins, without it', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: factory,
      response: _admittedResponse,
      sessionController: _SuccessfulSessionController.new,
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
      response: _admittedResponse,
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

  test('W9: a microphone lost while the session loads still blocks', () async {
    final factory = _TrackFactory();
    _SuccessfulSessionController.receivedMedia = null;
    final precache = Completer<void>();
    final container = _container(
      factory: factory,
      response: _admittedResponse,
      sessionController: _SuccessfulSessionController.new,
      precacheGate: precache.future,
    );
    addTearDown(container.dispose);
    await _waitForMedia(container);

    final joining = container
        .read(preJoinFlowControllerProvider(_slug).notifier)
        .requestJoin();
    await pumpEventQueue();
    factory.audioTracks.single.mockMediaStreamTrack.onEnded?.call();
    precache.complete();
    final outcome = await joining;

    check(outcome).equals(PreJoinJoinOutcome.microphoneNeeded);
    check(_SuccessfulSessionController.receivedMedia).isNull();
  });

  test('X4: no microphone prevents joining', () async {
    _SuccessfulSessionController.receivedMedia = null;
    final container = _container(
      factory: _UnavailableTrackFactory(),
      response: _admittedResponse,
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
        response: _admittedResponse,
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
      response: _admittedResponse,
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
        response: _admittedResponse,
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
