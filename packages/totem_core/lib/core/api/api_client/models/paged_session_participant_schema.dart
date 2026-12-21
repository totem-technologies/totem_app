// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'session_participant_schema.dart';

@immutable
final class PagedSessionParticipantSchema {
  const PagedSessionParticipantSchema({
    required this.items,
    required this.count,
  });

  factory PagedSessionParticipantSchema.fromJson(Map<String, dynamic> json) {
    return PagedSessionParticipantSchema(
      items: (json['items'] as List<dynamic>)
          .map(
            (e) => SessionParticipantSchema.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      count: (json['count'] as num).toInt(),
    );
  }

  final List<SessionParticipantSchema> items;

  final int count;

  Map<String, dynamic> toJson() {
    return {'items': items.map((e) => e.toJson()).toList(), 'count': count};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('items') &&
        json.containsKey('count') &&
        json['count'] is num;
  }

  PagedSessionParticipantSchema copyWith({
    List<SessionParticipantSchema>? items,
    int? count,
  }) {
    return PagedSessionParticipantSchema(
      items: items ?? this.items,
      count: count ?? this.count,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PagedSessionParticipantSchema &&
            listEquals(items, other.items) &&
            count == other.count;
  }

  @override
  int get hashCode {
    return Object.hash(Object.hashAll(items), count);
  }

  @override
  String toString() {
    return 'PagedSessionParticipantSchema(items: $items, count: $count)';
  }
}
