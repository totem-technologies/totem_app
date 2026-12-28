// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'message_schema.dart';

@immutable
final class BulkMessageResponseSchema {
  const BulkMessageResponseSchema({required this.items});

  factory BulkMessageResponseSchema.fromJson(Map<String, dynamic> json) {
    return BulkMessageResponseSchema(
      items: (json['items'] as List<dynamic>)
          .map((e) => MessageSchema.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final List<MessageSchema> items;

  Map<String, dynamic> toJson() {
    return {'items': items.map((e) => e.toJson()).toList()};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('items');
  }

  BulkMessageResponseSchema copyWith({List<MessageSchema>? items}) {
    return BulkMessageResponseSchema(items: items ?? this.items);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BulkMessageResponseSchema && listEquals(items, other.items);
  }

  @override
  int get hashCode {
    return Object.hashAll(items).hashCode;
  }

  @override
  String toString() {
    return 'BulkMessageResponseSchema(items: $items)';
  }
}
