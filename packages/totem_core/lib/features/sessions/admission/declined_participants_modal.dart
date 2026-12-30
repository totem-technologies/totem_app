import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

const sessionDeclinedParticipantsRouteName = 'session-declined-participants';

const _title = 'Declined Participants';
const _closeKey = Key('close-declined-participants-modal');
const _closeLabel = 'Close declined participants';
const _emptyMessage = 'No participants have been declined';

/// Opens Declined Participants in the room's side panel.
void showDeclinedParticipantsModal(BuildContext context) =>
    openSessionPanel(context, SessionPanel.declined);

/// Presents Declined Participants where the side panel does not dock.
Future<void> presentDeclinedParticipants(BuildContext context) =>
    showSessionPanelOverlay(
      context,
      routeName: sessionDeclinedParticipantsRouteName,
      builder: (sheet) => DeclinedParticipantsPanel(sheet: sheet),
    );

/// Declined Participants for the live session's keeper.
class DeclinedParticipantsPanel extends ConsumerWidget {
  const DeclinedParticipantsPanel({this.sheet = false, super.key});

  final bool sheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(
      currentSessionStateProvider.select(
        (state) => state == null
            ? null
            : (
                sessionSlug: state.roomState.sessionSlug,
                keeper: state.roomState.keeper,
              ),
      ),
    );
    if (room == null) {
      return SessionPanelScaffold(
        title: _title,
        closeKey: _closeKey,
        closeLabel: _closeLabel,
        onClose: () => closeSessionPanel(context, ref, SessionPanel.declined),
        sheet: sheet,
        body: const SingleChildScrollView(
          padding: sessionPanelBodyPadding,
          child: SessionPanelMessage(_emptyMessage),
        ),
      );
    }
    return DeclinedParticipants(
      sessionSlug: room.sessionSlug,
      keeperIdentity: room.keeper,
      sheet: sheet,
    );
  }
}

/// Lists participants the keeper declined permanently and lets the keeper
/// allow them to request again.
class DeclinedParticipants extends ConsumerStatefulWidget {
  const DeclinedParticipants({
    required this.sessionSlug,
    required this.keeperIdentity,
    this.sheet = false,
    super.key,
  });

  final String sessionSlug;
  final String keeperIdentity;
  final bool sheet;

  @override
  ConsumerState<DeclinedParticipants> createState() =>
      _DeclinedParticipantsState();
}

class _DeclinedParticipantsState extends ConsumerState<DeclinedParticipants> {
  final _restoringIdentities = <String>{};
  Set<String>? _knownIdentities;

  DeclinedSessionParticipantsProvider get _provider =>
      declinedSessionParticipantsProvider(
        widget.sessionSlug,
        widget.keeperIdentity,
      );

  Future<void> _allow(String identity, String? name) async {
    if (_restoringIdentities.isNotEmpty) return;
    setState(() => _restoringIdentities.add(identity));
    try {
      await ref.read(_provider.notifier).allow(identity);
    } catch (error, stackTrace) {
      ErrorHandler.report(
        error,
        stackTrace: stackTrace,
        message: 'Failed to allow declined participant',
      );
      if (mounted) {
        await ErrorHandler.showErrorDialog(
          sessionNavigatorContext(context),
          useRootNavigator: false,
          message: 'Failed to allow ${name ?? identity}',
        );
      }
    } finally {
      if (mounted) setState(() => _restoringIdentities.remove(identity));
    }
  }

  @override
  Widget build(BuildContext context) {
    final declined = ref.watch(_provider);
    final identities = switch (declined) {
      AsyncData<Set<String>>(:final value) => _knownIdentities = value,
      AsyncError<Set<String>>() => _knownIdentities,
      AsyncLoading<Set<String>>() => null,
    };
    final participants = identities?.toList()?..sort();

    return SessionPanelScaffold(
      title: _title,
      subtitle: participants == null || participants.isEmpty
          ? null
          : 'Tap Allow to remove a declined participant',
      closeKey: _closeKey,
      closeLabel: _closeLabel,
      onClose: () => closeSessionPanel(context, ref, SessionPanel.declined),
      sheet: widget.sheet,
      body: switch (participants) {
        null => declined.when(
          loading: () => const Center(
            child: Padding(
              padding: sessionPanelBodyPadding,
              child: TotemLoadingIndicator(
                semanticsLabel: 'Loading declined participants',
              ),
            ),
          ),
          error: (error, stackTrace) => ErrorScreen(
            hideAppBar: true,
            showHomeButton: false,
            title: 'Failed to load declined participants',
            onRetry: () async => ref.invalidate(_provider),
          ),
          data: (_) => const SizedBox.shrink(),
        ),
        [] => const SingleChildScrollView(
          padding: sessionPanelBodyPadding,
          child: SessionPanelMessage(_emptyMessage),
        ),
        _ => ListView.builder(
          shrinkWrap: widget.sheet,
          padding: sessionPanelBodyPadding,
          itemCount: participants.length,
          itemBuilder: (context, index) => _DeclinedParticipantItem(
            key: ValueKey(participants[index]),
            identity: participants[index],
            disabled: _restoringIdentities.isNotEmpty,
            onAllow: _allow,
          ),
        ),
      },
    );
  }
}

class _DeclinedParticipantItem extends ConsumerWidget {
  const _DeclinedParticipantItem({
    required this.identity,
    required this.disabled,
    required this.onAllow,
    super.key,
  });

  final String identity;
  final bool disabled;
  final Future<void> Function(String identity, String? name) onAllow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProfileProvider(identity));
    final name = user.value?.name.value;

    return SessionPanelParticipantTile(
      avatar: SessionPanelAvatar(slug: identity),
      name: name ?? identity,
      trailing: SizedBox(
        width: 88,
        child: OutlinedButton(
          style: SessionButtonStyle.outlined(compact: true),
          onPressed: disabled ? null : () => onAllow(identity, name),
          child: const Text('Allow'),
        ),
      ),
    );
  }
}
