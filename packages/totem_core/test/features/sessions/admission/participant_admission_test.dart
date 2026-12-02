import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/participant_admission.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../transport/fake_session_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'temporary and permanent declines have distinct admission outcomes',
    () async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.connected;
      final temporary = ParticipantAdmission(
        transport: transport,
        view: const AdmissionView(
          state: AdmissionViewState.notWaiting,
          reason: Omittable('declined'),
        ),
        load: () async => const AdmissionView(state: AdmissionViewState.closed),
        synchronize: () async {},
      );
      final permanent = ParticipantAdmission(
        transport: transport,
        view: const AdmissionView(
          state: AdmissionViewState.blocked,
          reason: Omittable('declined'),
        ),
        load: () async => const AdmissionView(state: AdmissionViewState.closed),
        synchronize: () async {},
      );

      check(temporary.status).equals(AdmissionStatus.declined);
      check(permanent.status).equals(AdmissionStatus.denied);

      temporary.dispose();
      permanent.dispose();
      await transport.dispose();
    },
  );

  testWidgets(
    'a disconnect already present at startup resolves the server outcome',
    (tester) async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.disconnected;
      var loads = 0;
      final admission = ParticipantAdmission(
        transport: transport,
        view: const AdmissionView(state: AdmissionViewState.waiting),
        load: () async {
          loads++;
          return const AdmissionView(
            state: AdmissionViewState.notWaiting,
            reason: Omittable('declined'),
          );
        },
        synchronize: () async {},
      );

      check(await admission.start()).equals(AdmissionStatus.declined);
      check(loads).equals(1);
      admission.dispose();
      await transport.dispose();
    },
  );

  testWidgets(
    'a disconnect stays a network failure when the server still reports waiting',
    (tester) async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.connected;
      final initialLoad = Completer<AdmissionView>();
      var loads = 0;
      const waiting = AdmissionView(state: AdmissionViewState.waiting);
      final admission = ParticipantAdmission(
        transport: transport,
        view: waiting,
        load: () {
          loads++;
          return loads == 1 ? initialLoad.future : Future.value(waiting);
        },
        synchronize: () async {},
      );
      final result = admission.start();

      transport.emit(
        const TransportConnectionChanged(
          SessionTransportConnectionState.disconnected,
        ),
      );
      initialLoad.complete(waiting);

      check(await result).equals(AdmissionStatus.failed);
      check(loads).equals(2);
      admission.dispose();
      await transport.dispose();
    },
  );

  test(
    'admitted view waits for effective local permissions without reconnecting',
    () async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.connected;
      const participant = ParticipantInfo(
        sid: 'local-sid',
        identity: 'local',
        name: 'Guest',
        isLocal: true,
      );
      transport.participants = const [participant];
      final admission = ParticipantAdmission(
        transport: transport,
        view: const AdmissionView(state: AdmissionViewState.admitted),
        load: () async =>
            const AdmissionView(state: AdmissionViewState.admitted),
        synchronize: () async {},
      );
      final result = admission.start();

      check(admission.status).equals(AdmissionStatus.pending);
      transport.emit(const TransportParticipantUpdated(participant));
      check(admission.status).equals(AdmissionStatus.pending);
      check(transport.connectCalls).equals(0);

      transport.participants = const [
        ParticipantInfo(
          sid: 'local-sid',
          identity: 'local',
          name: 'Guest',
          isLocal: true,
          canPublish: true,
          canSubscribe: true,
          canPublishData: true,
        ),
      ];
      transport.emit(
        TransportParticipantUpdated(transport.participants.single),
      );
      check(await result).equals(AdmissionStatus.approved);
      check(transport.connectCalls).equals(0);
      admission.dispose();
      await transport.dispose();
    },
  );

  testWidgets(
    'entry does not wait for attendance, and a failed sync is retried',
    (tester) async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.connected;
      var syncs = 0;
      var loads = 0;
      final admission = ParticipantAdmission(
        transport: transport,
        view: const AdmissionView(state: AdmissionViewState.admitted),
        load: () async {
          loads++;
          return const AdmissionView(state: AdmissionViewState.admitted);
        },
        synchronize: () async {
          syncs++;
          if (syncs == 1) throw StateError('LiveKit is still connecting');
        },
      );
      check(await admission.start()).equals(AdmissionStatus.approved);
      check(syncs).equals(1);
      check(loads).equals(0);
      await tester.pump(const Duration(seconds: 4));
      check(syncs).equals(2);
      await tester.pump(const Duration(seconds: 12));
      check(syncs).equals(2);
      check(loads).equals(1);
      admission.dispose();
      await transport.dispose();
    },
  );

  testWidgets(
    'a restricted reconnect repairs permissions after attendance succeeded',
    (tester) async {
      final transport = FakeSessionTransport()
        ..connectionState = SessionTransportConnectionState.connected;
      final admitted = transport.participants.single;
      const view = AdmissionView(state: AdmissionViewState.admitted);
      var syncs = 0;
      var loads = 0;
      var losses = 0;
      final admission = ParticipantAdmission(
        transport: transport,
        view: view,
        load: () async {
          loads++;
          if (loads == 1) {
            throw StateError('Admission read temporarily unavailable');
          }
          return view;
        },
        synchronize: () async {
          syncs++;
          if (syncs == 2) throw StateError('LiveKit is still reconnecting');
          if (syncs == 3) transport.emit(TransportParticipantUpdated(admitted));
        },
      )..listenForAccessLoss((_) => losses++);
      addTearDown(transport.dispose);
      addTearDown(admission.dispose);
      check(await admission.start()).equals(AdmissionStatus.approved);
      await tester.pump();
      check(syncs).equals(1);

      transport
        ..emit(
          const TransportConnectionChanged(
            SessionTransportConnectionState.reconnecting,
          ),
        )
        ..participants = const [
          ParticipantInfo(
            sid: 'local',
            identity: 'local',
            name: 'Guest',
            isLocal: true,
            canPublish: true,
            canSubscribe: true,
          ),
        ]
        ..emit(
          const TransportConnectionChanged(
            SessionTransportConnectionState.connected,
            reconnected: true,
          ),
        );
      await tester.pump();

      check(admission.status).equals(AdmissionStatus.pending);
      check(syncs).equals(2);
      await tester.pump(const Duration(seconds: 4));
      check(admission.status).equals(AdmissionStatus.approved);
      check(syncs).equals(3);
      final loadsAfterRecovery = loads;
      check(loadsAfterRecovery >= 2).isTrue();
      await tester.pump(const Duration(seconds: 16));
      check(syncs).equals(3);
      check(loads).equals(loadsAfterRecovery);
      check(losses).equals(0);
      check(transport.connectCalls).equals(0);
    },
  );
}
