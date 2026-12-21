import 'package:flutter/foundation.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/core/api/api_client/models/peer_schema.dart';

import 'package:totem_core/features/messages/models/message.dart';

@immutable
class Conversation {
  const Conversation({
    required this.id,
    required this.peer,
    required this.updatedAt,
    this.lastMessage,
    this.unreadCount = 0,
    this.canSend = true,
  });

  factory Conversation.fromApi(
    ConversationSummarySchema conversation, {
    String? currentUserSlug,
  }) => Conversation(
    id: conversation.id,
    peer: conversation.peer,
    lastMessage: conversation.lastMessage == null
        ? null
        : Message.fromApi(
            conversation.lastMessage!,
            currentUserSlug: currentUserSlug,
          ),
    unreadCount: conversation.isUnread ? 1 : 0,
    canSend: conversation.canSend,
    updatedAt:
        conversation.latestActivityAt ??
        conversation.lastMessage?.sentAt ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );

  final String id;
  final PeerSchema? peer;
  final Message? lastMessage;
  final int unreadCount;
  final DateTime updatedAt;
  final bool canSend;

  Conversation copyWith({
    PeerSchema? peer,
    String? id,
    ValueGetter<Message?>? lastMessage,
    int? unreadCount,
    DateTime? updatedAt,
    bool? canSend,
  }) {
    return Conversation(
      id: id ?? this.id,
      peer: peer ?? this.peer,
      lastMessage: lastMessage != null ? lastMessage() : this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      updatedAt: updatedAt ?? this.updatedAt,
      canSend: canSend ?? this.canSend,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Conversation &&
          id == other.id &&
          peer == other.peer &&
          lastMessage == other.lastMessage &&
          unreadCount == other.unreadCount &&
          updatedAt == other.updatedAt &&
          canSend == other.canSend;

  @override
  int get hashCode =>
      Object.hash(id, peer, lastMessage, unreadCount, updatedAt, canSend);
}
