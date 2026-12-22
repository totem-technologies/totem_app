// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'bulk_message_recipient_schema.dart';

@immutable
final class BulkSendMessageSchema {
  const BulkSendMessageSchema({required this.text, required this.recipients});

  factory BulkSendMessageSchema.fromJson(Map<String, dynamic> json) {
    return BulkSendMessageSchema(
      text: json['text'] as String,
      recipients: (json['recipients'] as List<dynamic>)
          .map(
            (e) =>
                BulkMessageRecipientSchema.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final String text;

  final List<BulkMessageRecipientSchema> recipients;

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'recipients': recipients.map((e) => e.toJson()).toList(),
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('text') &&
        json['text'] is String &&
        json.containsKey('recipients');
  }

  BulkSendMessageSchema copyWith({
    String? text,
    List<BulkMessageRecipientSchema>? recipients,
  }) {
    return BulkSendMessageSchema(
      text: text ?? this.text,
      recipients: recipients ?? this.recipients,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BulkSendMessageSchema &&
            text == other.text &&
            listEquals(recipients, other.recipients);
  }

  @override
  int get hashCode {
    return Object.hash(text, Object.hashAll(recipients));
  }

  @override
  String toString() {
    return 'BulkSendMessageSchema(text: $text, recipients: $recipients)';
  }
}
