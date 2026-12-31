import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

void main() {
  test('each supported topic reaches exactly its feature owner', () {
    final chat = <SessionTransportPacket>[];
    final reactions = <SessionTransportPacket>[];
    final removals = <SessionTransportPacket>[];
    final admission = <SessionTransportEvent>[];
    final router = SessionPacketRouter(
      chat: chat.add,
      reaction: reactions.add,
      removal: removals.add,
      admission: admission.add,
    );
    final chatPacket = SessionTransportPacket(
      bytes: [1, 2],
      topic: SessionCommunicationTopics.chat.topic,
    );
    final reactionPacket = SessionTransportPacket(
      bytes: [1, 2],
      topic: SessionCommunicationTopics.emoji.topic,
    );
    final removalPacket = SessionTransportPacket(
      bytes: [1, 2],
      topic: SessionCommunicationTopics.participantRemoved.topic,
    );
    final admissionPacket = SessionTransportPacket(
      bytes: [1, 2],
      topic: AdmissionProtocol.topic,
    );
    final unsendPacket = SessionTransportPacket(
      bytes: [1, 2],
      topic: SessionCommunicationTopics.chatUnsend.topic,
    );

    router
      ..handle(TransportPacketReceived(chatPacket))
      ..handle(TransportPacketReceived(reactionPacket))
      ..handle(TransportPacketReceived(removalPacket))
      ..handle(TransportPacketReceived(admissionPacket))
      ..handle(TransportPacketReceived(unsendPacket));

    check(chat).deepEquals([chatPacket, unsendPacket]);
    check(reactions).deepEquals([reactionPacket]);
    check(removals).deepEquals([removalPacket]);
    check(admission).length.equals(1);
    check(
      (admission.single as TransportPacketReceived).packet,
    ).identicalTo(admissionPacket);
  });

  test(
    'unknown topics cannot reach chat, admission, reactions, or moderation',
    () {
      final handled = <Object>[];
      SessionPacketRouter(
        chat: handled.add,
        reaction: handled.add,
        removal: handled.add,
        admission: handled.add,
      ).handle(
        TransportPacketReceived(
          SessionTransportPacket(bytes: [1], topic: 'unknown'),
        ),
      );

      check(handled).isEmpty();
    },
  );

  test(
    'presence, metadata, and reconnect events go to admission without decoding as messages',
    () {
      final handledMessages = <SessionTransportPacket>[];
      final admission = <SessionTransportEvent>[];
      final router = SessionPacketRouter(
        chat: handledMessages.add,
        reaction: handledMessages.add,
        removal: handledMessages.add,
        admission: admission.add,
      );
      const participant = ParticipantInfo(
        sid: 'participant-sid',
        identity: 'participant',
        name: 'Participant',
      );
      const events = <SessionTransportEvent>[
        TransportParticipantChanged(participant, present: true),
        TransportParticipantChanged(participant, present: false),
        TransportMetadataChanged('{"status":"ended"}'),
        TransportConnectionChanged(
          SessionTransportConnectionState.reconnecting,
        ),
        TransportConnectionChanged(
          SessionTransportConnectionState.connected,
          reconnected: true,
        ),
      ];

      router
        ..handle(events[0])
        ..handle(events[1])
        ..handle(events[2])
        ..handle(events[3])
        ..handle(events[4]);

      check(handledMessages).isEmpty();
      check(admission).deepEquals(events);
    },
  );
}
