// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';

@immutable
final class AdmissionDecisionInputDecision {
  const AdmissionDecisionInputDecision._(this.value);

  factory AdmissionDecisionInputDecision.fromJson(String json) {
    return switch (json) {
      'approve' => approve,
      'decline' => decline,
      'permanently_decline' => permanentlyDecline,
      'allow' => allow,
      _ => AdmissionDecisionInputDecision._(json),
    };
  }

  static const AdmissionDecisionInputDecision approve =
      AdmissionDecisionInputDecision._('approve');

  static const AdmissionDecisionInputDecision decline =
      AdmissionDecisionInputDecision._('decline');

  static const AdmissionDecisionInputDecision permanentlyDecline =
      AdmissionDecisionInputDecision._('permanently_decline');

  static const AdmissionDecisionInputDecision allow =
      AdmissionDecisionInputDecision._('allow');

  static const List<AdmissionDecisionInputDecision> values = [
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
        other is AdmissionDecisionInputDecision && other.value == value;
  }

  @override
  int get hashCode {
    return value.hashCode;
  }

  @override
  String toString() {
    return 'AdmissionDecisionInputDecision($value)';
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
      decision: AdmissionDecisionInputDecision.fromJson(
        json['decision'] as String,
      ),
    );
  }

  final List<String> requestIds;

  final AdmissionDecisionInputDecision decision;

  Map<String, dynamic> toJson() {
    return {'request_ids': requestIds, 'decision': decision.toJson()};
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('request_ids') && json.containsKey('decision');
  }

  AdmissionDecisionInput copyWith({
    List<String>? requestIds,
    AdmissionDecisionInputDecision? decision,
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
