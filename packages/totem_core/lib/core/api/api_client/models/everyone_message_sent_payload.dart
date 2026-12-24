// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class EveryoneMessageSentPayload {
  const EveryoneMessageSentPayload({
    required this.action,
    required this.messageId,
    required this.message,
  });

  factory EveryoneMessageSentPayload.fromJson(Map<String, dynamic> json) {
    return EveryoneMessageSentPayload(
      action: json['action'] as String,
      messageId: json['message_id'] as String,
      message: json['message'] as String,
    );
  }

  final String action;

  final String messageId;

  final String message;

  Map<String, dynamic> toJson() {
    return {'action': action, 'message_id': messageId, 'message': message};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('action') &&
        json['action'] is String &&
        json.containsKey('message_id') &&
        json['message_id'] is String &&
        json.containsKey('message') &&
        json['message'] is String;
  }

  EveryoneMessageSentPayload copyWith({
    String? action,
    String? messageId,
    String? message,
  }) {
    return EveryoneMessageSentPayload(
      action: action ?? this.action,
      messageId: messageId ?? this.messageId,
      message: message ?? this.message,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EveryoneMessageSentPayload &&
            action == other.action &&
            messageId == other.messageId &&
            message == other.message;
  }

  @override
  int get hashCode {
    return Object.hash(action, messageId, message);
  }

  @override
  String toString() {
    return 'EveryoneMessageSentPayload(action: $action, messageId: $messageId, message: $message)';
  }
}
