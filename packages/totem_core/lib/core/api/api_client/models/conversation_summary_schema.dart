// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'message_schema.dart';
import 'peer_schema.dart';

@immutable
final class ConversationSummarySchema {
  const ConversationSummarySchema({
    required this.id,
    required this.peer,
    required this.lastMessage,
    required this.latestActivityAt,
    required this.historyUpdatedAt,
    required this.isUnread,
    required this.canSend,
  });

  factory ConversationSummarySchema.fromJson(Map<String, dynamic> json) {
    return ConversationSummarySchema(
      id: json['id'] as String,
      peer: PeerSchema.fromJson(json['peer'] as Map<String, dynamic>),
      lastMessage: json['last_message'] != null
          ? MessageSchema.fromJson(json['last_message'] as Map<String, dynamic>)
          : null,
      latestActivityAt: json['latest_activity_at'] != null
          ? DateTime.parse(json['latest_activity_at'] as String)
          : null,
      historyUpdatedAt: DateTime.parse(json['history_updated_at'] as String),
      isUnread: json['is_unread'] as bool,
      canSend: json['can_send'] as bool,
    );
  }

  final String id;

  final PeerSchema peer;

  final MessageSchema? lastMessage;

  final DateTime? latestActivityAt;

  final DateTime historyUpdatedAt;

  final bool isUnread;

  final bool canSend;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'peer': peer.toJson(),
      'last_message': lastMessage?.toJson(),
      'latest_activity_at': latestActivityAt?.toIso8601String(),
      'history_updated_at': historyUpdatedAt.toIso8601String(),
      'is_unread': isUnread,
      'can_send': canSend,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('id') &&
        json['id'] is String &&
        json.containsKey('peer') &&
        json.containsKey('last_message') &&
        json.containsKey('latest_activity_at') &&
        (json['latest_activity_at'] == null ||
            json['latest_activity_at'] is String) &&
        json.containsKey('history_updated_at') &&
        json['history_updated_at'] is String &&
        json.containsKey('is_unread') &&
        json['is_unread'] is bool &&
        json.containsKey('can_send') &&
        json['can_send'] is bool;
  }

  ConversationSummarySchema copyWith({
    String? id,
    PeerSchema? peer,
    MessageSchema? Function()? lastMessage,
    DateTime? Function()? latestActivityAt,
    DateTime? historyUpdatedAt,
    bool? isUnread,
    bool? canSend,
  }) {
    return ConversationSummarySchema(
      id: id ?? this.id,
      peer: peer ?? this.peer,
      lastMessage: lastMessage != null ? lastMessage() : this.lastMessage,
      latestActivityAt: latestActivityAt != null
          ? latestActivityAt()
          : this.latestActivityAt,
      historyUpdatedAt: historyUpdatedAt ?? this.historyUpdatedAt,
      isUnread: isUnread ?? this.isUnread,
      canSend: canSend ?? this.canSend,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ConversationSummarySchema &&
            id == other.id &&
            peer == other.peer &&
            lastMessage == other.lastMessage &&
            latestActivityAt == other.latestActivityAt &&
            historyUpdatedAt == other.historyUpdatedAt &&
            isUnread == other.isUnread &&
            canSend == other.canSend;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      peer,
      lastMessage,
      latestActivityAt,
      historyUpdatedAt,
      isUnread,
      canSend,
    );
  }

  @override
  String toString() {
    return 'ConversationSummarySchema(id: $id, peer: $peer, lastMessage: $lastMessage, latestActivityAt: $latestActivityAt, historyUpdatedAt: $historyUpdatedAt, isUnread: $isUnread, canSend: $canSend)';
  }
}
