// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'conversation_summary_schema.dart';

@immutable
final class ConversationPageSchema {
  const ConversationPageSchema({
    required this.count,
    required this.items,
    required this.totalUnreadCount,
  });

  factory ConversationPageSchema.fromJson(Map<String, dynamic> json) {
    return ConversationPageSchema(
      count: (json['count'] as num).toInt(),
      items: (json['items'] as List<dynamic>)
          .map(
            (e) =>
                ConversationSummarySchema.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      totalUnreadCount: (json['total_unread_count'] as num).toInt(),
    );
  }

  final int count;

  final List<ConversationSummarySchema> items;

  final int totalUnreadCount;

  Map<String, dynamic> toJson() {
    return {
      'count': count,
      'items': items.map((e) => e.toJson()).toList(),
      'total_unread_count': totalUnreadCount,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('count') &&
        json['count'] is num &&
        json.containsKey('items') &&
        json.containsKey('total_unread_count') &&
        json['total_unread_count'] is num;
  }

  ConversationPageSchema copyWith({
    int? count,
    List<ConversationSummarySchema>? items,
    int? totalUnreadCount,
  }) {
    return ConversationPageSchema(
      count: count ?? this.count,
      items: items ?? this.items,
      totalUnreadCount: totalUnreadCount ?? this.totalUnreadCount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ConversationPageSchema &&
            count == other.count &&
            listEquals(items, other.items) &&
            totalUnreadCount == other.totalUnreadCount;
  }

  @override
  int get hashCode {
    return Object.hash(count, Object.hashAll(items), totalUnreadCount);
  }

  @override
  String toString() {
    return 'ConversationPageSchema(count: $count, items: $items, totalUnreadCount: $totalUnreadCount)';
  }
}
