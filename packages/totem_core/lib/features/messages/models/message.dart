import 'package:totem_core/core/api/api_client/api_client.dart';

enum MessageDeliveryStatus { sent, pending, failed }

@immutable
class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.clientMessageId,
    this.editedAt,
    this.deletedAt,
    this.isOwn = false,
    this.status = MessageDeliveryStatus.sent,
  });

  factory Message.fromApi(MessageSchema message, {String? currentUserSlug}) =>
      Message(
        id: message.id,
        conversationId: message.conversationId,
        senderId: message.senderId,
        text: message.text,
        sentAt: message.sentAt,
        clientMessageId: message.clientMessageId,
        editedAt: message.editedAt.value,
        deletedAt: message.deletedAt.value,
        isOwn: currentUserSlug != null && message.senderId == currentUserSlug,
      );

  final String id;
  final String conversationId;
  final String? senderId;
  final String? text;
  final String? clientMessageId;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final DateTime sentAt;
  final bool isOwn;
  final MessageDeliveryStatus status;

  Message copyWith({
    String? clientMessageId,
    DateTime? editedAt,
    DateTime? Function()? deletedAt,
    String? id,
    String? conversationId,
    String? senderId,
    String? Function()? text,
    DateTime? sentAt,
    bool? isOwn,
    MessageDeliveryStatus? status,
  }) {
    return Message(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId ?? this.senderId,
      text: text != null ? text() : this.text,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      editedAt: editedAt ?? this.editedAt,
      deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
      sentAt: sentAt ?? this.sentAt,
      isOwn: isOwn ?? this.isOwn,
      status: status ?? this.status,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Message &&
          id == other.id &&
          conversationId == other.conversationId &&
          senderId == other.senderId &&
          text == other.text &&
          clientMessageId == other.clientMessageId &&
          editedAt == other.editedAt &&
          deletedAt == other.deletedAt &&
          sentAt == other.sentAt &&
          isOwn == other.isOwn &&
          status == other.status;

  @override
  int get hashCode => Object.hash(
    id,
    conversationId,
    senderId,
    text,
    clientMessageId,
    editedAt,
    deletedAt,
    sentAt,
    isOwn,
    status,
  );
}
