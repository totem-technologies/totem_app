import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

export 'package:totem_core/features/sessions/models/session_chat_message.dart';
export 'package:totem_core/features/sessions/services/session_packet_router.dart'
    show SessionCommunicationTopics;

part 'session_messaging_controller.g.dart';

/// Thin compatibility facade. Feature owners hold state and implement protocols.
@riverpod
class SessionMessagingController extends _$SessionMessagingController {
  @override
  void build(SessionController session) {}

  void handleDataReceived(SessionTransportPacket packet) => SessionPacketRouter(
    chat: ref.read(sessionRuntimeProvider(session)).chat!.receive,
    reaction: ref.read(sessionRuntimeProvider(session)).reactions!.receive,
    removal: ref
        .read(sessionKeeperControllerProvider(session).notifier)
        .handleModerationPacket,
    admission: ref
        .read(sessionRuntimeProvider(session))
        .admission!
        .handleTransportEvent,
  ).handle(TransportPacketReceived(packet));

  Future<bool> sendMessage(String text, {String? recipientIdentity}) async =>
      await ref
          .read(sessionRuntimeProvider(session))
          .chat!
          .send(text, recipientIdentity: recipientIdentity) ==
      ChatSendOutcome.sent;
  Future<void> sendReaction(String emoji) =>
      ref.read(sessionRuntimeProvider(session)).reactions!.send(emoji);
  Future<void> sendAdmissionJoined(AdmissionRequest request) {
    if (!ref.mounted) {
      return Future.error(StateError('Session messaging is closed'));
    }
    return ref
        .read(sessionRuntimeProvider(session))
        .admission!
        .sendAdmissionJoined(request);
  }

  Future<void> sendAdmissionJoinFailed(AdmissionRequest request) {
    if (!ref.mounted) {
      return Future.error(StateError('Session messaging is closed'));
    }
    return ref
        .read(sessionRuntimeProvider(session))
        .admission!
        .sendAdmissionJoinFailed(request);
  }
}
