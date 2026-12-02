import 'package:checks/checks.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart'
    as session_state;

import 'package:totem_core/features/sessions/repositories/keeper_admission_repository.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

class _Session extends Mock implements SessionController {}

class _Transport extends Mock implements SessionTransport {}

class _Repository extends Mock implements KeeperAdmissionRepository {}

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
    when(() => transport.localIdentity).thenReturn('keeper');
    state = session_state.SessionRoomState(
      connection: const session_state.ConnectionState(
        phase: session_state.SessionPhase.connected,
        state: session_state.RoomConnectionState.connected,
      ),
      participants: const session_state.ParticipantsState(),
      turn: session_state.SessionTurnState(roomState: room),
    );
    when(() => session.admissionState).thenReturn(state);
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
    when(() => session.updateAdmittedMediaRecipients(any())).thenReturn(null);
    when(
      () => repository.snapshot(sessionSlug: 'session'),
    ).thenAnswer((_) async => _snapshot(waiting: [entry]));
    container = ProviderContainer(
      overrides: [
        keeperAdmissionRepositoryProvider.overrideWithValue(repository),
      ],
    );
    service = container.read(
      Provider<SessionAdmissionService>(
        (ref) => SessionAdmissionService(ref, session),
      ),
    );
  }

  final session = _Session();
  final transport = _Transport();
  final repository = _Repository();
  final RoomState room = _room('keeper');
  late final session_state.SessionRoomState state;
  final AdmissionEntry entry = _entry('request');
  late final ProviderContainer container;
  late final SessionAdmissionService service;

  Future<void> dispose() async {
    await service.close();
    container.dispose();
  }
}

void main() {
  late _Harness harness;
  setUp(() => harness = _Harness());
  tearDown(() => harness.dispose());

  test(
    'successful Keeper action refreshes waiting requests and recipients',
    () async {
      when(
        () => harness.repository.setApprovalRequired(
          sessionSlug: 'session',
          approvalRequired: false,
        ),
      ).thenAnswer((_) async {});

      await harness.service.setApprovalRequired(false);

      check(harness.service.error).isNull();
      check(
        harness.service.requests.map((entry) => entry.requestId).toList(),
      ).deepEquals(['request']);
      check(
        harness.service.serverDataRecipients,
      ).isNotNull().unorderedEquals({'keeper', 'guest'});
    },
  );

  test('decision targets the request ID and refreshes the snapshot', () async {
    when(
      () => harness.repository.setApprovalRequired(
        sessionSlug: 'session',
        approvalRequired: false,
      ),
    ).thenAnswer((_) async {});
    await harness.service.setApprovalRequired(false);
    when(
      () => harness.repository.decide(
        sessionSlug: 'session',
        requestIds: ['request'],
        decision: AdmissionDecisionInputDecision.approve,
      ),
    ).thenAnswer((_) async {});
    when(
      () => harness.repository.snapshot(sessionSlug: 'session'),
    ).thenAnswer((_) async => _snapshot());

    await harness.service.decide(
      harness.entry,
      AdmissionDecisionInputDecision.approve,
    );
    verify(
      () => harness.repository.decide(
        sessionSlug: 'session',
        requestIds: ['request'],
        decision: AdmissionDecisionInputDecision.approve,
      ),
    ).called(1);
    check(harness.service.requests).isEmpty();
    check(harness.service.error).isNull();
  });
}
