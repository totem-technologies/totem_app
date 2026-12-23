import 'package:totem_core/features/sessions/media/participant_info.dart';

class SessionChatMessage {
  const SessionChatMessage({
    required this.message,
    required this.timestamp,
    required this.id,
    required this.sender,
    this.senderIdentity,
    this.participant,
  });

  final String message;
  final int timestamp;
  final String id;
  final bool sender;

  /// Trusted sender identity assigned by the chat service.
  final String? senderIdentity;
  final ParticipantInfo? participant;

  bool isOwnedBy(String? identity) =>
      sender && identity != null && senderIdentity == identity;
}
