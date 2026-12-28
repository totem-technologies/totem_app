// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'messaging_error_schema_detail.dart';

@immutable
final class MessagingErrorSchema {
  const MessagingErrorSchema({required this.detail});

  factory MessagingErrorSchema.fromJson(Map<String, dynamic> json) {
    return MessagingErrorSchema(
      detail: MessagingErrorSchemaDetail.fromJson(json['detail']),
    );
  }

  final MessagingErrorSchemaDetail detail;

  Map<String, dynamic> toJson() {
    return {'detail': detail.toJson()};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('detail');
  }

  MessagingErrorSchema copyWith({MessagingErrorSchemaDetail? detail}) {
    return MessagingErrorSchema(detail: detail ?? this.detail);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessagingErrorSchema && detail == other.detail;
  }

  @override
  int get hashCode {
    return detail.hashCode;
  }

  @override
  String toString() {
    return 'MessagingErrorSchema(detail: $detail)';
  }
}
