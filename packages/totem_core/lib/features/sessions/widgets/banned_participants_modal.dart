import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/repositories/user_repository.dart';

import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

const sessionBannedParticipantsRouteName = 'session-banned-participants';

/// Opens Banned Participants in the room's side panel.
void showBannedParticipantsModal(BuildContext context) =>
    openSessionPanel(context, SessionPanel.banned);

/// Presents Banned Participants where the side panel does not dock.
Future<void> presentBannedParticipants(BuildContext context) =>
    showSessionPanelOverlay(
      context,
      routeName: sessionBannedParticipantsRouteName,
      builder: (sheet) => BannedParticipantsPanel(sheet: sheet),
    );

/// Banned Participants for the live session's keeper.
class BannedParticipantsPanel extends ConsumerWidget {
  const BannedParticipantsPanel({this.sheet = false, super.key});

  final bool sheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banned = ref.watch(
      currentSessionStateProvider.select(
        (state) =>
            state?.roomState.bannedParticipantsOrDefault ?? const <String>[],
      ),
    );
    return BannedParticipants(
      participants: banned,
      sheet: sheet,
      onUnban: (slug) async {
        final session = ref.read(currentSessionProvider);
        if (session == null) throw StateError('No active session');
        await ref
            .read(sessionKeeperControllerProvider(session).notifier)
            .unbanParticipant(slug);
      },
      onClose: () => closeSessionPanel(context, ref, SessionPanel.banned),
    );
  }
}

/// Lists banned participants and lets the keeper unban them.
class BannedParticipants extends StatefulWidget {
  const BannedParticipants({
    required this.participants,
    required this.onUnban,
    required this.onClose,
    this.sheet = false,
    super.key,
  });

  /// Slugs of the banned participants.
  final List<String> participants;
  final Future<void> Function(String slug) onUnban;
  final VoidCallback? onClose;
  final bool sheet;

  @override
  State<BannedParticipants> createState() => _BannedParticipantsState();
}

class _BannedParticipantsState extends State<BannedParticipants> {
  /// Hidden right away; the room state catches up after the unban.
  final _unbannedSlugs = <String>{};

  @override
  void didUpdateWidget(covariant BannedParticipants oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Forget slugs the room state has dropped, so someone banned again
    // shows up.
    _unbannedSlugs.retainAll(widget.participants);
  }

  @override
  Widget build(BuildContext context) {
    final bannedParticipants = widget.participants
        .where((slug) => !_unbannedSlugs.contains(slug))
        .toList();

    return SessionPanelScaffold(
      title: 'Banned Participants',
      subtitle: bannedParticipants.isEmpty
          ? null
          : 'Tap Unban to allow a participant to rejoin',
      closeKey: const Key('close-banned-participants-modal'),
      closeLabel: 'Close banned participants',
      onClose: widget.onClose,
      sheet: widget.sheet,
      body: bannedParticipants.isEmpty
          ? const SingleChildScrollView(
              padding: sessionPanelBodyPadding,
              child: SessionPanelMessage('No participants have been banned'),
            )
          : ListView.builder(
              shrinkWrap: widget.sheet,
              padding: sessionPanelBodyPadding,
              itemCount: bannedParticipants.length,
              itemBuilder: (context, index) {
                final participantSlug = bannedParticipants[index];
                return _BannedParticipantItem(
                  key: ValueKey(participantSlug),
                  participantSlug: participantSlug,
                  onUnban: widget.onUnban,
                  onUnbanned: () {
                    // The room state may have dropped the slug before the
                    // unban returned; hiding it then would hide a later ban.
                    if (!mounted ||
                        !widget.participants.contains(participantSlug)) {
                      return;
                    }
                    setState(() => _unbannedSlugs.add(participantSlug));
                  },
                );
              },
            ),
    );
  }
}

class _BannedParticipantItem extends ConsumerStatefulWidget {
  const _BannedParticipantItem({
    required this.participantSlug,
    required this.onUnban,
    required this.onUnbanned,
    super.key,
  });

  final String participantSlug;
  final Future<void> Function(String slug) onUnban;
  final VoidCallback onUnbanned;

  @override
  ConsumerState<_BannedParticipantItem> createState() =>
      _BannedParticipantItemState();
}

class _BannedParticipantItemState
    extends ConsumerState<_BannedParticipantItem> {
  var _loading = false;

  Future<void> _onUnban(String? name) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await widget.onUnban(widget.participantSlug);
      if (!mounted) return;
      widget.onUnbanned();
    } catch (error) {
      if (mounted && context.mounted) {
        showErrorDialog(
          context,
          'Failed to unban ${name ?? widget.participantSlug}',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProfileProvider(widget.participantSlug));
    final name = user.value?.name.value;

    return SessionPanelParticipantTile(
      avatar: SessionPanelAvatar(slug: widget.participantSlug),
      name: name ?? widget.participantSlug,
      trailing: SizedBox(
        width: 88,
        child: _loading
            ? const Center(
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                ),
              )
            : OutlinedButton(
                style: SessionButtonStyle.outlined(compact: true),
                onPressed: () => _onUnban(name),
                child: const Text('Unban'),
              ),
      ),
    );
  }
}
