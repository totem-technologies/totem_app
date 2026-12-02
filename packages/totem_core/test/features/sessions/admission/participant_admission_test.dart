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
}
