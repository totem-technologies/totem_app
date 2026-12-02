// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class AdmissionViewState {
  const AdmissionViewState._(this.value);

  factory AdmissionViewState.fromJson(String json) {
    return switch (json) {
      'not_waiting' => notWaiting,
      'waiting' => waiting,
      'admitted' => admitted,
      'blocked' => blocked,
      'closed' => closed,
      _ => AdmissionViewState._(json),
    };
  }

  static const AdmissionViewState notWaiting = AdmissionViewState._(
    'not_waiting',
  );

  static const AdmissionViewState waiting = AdmissionViewState._('waiting');

  static const AdmissionViewState admitted = AdmissionViewState._('admitted');

  static const AdmissionViewState blocked = AdmissionViewState._('blocked');

  static const AdmissionViewState closed = AdmissionViewState._('closed');

  static const List<AdmissionViewState> values = [
    notWaiting,
    waiting,
    admitted,
    blocked,
    closed,
  ];

  final String value;

  String toJson() {
    return value;
  }

  /// Whether this value is unknown (not defined in the OpenAPI spec).
  bool get isUnknown {
    return !values.contains(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdmissionViewState && other.value == value;
  }

  @override
  int get hashCode {
    return value.hashCode;
  }

  @override
  String toString() {
    return 'AdmissionViewState($value)';
  }
}

@immutable
final class AdmissionView {
  const AdmissionView({
    required this.state,
    this.reason = const Omittable.absent(),
    this.requestId = const Omittable.absent(),
    this.expiresAt = const Omittable.absent(),
  });

  factory AdmissionView.fromJson(Map<String, dynamic> json) {
    return AdmissionView(
      state: AdmissionViewState.fromJson(json['state'] as String),
      reason: json.containsKey('reason')
          ? Omittable(json['reason'] as String?)
          : const Omittable.absent(),
      requestId: json.containsKey('request_id')
          ? Omittable(json['request_id'] as String?)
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

  final AdmissionViewState state;

  final Omittable<String?> reason;

  final Omittable<String?> requestId;

  final Omittable<DateTime?> expiresAt;

  Map<String, dynamic> toJson() {
    return {
      'state': state.toJson(),
      if (reason.isPresent) 'reason': reason.value,
      if (requestId.isPresent) 'request_id': requestId.value,
      if (expiresAt.isPresent) 'expires_at': expiresAt.value?.toIso8601String(),
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('state');
  }

  AdmissionView copyWith({
    AdmissionViewState? state,
    Omittable<String?>? reason,
    Omittable<String?>? requestId,
    Omittable<DateTime?>? expiresAt,
  }) {
    return AdmissionView(
      state: state ?? this.state,
      reason: reason ?? this.reason,
      requestId: requestId ?? this.requestId,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdmissionView &&
            state == other.state &&
            reason == other.reason &&
            requestId == other.requestId &&
            expiresAt == other.expiresAt;
  }

  @override
  int get hashCode {
    return Object.hash(state, reason, requestId, expiresAt);
  }

  @override
  String toString() {
    return 'AdmissionView(state: $state, reason: $reason, requestId: $requestId, expiresAt: $expiresAt)';
  }
}
