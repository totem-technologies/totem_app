// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'recipient_schema.dart';

@immutable
final class PagedRecipientSchema {
  const PagedRecipientSchema({required this.items, required this.count});

  factory PagedRecipientSchema.fromJson(Map<String, dynamic> json) {
    return PagedRecipientSchema(
      items: (json['items'] as List<dynamic>)
          .map((e) => RecipientSchema.fromJson(e as Map<String, dynamic>))
          .toList(),
      count: (json['count'] as num).toInt(),
    );
  }

  final List<RecipientSchema> items;

  final int count;

  Map<String, dynamic> toJson() {
    return {'items': items.map((e) => e.toJson()).toList(), 'count': count};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('items') &&
        json.containsKey('count') &&
        json['count'] is num;
  }

  PagedRecipientSchema copyWith({List<RecipientSchema>? items, int? count}) {
    return PagedRecipientSchema(
      items: items ?? this.items,
      count: count ?? this.count,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PagedRecipientSchema &&
            listEquals(items, other.items) &&
            count == other.count;
  }

  @override
  int get hashCode {
    return Object.hash(Object.hashAll(items), count);
  }

  @override
  String toString() {
    return 'PagedRecipientSchema(items: $items, count: $count)';
  }
}
