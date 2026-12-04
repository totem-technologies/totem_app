// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'public_user_schema.dart';

@immutable
final class AdmissionEntry {
  const AdmissionEntry({
    required this.user,
    required this.requestId,
    this.reason = const Omittable.absent(),
    this.requestedAt = const Omittable.absent(),
    this.expiresAt = const Omittable.absent(),
  });

  factory AdmissionEntry.fromJson(Map<String, dynamic> json) {
    return AdmissionEntry(
      user: PublicUserSchema.fromJson(json['user'] as Map<String, dynamic>),
      requestId: json['request_id'] as String,
      reason: json.containsKey('reason')
          ? Omittable(json['reason'] as String?)
          : const Omittable.absent(),
      requestedAt: json.containsKey('requested_at')
          ? Omittable(
              json['requested_at'] != null
                  ? DateTime.parse(json['requested_at'] as String)
                  : null,
            )
          : const Omittable.absent(),
      expiresAt: json.containsKey('expires_at')
          ? Omittable(
              json['expires_at'] != null
                  ? DateTime.parse(json['expires_at'] as String)
                  : null,
            )
          : const Omittable.absent(),
    );
  }

  final PublicUserSchema user;

  final String requestId;

  final Omittable<String?> reason;

  final Omittable<DateTime?> requestedAt;

  final Omittable<DateTime?> expiresAt;

  Map<String, dynamic> toJson() {
    return {
      'user': user.toJson(),
      'request_id': requestId,
      if (reason.isPresent) 'reason': reason.value,
      if (requestedAt.isPresent)
        'requested_at': requestedAt.value?.toIso8601String(),
      if (expiresAt.isPresent) 'expires_at': expiresAt.value?.toIso8601String(),
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('user') &&
        json.containsKey('request_id') &&
        json['request_id'] is String;
  }

  AdmissionEntry copyWith({
    PublicUserSchema? user,
    String? requestId,
    Omittable<String?>? reason,
    Omittable<DateTime?>? requestedAt,
    Omittable<DateTime?>? expiresAt,
  }) {
    return AdmissionEntry(
      user: user ?? this.user,
      requestId: requestId ?? this.requestId,
      reason: reason ?? this.reason,
      requestedAt: requestedAt ?? this.requestedAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdmissionEntry &&
            user == other.user &&
            requestId == other.requestId &&
            reason == other.reason &&
            requestedAt == other.requestedAt &&
            expiresAt == other.expiresAt;
  }

  @override
  int get hashCode {
    return Object.hash(user, requestId, reason, requestedAt, expiresAt);
  }

  @override
  String toString() {
    return 'AdmissionEntry(user: $user, requestId: $requestId, reason: $reason, requestedAt: $requestedAt, expiresAt: $expiresAt)';
  }
}
