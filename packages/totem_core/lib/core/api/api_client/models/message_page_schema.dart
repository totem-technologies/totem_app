// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'message_schema.dart';

@immutable
final class MessagePageSchema {
  const MessagePageSchema({required this.count, required this.items});

  factory MessagePageSchema.fromJson(Map<String, dynamic> json) {
    return MessagePageSchema(
      count: (json['count'] as num).toInt(),
      items: (json['items'] as List<dynamic>)
          .map((e) => MessageSchema.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int count;

  final List<MessageSchema> items;

  Map<String, dynamic> toJson() {
    return {'count': count, 'items': items.map((e) => e.toJson()).toList()};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('count') &&
        json['count'] is num &&
        json.containsKey('items');
  }

  MessagePageSchema copyWith({int? count, List<MessageSchema>? items}) {
    return MessagePageSchema(
      count: count ?? this.count,
      items: items ?? this.items,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessagePageSchema &&
            count == other.count &&
            listEquals(items, other.items);
  }

  @override
  int get hashCode {
    return Object.hash(count, Object.hashAll(items));
  }

  @override
  String toString() {
    return 'MessagePageSchema(count: $count, items: $items)';
  }
}
