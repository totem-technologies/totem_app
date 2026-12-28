// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class SendMessageSchema {
  const SendMessageSchema({
    required this.text,
    required this.clientMessageId,
    this.sessionSlug = const Omittable.absent(),
  });

  factory SendMessageSchema.fromJson(Map<String, dynamic> json) {
    return SendMessageSchema(
      text: json['text'] as String,
      clientMessageId: json['client_message_id'] as String,
      sessionSlug: json.containsKey('session_slug')
          ? Omittable(json['session_slug'] as String?)
          : const Omittable.absent(),
    );
  }

  final String text;

  final String clientMessageId;

  final Omittable<String?> sessionSlug;

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'client_message_id': clientMessageId,
      if (sessionSlug.isPresent) 'session_slug': sessionSlug.value,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('text') &&
        json['text'] is String &&
        json.containsKey('client_message_id') &&
        json['client_message_id'] is String;
  }

  SendMessageSchema copyWith({
    String? text,
    String? clientMessageId,
    Omittable<String?>? sessionSlug,
  }) {
    return SendMessageSchema(
      text: text ?? this.text,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      sessionSlug: sessionSlug ?? this.sessionSlug,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SendMessageSchema &&
            text == other.text &&
            clientMessageId == other.clientMessageId &&
            sessionSlug == other.sessionSlug;
  }

  @override
  int get hashCode {
    return Object.hash(text, clientMessageId, sessionSlug);
  }

  @override
  String toString() {
    return 'SendMessageSchema(text: $text, clientMessageId: $clientMessageId, sessionSlug: $sessionSlug)';
  }
}
