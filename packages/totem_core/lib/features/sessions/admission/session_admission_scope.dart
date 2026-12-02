import 'package:flutter/widgets.dart';
import 'package:totem_core/core/api/api_client/api_client.dart'
    show AdmissionEntry;

/// Live admission queue state and actions for descendants of the session.
class SessionAdmissionScope extends InheritedWidget {
  const SessionAdmissionScope({
    required this.requests,

    required this.enabled,
    required this.busy,
    required this.onDecision,
    required this.onDeclinePermanently,
    required this.onAdmitAll,
    required this.onRetry,
    required this.onRefresh,

    required this.error,
    required super.child,
    super.key,
  });

  final List<AdmissionEntry> requests;

  final bool enabled;
  final bool busy;
  final VoidCallback? onRetry;
  final VoidCallback? onRefresh;

  final String? error;
  final Future<void> Function(AdmissionEntry, bool) onDecision;
  final Future<void> Function(AdmissionEntry) onDeclinePermanently;
  final Future<bool> Function() onAdmitAll;

  static SessionAdmissionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionAdmissionScope>();

  @override
  bool updateShouldNotify(SessionAdmissionScope oldWidget) => true;
}
