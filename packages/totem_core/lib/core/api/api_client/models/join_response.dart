// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'admission_view.dart';

/// Token for connecting to a LiveKit room.
@immutable
final class JoinResponse {
  const JoinResponse({
    required this.token,
    required this.isAlreadyPresent,
    required this.admission,
  });

  factory JoinResponse.fromJson(Map<String, dynamic> json) {
    return JoinResponse(
      token: json['token'] as String,
      isAlreadyPresent: json['is_already_present'] as bool,
      admission: AdmissionView.fromJson(
        json['admission'] as Map<String, dynamic>,
      ),
    );
  }

  final String token;

  final bool isAlreadyPresent;

  final AdmissionView admission;

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'is_already_present': isAlreadyPresent,
      'admission': admission.toJson(),
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('token') &&
        json['token'] is String &&
        json.containsKey('is_already_present') &&
        json['is_already_present'] is bool &&
        json.containsKey('admission');
  }

  JoinResponse copyWith({
    String? token,
    bool? isAlreadyPresent,
    AdmissionView? admission,
  }) {
    return JoinResponse(
      token: token ?? this.token,
      isAlreadyPresent: isAlreadyPresent ?? this.isAlreadyPresent,
      admission: admission ?? this.admission,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is JoinResponse &&
            token == other.token &&
            isAlreadyPresent == other.isAlreadyPresent &&
            admission == other.admission;
  }

  @override
  int get hashCode {
    return Object.hash(token, isAlreadyPresent, admission);
  }

  @override
  String toString() {
    return 'JoinResponse(token: $token, isAlreadyPresent: $isAlreadyPresent, admission: $admission)';
  }
}
