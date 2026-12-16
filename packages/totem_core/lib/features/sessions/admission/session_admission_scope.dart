import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';

/// Live admission queue state and actions for descendants of the session.
class SessionAdmissionScope extends InheritedWidget {
  const SessionAdmissionScope({
    required this.requests,
    required this.attempts,
    required this.enabled,
    required this.busy,
    required this.onDecision,
    required this.onDeclinePermanently,
    required this.onAdmitAll,
    required this.onRetry,
    required this.onResetCorruptData,
    required super.child,
    this.recoveryMessage,
    this.unresolvedRemovals = const {},
    this.corruptRemovalJournal = false,
    this.onReconcileRemoval,
    this.onResetCorruptRemovalJournal,
    super.key,
  });

  final String? recoveryMessage;
  final Set<String> unresolvedRemovals;
  final bool corruptRemovalJournal;
  final AsyncCallback? onResetCorruptRemovalJournal;
  final Future<void> Function(String identity, bool removed)?
  onReconcileRemoval;
  final List<AdmissionRequest> requests;
  final List<KeeperAdmissionAttempt> attempts;
  final bool enabled;
  final bool busy;
  final VoidCallback? onRetry;
  final AsyncCallback? onResetCorruptData;
  final Future<void> Function(AdmissionRequest, bool) onDecision;
  final AsyncValueSetter<AdmissionRequest> onDeclinePermanently;
  final AsyncValueGetter<bool> onAdmitAll;

  static SessionAdmissionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionAdmissionScope>();

  @override
  bool updateShouldNotify(SessionAdmissionScope oldWidget) => true;
}
