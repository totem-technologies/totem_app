import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/admission/session_admission_list.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

enum _DeclineAction { once, permanently }

class KeeperAdmissionPanel extends StatefulWidget {
  const KeeperAdmissionPanel({
    required this.requests,
    required this.onDecision,
    required this.onAdmitAll,
    required this.onClose,
    required this.busy,
    required this.desktop,
    this.onDeclinePermanently,

    this.embedded = false,
    this.loading = false,
    this.error,
    this.onRetry,
    super.key,
  });

  final List<AdmissionEntry> requests;
  final Future<void> Function(AdmissionEntry request, bool approve) onDecision;
  final Future<void> Function(AdmissionEntry request)? onDeclinePermanently;

  final Future<void> Function() onAdmitAll;
  final VoidCallback onClose;
  final bool busy;
  final bool desktop;
  final bool embedded;
  final bool loading;
  final Object? error;
  final VoidCallback? onRetry;

  @override
  State<KeeperAdmissionPanel> createState() => _KeeperAdmissionPanelState();
}

class _KeeperAdmissionPanelState extends State<KeeperAdmissionPanel> {
  bool _isCurrent(AdmissionEntry entry) =>
      widget.requests.any((current) => current.requestId == entry.requestId);

  String _name(AdmissionEntry entry) =>
      entry.user.name.value ?? entry.user.slug.value ?? 'Participant';

  Widget? _avatar(AdmissionEntry entry) {
    final slug = entry.user.slug.value;
    return slug == null
        ? null
        : UserAvatar.slug(slug, radius: 18, borderWidth: 0);
  }

  @override
  Widget build(BuildContext context) {
    final content = SizedBox(
      width: widget.desktop ? 380 : double.infinity,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (widget.loading) const LinearProgressIndicator(),
            if (widget.error != null)
              Text(
                'Admission could not be updated. Check your connection and retry.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppTheme.slate),
              ),
            if (widget.error != null && widget.onRetry != null)
              OutlinedButton(
                onPressed: widget.loading || widget.busy
                    ? null
                    : widget.onRetry,
                child: const Text('Retry'),
              ),
            SessionAdmissionList(
              guests: [
                for (final entry in widget.requests)
                  SessionAdmissionGuest(
                    id: entry.requestId,
                    name: _name(entry),
                    avatar: _avatar(entry),
                  ),
              ],
              busy: widget.busy || widget.loading,
              onClose: widget.onClose,
              onAdmit: (id) {
                final entry = widget.requests.firstWhereOrNull(
                  (entry) => entry.requestId == id,
                );
                if (entry != null) widget.onDecision(entry, true);
              },
              onDecline: (id) async {
                final entry = widget.requests.firstWhereOrNull(
                  (entry) => entry.requestId == id,
                );
                if (entry == null) return;
                final action = await showDialog<_DeclineAction>(
                  context: sessionNavigatorContext(context),
                  useRootNavigator: false,
                  builder: (dialogContext) => ConfirmationDialog(
                    content:
                        'Are you sure you want to decline ${_name(entry)}?'
                        '${widget.onDeclinePermanently == null ? '' : '\n\nDecline Permanently also declines future requests for this Session.'}',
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
                if (!mounted || !_isCurrent(entry)) return;
                if (action == _DeclineAction.once) {
                  await widget.onDecision(entry, false);
                } else if (action == _DeclineAction.permanently) {
                  await widget.onDeclinePermanently?.call(entry);
                }
              },
              onAdmitAll: () => widget.onAdmitAll(),
            ),
          ],
        ),
      ),
    );
    if (widget.embedded) return SizedBox.expand(child: content);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight:
              MediaQuery.sizeOf(context).height *
              (widget.desktop ? 0.65 : 0.35),
        ),
        child: content,
      ),
    );
  }
}
