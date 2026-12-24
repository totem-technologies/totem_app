// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class MessagingChangedPayload {
  const MessagingChangedPayload({this.type});

  factory MessagingChangedPayload.fromJson(Map<String, dynamic> json) {
    return MessagingChangedPayload(type: json['type'] as String?);
  }

  final String? type;

  /// The value with the schema default applied when absent.
  String get typeOrDefault {
    return type ?? 'messaging_changed';
  }

  Map<String, dynamic> toJson() {
    return {'type': ?type};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.keys.any((key) => const {'type'}.contains(key));
  }

  MessagingChangedPayload copyWith({String? Function()? type}) {
    return MessagingChangedPayload(type: type != null ? type() : this.type);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessagingChangedPayload && type == other.type;
  }

  @override
  int get hashCode {
    return type.hashCode;
  }

  @override
  String toString() {
    return 'MessagingChangedPayload(type: $type)';
  }
}
