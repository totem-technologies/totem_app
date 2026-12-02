// GENERATED CODE - DO NOT MODIFY BY HAND

import 'package:degenerate_runtime/degenerate_runtime.dart';
import 'admission_entry.dart';

@immutable
final class AdmissionSnapshot {
  const AdmissionSnapshot({
    required this.approvalRequired,
    required this.waiting,
    required this.permanentlyDeclined,
    required this.admitted,
    required this.capacity,
  });

  factory AdmissionSnapshot.fromJson(Map<String, dynamic> json) {
    return AdmissionSnapshot(
      approvalRequired: json['approval_required'] as bool,
      waiting: (json['waiting'] as List<dynamic>)
          .map((e) => AdmissionEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      permanentlyDeclined: (json['permanently_declined'] as List<dynamic>)
          .map((e) => AdmissionEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      admitted: (json['admitted'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      capacity: (json['capacity'] as num).toInt(),
    );
  }

  final bool approvalRequired;

  final List<AdmissionEntry> waiting;

  final List<AdmissionEntry> permanentlyDeclined;

  final List<String> admitted;

  final int capacity;

  Map<String, dynamic> toJson() {
    return {
      'approval_required': approvalRequired,
      'waiting': waiting.map((e) => e.toJson()).toList(),
      'permanently_declined': permanentlyDeclined
          .map((e) => e.toJson())
          .toList(),
      'admitted': admitted,
      'capacity': capacity,
    };
  }

  static bool canParse(Map<String, dynamic> json) {
    return json.containsKey('approval_required') &&
        json['approval_required'] is bool &&
        json.containsKey('waiting') &&
        json.containsKey('permanently_declined') &&
        json.containsKey('admitted') &&
        json.containsKey('capacity') &&
        json['capacity'] is num;
  }

  AdmissionSnapshot copyWith({
    bool? approvalRequired,
    List<AdmissionEntry>? waiting,
    List<AdmissionEntry>? permanentlyDeclined,
    List<String>? admitted,
    int? capacity,
  }) {
    return AdmissionSnapshot(
      approvalRequired: approvalRequired ?? this.approvalRequired,
      waiting: waiting ?? this.waiting,
      permanentlyDeclined: permanentlyDeclined ?? this.permanentlyDeclined,
      admitted: admitted ?? this.admitted,
      capacity: capacity ?? this.capacity,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdmissionSnapshot &&
            approvalRequired == other.approvalRequired &&
            listEquals(waiting, other.waiting) &&
            listEquals(permanentlyDeclined, other.permanentlyDeclined) &&
            listEquals(admitted, other.admitted) &&
            capacity == other.capacity;
  }

  @override
  int get hashCode {
    return Object.hash(
      approvalRequired,
      Object.hashAll(waiting),
      Object.hashAll(permanentlyDeclined),
      Object.hashAll(admitted),
      capacity,
    );
  }

  @override
  String toString() {
    return 'AdmissionSnapshot(approvalRequired: $approvalRequired, waiting: $waiting, permanentlyDeclined: $permanentlyDeclined, admitted: $admitted, capacity: $capacity)';
  }
}
