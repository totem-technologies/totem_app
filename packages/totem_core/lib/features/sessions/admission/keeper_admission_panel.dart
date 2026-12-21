import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/admission/session_admission_list.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

enum _DeclineAction { once, permanently }

/// The keeper's Waiting to join panel: the admission queue and recent
/// admission outcomes in a [SessionPanelScaffold].
class KeeperAdmissionPanel extends StatefulWidget {
  const KeeperAdmissionPanel({
    required this.requests,
    required this.onDecision,
    required this.onAdmitAll,
    required this.onClose,
    required this.busy,
    this.attempts = const [],
    this.onDeclinePermanently,
    this.sheet = false,
    super.key,
  });

  final List<AdmissionRequest> requests;
  final List<KeeperAdmissionAttempt> attempts;
  final Future<void> Function(AdmissionRequest request, bool approve)
  onDecision;
  final AsyncValueSetter<AdmissionRequest>? onDeclinePermanently;
  final VoidCallback onAdmitAll;
  final VoidCallback onClose;
  final bool busy;

  /// Whether the panel is presented as a phone bottom sheet.
  final bool sheet;

  @override
  State<KeeperAdmissionPanel> createState() => _KeeperAdmissionPanelState();
}

class _KeeperAdmissionPanelState extends State<KeeperAdmissionPanel> {
  String _status(KeeperAdmissionStatus status) => switch (status) {
    KeeperAdmissionStatus.requested => 'Waiting for a decision',
    KeeperAdmissionStatus.joining => 'Approval sent · joining',
    KeeperAdmissionStatus.joined => 'Joined the Session',
    KeeperAdmissionStatus.joinFailed => 'Could not join · may request again',
    KeeperAdmissionStatus.timedOut => 'Join confirmation timed out',
    KeeperAdmissionStatus.denied => 'Declined',
    KeeperAdmissionStatus.cancelled => 'Canceled',
    KeeperAdmissionStatus.expired => 'Request expired',
  };

  bool _isCurrent(AdmissionRequest request) => widget.requests.any(
    (current) =>
        current.id == request.id &&
        current.senderIdentity == request.senderIdentity,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statuses = widget.attempts.where(
      (attempt) => attempt.status != KeeperAdmissionStatus.requested,
    );
    final list = SingleChildScrollView(
      padding: sessionPanelBodyPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          SessionAdmissionList(
            showHeader: false,
            guests: [
              for (final request in widget.requests)
                SessionAdmissionGuest(
                  id: request.id,
                  name: request.displayName,
                  avatar: UserAvatar.slug(
                    request.senderIdentity,
                    radius: 16,
                    borderWidth: 0,
                  ),
                ),
            ],
            busy: widget.busy,
            onClose: widget.onClose,
            onAdmit: (id) {
              final request = widget.requests.firstWhereOrNull(
                (request) => request.id == id,
              );
              if (request == null) return;
              unawaited(widget.onDecision(request, true));
            },
            onDecline: (id) async {
              final request = widget.requests.firstWhereOrNull(
                (request) => request.id == id,
              );
              if (request == null) return;
              final action = await showDialog<_DeclineAction>(
                context: sessionNavigatorContext(context),
                useRootNavigator: false,
                builder: (dialogContext) => ConfirmationDialog(
                  content:
                      'Are you sure you want to decline ${request.displayName}?'
                      '${widget.onDeclinePermanently == null ? '' : "\n\nDecline Permanently also declines future requests for this Session. You can undo this in Declined Participants."}',
                  scrollable: true,
                  confirmButtonText: 'Decline',
                  onConfirm: () async =>
                      Navigator.of(dialogContext).pop(_DeclineAction.once),
                  extraButtons: [
                    if (widget.onDeclinePermanently != null)
                      ConfirmationDialogButton.outlined(
                        type: ConfirmationDialogType.destructive,
                        onConfirm: () async => Navigator.of(
                          dialogContext,
                        ).pop(_DeclineAction.permanently),
                        child: const Text('Decline Permanently'),
                      ),
                  ],
                ),
              );
              if (!mounted || !_isCurrent(request)) return;
              if (action == _DeclineAction.once) {
                await widget.onDecision(request, false);
              } else if (action == _DeclineAction.permanently) {
                await widget.onDeclinePermanently?.call(request);
              }
            },
            onAdmitAll: widget.onAdmitAll,
          ),
          for (final attempt in statuses)
            Semantics(
              label:
                  '${attempt.request.displayName}: ${_status(attempt.status)}',
              child: Text(
                '${attempt.request.displayName} · ${_status(attempt.status)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.slate,
                ),
              ),
            ),
        ],
      ),
    );
    return SessionPanelScaffold(
      title: 'Waiting to join',
      // The body already says no one is waiting.
      subtitle: widget.requests.isEmpty
          ? null
          : SessionAdmissionList.countLabel(widget.requests.length),
      headerTrailing: SessionAdmissionList.admitAllButton(
        count: widget.requests.length,
        busy: widget.busy,
        onAdmitAll: widget.onAdmitAll,
      ),
      closeLabel: 'Close admission',
      onClose: widget.onClose,
      sheet: widget.sheet,
      body: list,
    );
  }
}
