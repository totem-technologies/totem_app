// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class MessageSchema {
  const MessageSchema({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    required this.clientMessageId,
    this.editedAt = const Omittable.absent(),
    this.deletedAt = const Omittable.absent(),
    this.sessionSlug = const Omittable.absent(),
  });

  factory MessageSchema.fromJson(Map<String, dynamic> json) {
    return MessageSchema(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String,
      senderId: json['sender_id'] as String?,
      text: json['text'] as String?,
      sentAt: DateTime.parse(json['sent_at'] as String),
      editedAt: json.containsKey('edited_at')
          ? Omittable(
              json['edited_at'] != null
                  ? DateTime.parse(json['edited_at'] as String)
                  : null,
            )
          : const Omittable.absent(),
      deletedAt: json.containsKey('deleted_at')
          ? Omittable(
              json['deleted_at'] != null
                  ? DateTime.parse(json['deleted_at'] as String)
                  : null,
            )
          : const Omittable.absent(),
      clientMessageId: json['client_message_id'] as String,
      sessionSlug: json.containsKey('session_slug')
          ? Omittable(json['session_slug'] as String?)
          : const Omittable.absent(),
    );
  }

  final String id;

  final String conversationId;

  final String? senderId;

  final String? text;

  final DateTime sentAt;

  final Omittable<DateTime?> editedAt;

  final Omittable<DateTime?> deletedAt;

  final String clientMessageId;

  final Omittable<String?> sessionSlug;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'conversation_id': conversationId,
      'sender_id': senderId,
      'text': text,
      'sent_at': sentAt.toIso8601String(),
      if (editedAt.isPresent) 'edited_at': editedAt.value?.toIso8601String(),
      if (deletedAt.isPresent) 'deleted_at': deletedAt.value?.toIso8601String(),
      'client_message_id': clientMessageId,
      if (sessionSlug.isPresent) 'session_slug': sessionSlug.value,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('id') &&
        json['id'] is String &&
        json.containsKey('conversation_id') &&
        json['conversation_id'] is String &&
        json.containsKey('sender_id') &&
        (json['sender_id'] == null || json['sender_id'] is String) &&
        json.containsKey('text') &&
        (json['text'] == null || json['text'] is String) &&
        json.containsKey('sent_at') &&
        json['sent_at'] is String &&
        json.containsKey('client_message_id') &&
        json['client_message_id'] is String;
  }

  MessageSchema copyWith({
    String? id,
    String? conversationId,
    String? Function()? senderId,
    String? Function()? text,
    DateTime? sentAt,
    Omittable<DateTime?>? editedAt,
    Omittable<DateTime?>? deletedAt,
    String? clientMessageId,
    Omittable<String?>? sessionSlug,
  }) {
    return MessageSchema(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId != null ? senderId() : this.senderId,
      text: text != null ? text() : this.text,
      sentAt: sentAt ?? this.sentAt,
      editedAt: editedAt ?? this.editedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      sessionSlug: sessionSlug ?? this.sessionSlug,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessageSchema &&
            id == other.id &&
            conversationId == other.conversationId &&
            senderId == other.senderId &&
            text == other.text &&
            sentAt == other.sentAt &&
            editedAt == other.editedAt &&
            deletedAt == other.deletedAt &&
            clientMessageId == other.clientMessageId &&
            sessionSlug == other.sessionSlug;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      conversationId,
      senderId,
      text,
      sentAt,
      editedAt,
      deletedAt,
      clientMessageId,
      sessionSlug,
    );
  }

  @override
  String toString() {
    return 'MessageSchema(id: $id, conversationId: $conversationId, senderId: $senderId, text: $text, sentAt: $sentAt, editedAt: $editedAt, deletedAt: $deletedAt, clientMessageId: $clientMessageId, sessionSlug: $sessionSlug)';
  }
}
