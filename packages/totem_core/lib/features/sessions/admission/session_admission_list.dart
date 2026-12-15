import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

/// Display-only admission data. IDs come from the owner.
class SessionAdmissionGuest {
  const SessionAdmissionGuest({
    required this.id,
    required this.name,
    this.avatar,
  });
  final String id;
  final String name;
  final Widget? avatar;
}

/// Contents of the keeper's admission sheet or side panel. The caller owns
/// the queue, decisions, busy state, and the surface that presents this list.
class SessionAdmissionList extends StatelessWidget {
  const SessionAdmissionList({
    required this.guests,
    super.key,
    this.onAdmit,
    this.onDecline,
    this.onAdmitAll,
    this.onClose,
    this.busy = false,
    this.showHeader = true,
  });

  final List<SessionAdmissionGuest> guests;
  final ValueChanged<String>? onAdmit;
  final ValueChanged<String>? onDecline;
  final VoidCallback? onAdmitAll;
  final VoidCallback? onClose;
  final bool busy;

  /// Whether the list draws its own title, Admit all and close controls.
  /// Hosts that use a [SessionPanelHeader] turn it off.
  final bool showHeader;

  /// How many guests are waiting, e.g. "2 people".
  static String countLabel(int count) => switch (count) {
    0 => 'No one is waiting',
    1 => '1 person',
    final n => '$n people',
  };

  /// The Admit all control, shown when more than one guest is waiting.
  static Widget? admitAllButton({
    required int count,
    required bool busy,
    required VoidCallback? onAdmitAll,
  }) {
    if (count <= 1) return null;
    return OutlinedButton(
      onPressed: busy ? null : onAdmitAll,
      style: SessionButtonStyle.outlined(compact: true),
      child: const Text('Admit all'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final admitAll = admitAllButton(
      count: guests.length,
      busy: busy,
      onAdmitAll: onAdmitAll,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader)
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Waiting to join',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppTheme.slate,
                        ),
                      ),
                    ),
                    Text(
                      countLabel(guests.length),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.slate,
                      ),
                    ),
                  ],
                ),
              ),
              ?admitAll,
              SessionPanelCloseButton(
                onPressed: onClose,
                label: 'Close admission',
              ),
            ],
          ),
        if (guests.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: showHeader ? 12 : 0),
            child: Text(
              "You're clear. No one is waiting.",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.slate,
              ),
            ),
          )
        else
          Padding(
            padding: EdgeInsets.only(top: showHeader ? 12 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final guest in guests) _guest(guest)],
            ),
          ),
      ],
    );
  }

  /// One waiting guest, drawn as the same participant card as the other
  /// keeper panels, with Decline and Admit on the trailing side. On narrow
  /// tiles the actions move under the name.
  Widget _guest(SessionAdmissionGuest guest) {
    return SessionPanelParticipantTile(
      avatar:
          guest.avatar ?? const CircleAvatar(child: Icon(Icons.person_outline)),
      name: guest.name,
      trailingBelowWidth: 360,
      trailing: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: busy || onDecline == null
                ? null
                : () => onDecline!(guest.id),
            style: SessionButtonStyle.outlined(compact: true),
            child: const Text('Decline'),
          ),
          ElevatedButton(
            onPressed: busy || onAdmit == null
                ? null
                : () => onAdmit!(guest.id),
            style: SessionButtonStyle.filled(compact: true),
            child: const Text('Admit'),
          ),
        ],
      ),
    );
  }
}
