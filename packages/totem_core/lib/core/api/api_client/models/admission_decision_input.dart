// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class AdmissionAction {
  const AdmissionAction._(this.value);

  factory AdmissionAction.fromJson(String json) {
    return switch (json) {
      'approve' => approve,
      'decline' => decline,
      'permanently_decline' => permanentlyDecline,
      'allow' => allow,
      _ => AdmissionAction._(json),
    };
  }

  static const AdmissionAction approve = AdmissionAction._('approve');

  static const AdmissionAction decline = AdmissionAction._('decline');

  static const AdmissionAction permanentlyDecline = AdmissionAction._(
    'permanently_decline',
  );

  static const AdmissionAction allow = AdmissionAction._('allow');

  static const List<AdmissionAction> values = [
    approve,
    decline,
    permanentlyDecline,
    allow,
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
        other is AdmissionAction && other.value == value;
  }

  @override
  int get hashCode {
    return value.hashCode;
  }

  @override
  String toString() {
    return 'AdmissionAction($value)';
  }
}

@immutable
final class AdmissionDecisionInput {
  const AdmissionDecisionInput({
    required this.requestIds,
    required this.decision,
  });

  factory AdmissionDecisionInput.fromJson(Map<String, dynamic> json) {
    return AdmissionDecisionInput(
      requestIds: (json['request_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      decision: AdmissionAction.fromJson(json['decision'] as String),
    );
  }

  final List<String> requestIds;

  final AdmissionAction decision;

  Map<String, dynamic> toJson() {
    return {'request_ids': requestIds, 'decision': decision.toJson()};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('request_ids') && json.containsKey('decision');
  }

  AdmissionDecisionInput copyWith({
    List<String>? requestIds,
    AdmissionAction? decision,
  }) {
    return AdmissionDecisionInput(
      requestIds: requestIds ?? this.requestIds,
      decision: decision ?? this.decision,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdmissionDecisionInput &&
            listEquals(requestIds, other.requestIds) &&
            decision == other.decision;
  }

  @override
  int get hashCode {
    return Object.hash(Object.hashAll(requestIds), decision);
  }

  @override
  String toString() {
    return 'AdmissionDecisionInput(requestIds: $requestIds, decision: $decision)';
  }
}
