import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:degenerate_runtime/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart'
    as session_state;
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../../../setup.dart';

class _Session extends Mock implements SessionController {}

class _Transport extends Mock implements SessionTransport {}

class _ControlledClient implements ApiClient {
  _ControlledClient(this.base);

  final RecordingClient base;
  Completer<ApiResponse>? nextSnapshot;
  Completer<ApiResponse>? pendingSnapshot;
  Completer<void>? snapshotStarted;

  @override
  Future<ApiResponse> send(ApiRequest request) {
    if (request.method == 'GET' &&
        request.path.endsWith('/admission') &&
        nextSnapshot != null) {
      base.requests.add(request);
      snapshotStarted!.complete();
      final response = nextSnapshot!;
      nextSnapshot = null;
      pendingSnapshot = response;
      return response.future;
    }
    return base.send(request);
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) =>
      base.sendStreaming(request);
  @override
  Uri get baseUrl => base.baseUrl;
  @override
  Future<void> close() => base.close();
}

RoomState _room(String keeper) => RoomState(
  keeper: keeper,
  nextSpeaker: const Omittable(''),
  currentSpeaker: const Omittable(''),
  status: RoomStatus.active,
  turnState: TurnState.idle,
  sessionSlug: 'session',
  statusDetail: const RoomStateStatusDetailActive(ActiveDetail()),
  talkingOrder: const [],
  version: 1,
  roundNumber: 1,
);

AdmissionSnapshot _snapshot({List<AdmissionEntry> waiting = const []}) =>
    AdmissionSnapshot(
      approvalRequired: true,
      waiting: waiting,
      permanentlyDeclined: const [],
      admitted: const ['keeper', 'guest'],
      capacity: 10,
    );

AdmissionEntry _entry(String id) => AdmissionEntry.fromJson({
  'request_id': id,
  'user': const {
    'slug': 'guest',
    'profile_avatar_type': 'boring',
    'date_created': '2026-01-01T00:00:00Z',
  },
});

class _Harness {
  _Harness() {
    when(() => session.transport).thenReturn(transport);
    when(() => transport.localIdentity).thenAnswer((_) => keeperIdentity);
    state = _state('keeper');
    when(() => session.admissionState).thenAnswer((_) => state);
    when(() => session.options).thenReturn(
      const session_state.SessionOptions(
        sessionSlug: 'session',
        token: '',
        cameraEnabled: false,
        microphoneEnabled: false,
        speakerEnabled: true,
        cameraOptions: SessionController.defaultCameraCaptureOptions,
      ),
    );
    when(() => session.session).thenReturn(null);
    client = RecordingClient(
      onRequest: (request) {
        if (request.method == 'GET' && failSnapshots) {
          throw StateError('temporary failure');
        }
        if (request.method == 'POST' &&
            request.path.endsWith('/admission/decision')) {
          current = _snapshot();
        }
        return ApiResponse(statusCode: 200, body: jsonEncode(current.toJson()));
      },
    );
    controlledClient = _ControlledClient(client);
    container = ProviderContainer(
      overrides: [
        apiServiceProvider.overrideWithValue(
          ClientApi(ApiConfig(client: controlledClient)),
        ),
      ],
    );
    service = container.read(
      Provider<SessionAdmissionService>(
        (ref) => SessionAdmissionService(ref, session),
      ),
    );
  }

  session_state.SessionRoomState _state(String keeper) =>
      session_state.SessionRoomState(
        connection: const session_state.ConnectionState(
          phase: session_state.SessionPhase.connected,
          state: session_state.RoomConnectionState.connected,
        ),
        participants: const session_state.ParticipantsState(),
        turn: session_state.SessionTurnState(roomState: _room(keeper)),
      );

  final session = _Session();
  final transport = _Transport();
  String keeperIdentity = 'keeper';
  final AdmissionEntry entry = _entry('request');
  late AdmissionSnapshot current = _snapshot(waiting: [entry]);
  bool failSnapshots = false;
  late RecordingClient client;
  late _ControlledClient controlledClient;
  late session_state.SessionRoomState state;
  late final ProviderContainer container;
  late final SessionAdmissionService service;

  void delayNextSnapshot() {
    controlledClient.snapshotStarted = Completer<void>();
    controlledClient.nextSnapshot = Completer<ApiResponse>();
  }

  Future<void> waitForSnapshot() => controlledClient.snapshotStarted!.future;

  void completeSnapshot(AdmissionSnapshot snapshot) =>
      controlledClient.pendingSnapshot!.complete(
        ApiResponse(statusCode: 200, body: jsonEncode(snapshot.toJson())),
      );

  void setKeeper(String identity) {
    keeperIdentity = identity;
    state = _state(identity);
  }

  Future<void> dispose() async {
    await service.close();
    container.dispose();
  }
}

void main() {
  setupAppConfig();
  late _Harness harness;
  setUp(() => harness = _Harness());
  tearDown(() => harness.dispose());

  test('successful Keeper action refreshes waiting requests', () async {
    await harness.service.setApprovalRequired(false);

    check(harness.service.error).isNull();
    check(
      harness.service.requests.map((entry) => entry.requestId).toList(),
    ).deepEquals(['request']);
    check(
      harness.client.requests.map((request) => request.method).toList(),
    ).deepEquals(['PATCH', 'GET']);
  });

  test(
    'refresh failure preserves the last snapshot and reports an error',
    () async {
      await harness.service.setApprovalRequired(false);
      harness.failSnapshots = true;

      await harness.service.setApprovalRequired(true);

      check(
        harness.service.requests.map((entry) => entry.requestId).toList(),
      ).deepEquals(['request']);
      check(harness.service.error).isNotNull();
    },
  );

  test('authority away and back cannot commit an old refresh', () async {
    harness.delayNextSnapshot();
    harness.service.sync();
    await harness.waitForSnapshot();

    harness.setKeeper('new-keeper');
    harness.service.sync();
    harness.setKeeper('keeper');
    harness.service.sync();
    harness.completeSnapshot(_snapshot(waiting: [_entry('stale')]));
    await harness.service.synchronized;

    check(
      harness.service.requests.map((entry) => entry.requestId).toList(),
    ).deepEquals(['request']);
    check(
      harness.client.requests.where((request) => request.method == 'GET'),
    ).length.equals(2);
  });

  test('mutation refresh follows an older in-flight snapshot', () async {
    await harness.service.setApprovalRequired(false);
    harness.delayNextSnapshot();
    harness.service.sync();
    await harness.waitForSnapshot();

    final mutation = harness.service.decide(
      harness.entry,
      AdmissionDecisionInputDecision.approve,
    );
    harness.completeSnapshot(_snapshot(waiting: [harness.entry]));
    await mutation;
    await harness.service.synchronized;

    check(harness.service.requests).isEmpty();
    check(
      harness.client.requests.where((request) => request.method == 'GET'),
    ).length.equals(3);
  });

  test('decision targets the request ID and refreshes the snapshot', () async {
    await harness.service.setApprovalRequired(false);
    await harness.service.decide(
      harness.entry,
      AdmissionDecisionInputDecision.approve,
    );

    final decision = harness.client.requests.firstWhere(
      (request) => request.path.endsWith('/admission/decision'),
    );
    check(decision.path).endsWith('/admission/decision');
    final body = jsonDecode(decision.body! as String) as Map<String, dynamic>;
    check(decision.method).equals('POST');
    check(body['request_ids'] as List<dynamic>).deepEquals(['request']);
    check(harness.service.requests).isEmpty();
    check(harness.service.error).isNull();
  });
}
