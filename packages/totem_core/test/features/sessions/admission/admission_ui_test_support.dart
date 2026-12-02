import 'package:flutter/foundation.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

class AdmissionUiSession extends Mock implements SessionController {
  AdmissionUiSession(this.admission);
  @override
  final AdmissionUiService admission;
}

AdmissionEntry admissionEntry(String identity, {String? name}) =>
    AdmissionEntry(
      user: PublicUserSchema(
        name: Omittable(name ?? identity),
        slug: Omittable(identity),
        profileAvatarType: ProfileAvatarTypeEnum.td,
        dateCreated: DateTime.utc(2024),
      ),
      requestId: 'request-$identity',
    );

AdmissionSnapshot admissionSnapshot({
  List<AdmissionEntry> waiting = const [],
  List<AdmissionEntry> permanentlyDeclined = const [],
  List<String> admitted = const [],
  bool approvalRequired = true,
}) => AdmissionSnapshot(
  approvalRequired: approvalRequired,
  waiting: waiting,
  permanentlyDeclined: permanentlyDeclined,
  admitted: admitted,
  capacity: 12,
);

class AdmissionUiService extends ChangeNotifier
    implements SessionAdmissionService {
  AdmissionUiService(this.snapshot);

  @override
  AdmissionSnapshot? snapshot;
  @override
  bool mounted = true;
  @override
  bool busy = false;
  @override
  String? error;
  final decisions = <(AdmissionEntry, AdmissionDecisionInputDecision)>[];
  final allowed = <AdmissionEntry>[];
  int admitAllCalls = 0;
  int syncCalls = 0;
  Future<void> Function(AdmissionEntry)? onAllow;
  final settingCommands = <bool>[];
  Future<void> Function(bool)? onSetting;

  @override
  List<AdmissionEntry> get requests => snapshot?.waiting ?? [];
  @override
  List<AdmissionEntry> get declined => snapshot?.permanentlyDeclined ?? [];
  @override
  bool get approvalRequired => snapshot?.approvalRequired ?? true;

  void update(AdmissionSnapshot? value, {String? failure}) {
    snapshot = value;
    error = failure;
    notifyListeners();
  }

  @override
  void sync() {
    syncCalls++;
  }

  @override
  Future<void> decide(
    AdmissionEntry entry,
    AdmissionDecisionInputDecision decision,
  ) async {
    decisions.add((entry, decision));
  }

  @override
  Future<void> allow(AdmissionEntry entry) async {
    allowed.add(entry);
    await onAllow?.call(entry);
  }

  @override
  Future<bool> admitAll() async {
    admitAllCalls++;
    return true;
  }

  @override
  Future<void> setApprovalRequired(bool value) async {
    settingCommands.add(value);
    await onSetting?.call(value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
