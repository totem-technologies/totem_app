// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class ReadStateSchema {
  const ReadStateSchema({required this.isUnread});

  factory ReadStateSchema.fromJson(Map<String, dynamic> json) {
    return ReadStateSchema(isUnread: json['is_unread'] as bool);
  }

  final bool isUnread;

  Map<String, dynamic> toJson() {
    return {'is_unread': isUnread};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('is_unread') && json['is_unread'] is bool;
  }

  ReadStateSchema copyWith({bool? isUnread}) {
    return ReadStateSchema(isUnread: isUnread ?? this.isUnread);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReadStateSchema && isUnread == other.isUnread;
  }

  @override
  int get hashCode {
    return isUnread.hashCode;
  }

  @override
  String toString() {
    return 'ReadStateSchema(isUnread: $isUnread)';
  }
}
