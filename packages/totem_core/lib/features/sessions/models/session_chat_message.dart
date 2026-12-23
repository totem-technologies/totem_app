import 'dart:convert';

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

  factory SessionChatMessage.fromMap(
    Map<String, dynamic> map,
    ParticipantInfo? participant, {
    String? senderIdentity,
  }) {
    return SessionChatMessage(
      message: map['message'] as String,
      timestamp: map['timestamp'] as int,
      id: map['id'] as String,
      participant: participant,
      sender: false,
      senderIdentity: senderIdentity,
    );
  }

  final String message;
  final int timestamp;
  final String id;
  final bool sender;

  /// Trusted LiveKit identity, set by the chat service and never serialized.
  final String? senderIdentity;
  final ParticipantInfo? participant;

  bool isOwnedBy(String? identity) =>
      sender && identity != null && senderIdentity == identity;

  Map<String, dynamic> toMap() {
    return {'message': message, 'timestamp': timestamp, 'id': id};
  }

  String toJson() => const JsonEncoder().convert(toMap());
}
