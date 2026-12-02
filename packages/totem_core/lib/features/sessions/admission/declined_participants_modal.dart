import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

Future<void> showDeclinedParticipantsModal(
  BuildContext context, {
  required SessionAdmissionService service,
}) => showResponsiveModal<void>(
  context: sessionNavigatorContext(context),
  useRootNavigator: false,
  showDragHandle: false,
  bottomSheetBackgroundColor: AppTheme.cream,
  dialogBackgroundColor: AppTheme.cream,
  bottomSheetBuilder: (_) => _DeclinedParticipants(service: service),
  largeScreenBuilder: (_) =>
      SizedBox(width: 400, child: _DeclinedParticipants(service: service)),
);

class _DeclinedParticipants extends StatefulWidget {
  const _DeclinedParticipants({required this.service});

  final SessionAdmissionService service;

  @override
  State<_DeclinedParticipants> createState() => _DeclinedParticipantsState();
}

class _DeclinedParticipantsState extends State<_DeclinedParticipants> {
  final _restoring = <String>{};

  Future<void> _allow(AdmissionEntry entry) async {
    if (widget.service.busy || !_restoring.add(entry.requestId)) return;
    setState(() {});
    try {
      await widget.service.allow(entry);
    } finally {
      if (mounted) setState(() => _restoring.remove(entry.requestId));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.service,
    builder: (context, _) {
      final theme = Theme.of(context);
      final declined = widget.service.snapshot?.permanentlyDeclined ?? const [];
      final identities = declined
          .map((entry) => entry.user.slug.value)
          .whereType<String>()
          .toList();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetDragHandle(),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 20,
              end: 20,
              bottom: 6,
            ),
            child: Stack(
              children: [
                Center(
                  child: Text(
                    'Declined Participants',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    key: const Key('close-declined-participants-modal'),
                    icon: const TotemIcon(
                      TotemIcons.x,
                      size: 20,
                      color: Colors.black,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
          if (widget.service.error != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 12),
              child: Text(
                'Could not update declined participants. Please try again.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          Flexible(
            child: widget.service.loading && widget.service.snapshot == null
                ? const Center(child: CircularProgressIndicator.adaptive())
                : widget.service.error != null &&
                      widget.service.snapshot == null
                ? ErrorScreen(
                    hideAppBar: true,
                    showHomeButton: false,
                    title: 'Failed to load declined participants',
                    onRetry: () async => widget.service.sync(),
                  )
                : widget.service.snapshot == null
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Declined participants are unavailable without current Keeper access.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : CustomScrollView(
                    shrinkWrap: true,
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: 20,
                            end: 20,
                            bottom: 20,
                          ),
                          child: Text(
                            identities.isEmpty
                                ? 'No participants have been declined'
                                : 'Tap Allow to remove a declined participant',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.black,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      if (declined.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 20,
                          ),
                          sliver: SliverList.builder(
                            itemCount: declined.length,
                            itemBuilder: (context, index) {
                              final entry = declined[index];
                              final identity = entry.user.slug.value;
                              if (identity == null) {
                                return const SizedBox.shrink();
                              }
                              return _DeclinedParticipantItem(
                                key: ValueKey(entry.requestId),
                                entry: entry,
                                disabled:
                                    widget.service.busy ||
                                    _restoring.isNotEmpty,
                                onAllow: () => _allow(entry),
                              );
                            },
                          ),
                        ),
                      const SliverSafeArea(
                        top: false,
                        bottom: true,
                        sliver: SliverToBoxAdapter(),
                      ),
                    ],
                  ),
          ),
        ],
      );
    },
  );
}

class _DeclinedParticipantItem extends StatelessWidget {
  const _DeclinedParticipantItem({
    required this.entry,
    required this.disabled,
    required this.onAllow,
    super.key,
  });

  final AdmissionEntry entry;
  final bool disabled;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final identity = entry.user.slug.value!;
    final name = entry.user.name.value ?? identity;
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListTile(
        leading: SizedBox(
          width: 32,
          height: 32,
          child: UserAvatar.slug(
            identity,
            borderRadius: BorderRadius.circular(20),
            borderWidth: 0,
            error: const CircleAvatar(
              backgroundColor: Colors.grey,
              child: TotemIcon(
                TotemIcons.person,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
        ),
        title: Text(
          name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        trailing: SizedBox(
          width: 100,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
            child: OutlinedButton(
              style: SessionButtonStyle.outlined(
                compact: true,
                foregroundColor: theme.colorScheme.onSurface,
                side: BorderSide(color: theme.colorScheme.outline),
              ),
              onPressed: disabled ? null : onAllow,
              child: const Text('Allow'),
            ),
          ),
        ),
        contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
      ),
    );
  }
}
