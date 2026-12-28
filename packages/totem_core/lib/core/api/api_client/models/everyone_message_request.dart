// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class EveryoneMessageRequestAction {
  const EveryoneMessageRequestAction._(this.value);

  factory EveryoneMessageRequestAction.fromJson(String json) {
    return switch (json) {
      'send' => send,
      'unsend' => unsend,
      _ => EveryoneMessageRequestAction._(json),
    };
  }

  static const EveryoneMessageRequestAction send =
      EveryoneMessageRequestAction._('send');

  static const EveryoneMessageRequestAction unsend =
      EveryoneMessageRequestAction._('unsend');

  static const List<EveryoneMessageRequestAction> values = [send, unsend];

  final String value;

  String toJson() {
    return value;
  }

  /// Whether this value is unknown (not defined in the OpenAPI spec).
  bool get isUnknown {
    return !values.contains(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EveryoneMessageRequestAction && other.value == value;
  }

  @override
  int get hashCode {
    return value.hashCode;
  }

  @override
  String toString() {
    return 'EveryoneMessageRequestAction($value)';
  }
}

@immutable
final class EveryoneMessageRequest {
  const EveryoneMessageRequest({
    required this.action,
    required this.messageId,
    this.message = const Omittable.absent(),
  });

  factory EveryoneMessageRequest.fromJson(Map<String, dynamic> json) {
    return EveryoneMessageRequest(
      action: EveryoneMessageRequestAction.fromJson(json['action'] as String),
      messageId: json['message_id'] as String,
      message: json.containsKey('message')
          ? Omittable(json['message'] as String?)
          : const Omittable.absent(),
    );
  }

  final EveryoneMessageRequestAction action;

  final String messageId;

  final Omittable<String?> message;

  Map<String, dynamic> toJson() {
    return {
      'action': action.toJson(),
      'message_id': messageId,
      if (message.isPresent) 'message': message.value,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('action') &&
        json.containsKey('message_id') &&
        json['message_id'] is String;
  }

  EveryoneMessageRequest copyWith({
    EveryoneMessageRequestAction? action,
    String? messageId,
    Omittable<String?>? message,
  }) {
    return EveryoneMessageRequest(
      action: action ?? this.action,
      messageId: messageId ?? this.messageId,
      message: message ?? this.message,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EveryoneMessageRequest &&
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
    return 'EveryoneMessageRequest(action: $action, messageId: $messageId, message: $message)';
  }
}
