import 'dart:async';

import 'package:collection/collection.dart';

import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart'
    show AdmissionEntry;

import 'package:totem_core/features/sessions/admission/session_admission_list.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

enum _DeclineAction { once, permanently }

/// The Widgetbook admission list hosted above the existing live Session UI.
class KeeperAdmissionPanel extends StatefulWidget {
  const KeeperAdmissionPanel({
    required this.requests,
    required this.onDecision,
    required this.onAdmitAll,
    required this.onClose,
    required this.busy,
    required this.desktop,

    this.onDeclinePermanently,
    this.error,
    this.onRefresh,

    this.embedded = false,
    super.key,
  });

  final List<AdmissionEntry> requests;
  final Future<void> Function(AdmissionEntry request, bool approve) onDecision;
  final Future<void> Function(AdmissionEntry request)? onDeclinePermanently;
  final VoidCallback onAdmitAll;
  final VoidCallback onClose;
  final String? error;
  final VoidCallback? onRefresh;

  final bool busy;
  final bool desktop;

  /// Whether the panel is hosted by a parent-owned docked surface.
  final bool embedded;

  @override
  State<KeeperAdmissionPanel> createState() => _KeeperAdmissionPanelState();
}

class _KeeperAdmissionPanelState extends State<KeeperAdmissionPanel> {
  bool _isCurrent(AdmissionEntry request) =>
      widget.requests.any((current) => current.requestId == request.requestId);

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final theme = Theme.of(context);

    final content = SizedBox(
      width: widget.desktop ? 380 : double.infinity,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (widget.error case final error?)
              Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            if (widget.onRefresh case final refresh?)
              OutlinedButton(
                onPressed: refresh,
                child: const Text('Retry refresh'),
              ),

            SessionAdmissionList(
              guests: [
                for (final request in widget.requests)
                  SessionAdmissionGuest(
                    id: request.requestId,
                    name: request.user.name.value ?? request.requestId,
                    avatar: UserAvatar.slug(
                      request.user.slug.value ?? request.requestId,
                      radius: 18,
                      borderWidth: 0,
                    ),
                  ),
              ],
              busy: widget.busy,
              onClose: widget.onClose,
              onAdmit: (id) {
                final request = widget.requests.firstWhereOrNull(
                  (request) => request.requestId == id,
                );
                if (request == null) return;
                unawaited(widget.onDecision(request, true));
              },
              onDecline: (id) async {
                final request = widget.requests.firstWhereOrNull(
                  (request) => request.requestId == id,
                );
                if (request == null) return;
                final action = await showDialog<_DeclineAction>(
                  context: sessionNavigatorContext(context),
                  useRootNavigator: false,
                  builder: (dialogContext) => ConfirmationDialog(
                    content:
                        'Are you sure you want to decline ${request.user.name.value ?? request.requestId}?'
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
          ],
        ),
      ),
    );
    if (widget.embedded) return SizedBox.expand(child: content);

    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: height * (widget.desktop ? 0.65 : 0.35),
        ),
        child: content,
      ),
    );
  }
}
