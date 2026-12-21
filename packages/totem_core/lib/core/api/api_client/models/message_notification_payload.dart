// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class MessageNotificationPayload {
  const MessageNotificationPayload({required this.type});

  factory MessageNotificationPayload.fromJson(Map<String, dynamic> json) {
    return MessageNotificationPayload(type: json['type'] as String);
  }

  final String type;

  Map<String, dynamic> toJson() {
    return {'type': type};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('type') && json['type'] is String;
  }

  MessageNotificationPayload copyWith({String? type}) {
    return MessageNotificationPayload(type: type ?? this.type);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessageNotificationPayload && type == other.type;
  }

  @override
  int get hashCode {
    return type.hashCode;
  }

  @override
  String toString() {
    return 'MessageNotificationPayload(type: $type)';
  }
}
