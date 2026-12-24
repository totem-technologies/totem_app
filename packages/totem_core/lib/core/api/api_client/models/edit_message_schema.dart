// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class EditMessageSchema {
  const EditMessageSchema({required this.text});

  factory EditMessageSchema.fromJson(Map<String, dynamic> json) {
    return EditMessageSchema(text: json['text'] as String);
  }

  final String text;

  Map<String, dynamic> toJson() {
    return {'text': text};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('text') && json['text'] is String;
  }

  EditMessageSchema copyWith({String? text}) {
    return EditMessageSchema(text: text ?? this.text);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EditMessageSchema && text == other.text;
  }

  @override
  int get hashCode {
    return text.hashCode;
  }

  @override
  String toString() {
    return 'EditMessageSchema(text: $text)';
  }
}
