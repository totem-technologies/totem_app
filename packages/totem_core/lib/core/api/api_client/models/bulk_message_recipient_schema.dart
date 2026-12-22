// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class BulkMessageRecipientSchema {
  const BulkMessageRecipientSchema({
    required this.recipientSlug,
    required this.clientMessageId,
  });

  factory BulkMessageRecipientSchema.fromJson(Map<String, dynamic> json) {
    return BulkMessageRecipientSchema(
      recipientSlug: json['recipient_slug'] as String,
      clientMessageId: json['client_message_id'] as String,
    );
  }

  final String recipientSlug;

  final String clientMessageId;

  Map<String, dynamic> toJson() {
    return {
      'recipient_slug': recipientSlug,
      'client_message_id': clientMessageId,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('recipient_slug') &&
        json['recipient_slug'] is String &&
        json.containsKey('client_message_id') &&
        json['client_message_id'] is String;
  }

  BulkMessageRecipientSchema copyWith({
    String? recipientSlug,
    String? clientMessageId,
  }) {
    return BulkMessageRecipientSchema(
      recipientSlug: recipientSlug ?? this.recipientSlug,
      clientMessageId: clientMessageId ?? this.clientMessageId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BulkMessageRecipientSchema &&
            recipientSlug == other.recipientSlug &&
            clientMessageId == other.clientMessageId;
  }

  @override
  int get hashCode {
    return Object.hash(recipientSlug, clientMessageId);
  }

  @override
  String toString() {
    return 'BulkMessageRecipientSchema(recipientSlug: $recipientSlug, clientMessageId: $clientMessageId)';
  }
}
