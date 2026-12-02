import 'package:flutter/widgets.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

/// Server-backed Keeper admission state and actions for session descendants.
class SessionAdmissionScope extends InheritedWidget {
  const SessionAdmissionScope({
    required this.requests,
    required this.permanentlyDeclined,
    required this.enabled,
    required this.busy,
    required this.loading,
    required this.onDecision,
    required this.onDeclinePermanently,
    required this.onAllow,
    required this.onAdmitAll,
    required super.child,
    this.error,
    this.onRetry,
    super.key,
  });

  final List<AdmissionEntry> requests;
  final List<AdmissionEntry> permanentlyDeclined;
  final bool enabled;
  final bool busy;
  final bool loading;
  final Object? error;
  final VoidCallback? onRetry;
  final Future<void> Function(AdmissionEntry, bool) onDecision;
  final Future<void> Function(AdmissionEntry) onDeclinePermanently;
  final Future<void> Function(AdmissionEntry) onAllow;
  final Future<bool> Function() onAdmitAll;

  static SessionAdmissionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionAdmissionScope>();

  @override
  bool updateShouldNotify(SessionAdmissionScope oldWidget) => true;
}
