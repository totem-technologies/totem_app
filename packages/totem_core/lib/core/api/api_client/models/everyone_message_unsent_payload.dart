// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class EveryoneMessageUnsentPayload {
  const EveryoneMessageUnsentPayload({
    required this.action,
    required this.messageId,
  });

  factory EveryoneMessageUnsentPayload.fromJson(Map<String, dynamic> json) {
    return EveryoneMessageUnsentPayload(
      action: json['action'] as String,
      messageId: json['message_id'] as String,
    );
  }

  final String action;

  final String messageId;

  Map<String, dynamic> toJson() {
    return {'action': action, 'message_id': messageId};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('action') &&
        json['action'] is String &&
        json.containsKey('message_id') &&
        json['message_id'] is String;
  }

  EveryoneMessageUnsentPayload copyWith({String? action, String? messageId}) {
    return EveryoneMessageUnsentPayload(
      action: action ?? this.action,
      messageId: messageId ?? this.messageId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EveryoneMessageUnsentPayload &&
            action == other.action &&
            messageId == other.messageId;
  }

  @override
  int get hashCode {
    return Object.hash(action, messageId);
  }

  @override
  String toString() {
    return 'EveryoneMessageUnsentPayload(action: $action, messageId: $messageId)';
  }
}
