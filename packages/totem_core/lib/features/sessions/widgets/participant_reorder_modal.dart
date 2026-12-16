import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_roster.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

const sessionReorderParticipantsRouteName = 'session-reorder-participants';

/// Opens Reorder Participants in the room's side panel.
void showParticipantReorderModals(BuildContext context) =>
    openSessionPanel(context, SessionPanel.reorder);

/// Presents Reorder Participants where the side panel does not dock.
Future<void> presentParticipantReorder(BuildContext context) =>
    showSessionPanelOverlay(
      context,
      routeName: sessionReorderParticipantsRouteName,
      builder: (sheet) => ParticipantReorderWidget(sheet: sheet),
    );

/// The name shown for [identity]: the name the participant joined the room
/// with, then their profile name, then the identity itself.
String participantDisplayName(
  String identity, {
  ParticipantInfo? participant,
  String? profileName,
}) {
  final roomName = participant?.name.trim();
  if (roomName != null && roomName.isNotEmpty) return roomName;
  final name = profileName?.trim();
  if (name != null && name.isNotEmpty) return name;
  return identity;
}

class ParticipantReorderWidget extends ConsumerStatefulWidget {
  const ParticipantReorderWidget({this.sheet = false, super.key});

  /// Whether the panel is presented as a phone bottom sheet.
  final bool sheet;

  @override
  ConsumerState<ParticipantReorderWidget> createState() =>
      _ParticipantReorderWidgetState();
}

class _ParticipantReorderWidgetState
    extends ConsumerState<ParticipantReorderWidget> {
  List<String> _localOrder = [];
  var _loading = false;

  void _close() => closeSessionPanel(context, ref, SessionPanel.reorder);

  void _showParticipantInfo(String identity) {
    showResponsiveModal<void>(
      context: sessionNavigatorContext(context),
      useRootNavigator: false,
      showDragHandle: true,
      bottomSheetBuilder: (context) => Row(
        children: [Expanded(child: _ParticipantInfo(participant: identity))],
      ),
      largeScreenBuilder: (context) => _ParticipantInfo(participant: identity),
    );
  }

  Future<void> _save() async {
    // Kept alive by the room, so it can be cleared after this panel unmounts.
    final presentation = ref.read(sessionPresentationProvider.notifier)
      ..setBusy(SessionPanel.reorder, busy: true);
    try {
      await _saveOrder();
    } finally {
      presentation.setBusy(SessionPanel.reorder, busy: false);
    }
  }

  Future<void> _saveOrder() async {
    setState(() => _loading = true);
    final session = ref.read(currentSessionProvider);
    if (session == null) {
      setState(() => _loading = false);
      return;
    }
    final latestState = ref.read(currentSessionStateProvider);
    final latestIdentities = ref
        .read(sessionParticipantsProvider)
        .map((participant) => participant.identity)
        .toSet();
    if (latestState == null ||
        !_rosterReady(
          ref.read(
            keeperAdmissionRosterProvider(
              latestState.roomState.sessionSlug,
              latestState.roomState.keeper,
            ),
          ),
          latestState.participants.participants.map(
            (participant) => participant.identity,
          ),
          latestIdentities,
          latestState.roomState.keeper,
        )) {
      setState(() => _loading = false);
      return;
    }
    _syncOrder(
      latestIdentities,
      latestState.roomState.talkingOrder,
      latestState.roomState.keeper,
    );
    final wasSaved = await _updateParticipantOrder(
      session,
      List.of(_localOrder),
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (wasSaved) _close();
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(
      currentSessionStateProvider.select(
        (state) => state == null
            ? null
            : (
                talkingOrder: state.roomState.talkingOrder,
                sessionSlug: state.roomState.sessionSlug,
                connected: state.participants.participants,
                keeper: state.roomState.keeper,
                speakingNow: state.speakingNow,
              ),
      ),
    );
    final visibleParticipants = ref.watch(sessionParticipantsProvider);
    final visibleIdentities = visibleParticipants
        .map((participant) => participant.identity)
        .toSet();
    final keeperSlug = sessionState?.keeper;
    // Without session state there is nothing to reorder.
    final hasKeeper =
        keeperSlug != null && visibleIdentities.contains(keeperSlug);
    var canSave = false;
    var reorderableParticipants = const <String>[];
    if (sessionState != null) {
      final keeper = sessionState.keeper;
      final roster = ref.watch(
        keeperAdmissionRosterProvider(sessionState.sessionSlug, keeper),
      );
      _syncOrder(visibleIdentities, sessionState.talkingOrder, keeper);
      reorderableParticipants = _localOrder
          .where((participant) => participant != keeper)
          .toList();
      canSave =
          hasKeeper &&
          _rosterReady(
            roster,
            sessionState.connected.map((participant) => participant.identity),
            visibleIdentities,
            keeper,
          );
    }

    Widget item(String identity, int index, {required bool isKeeper}) =>
        _ParticipantReorderItem(
          key: ValueKey(identity),
          participantIdentity: identity,
          participant: visibleParticipants.firstWhereOrNull(
            (p) => p.identity == identity,
          ),
          index: index,
          isSpeakingNow: identity == sessionState?.speakingNow,
          isKeeper: isKeeper,
          onTap: () => _showParticipantInfo(identity),
        );

    return PopScope(
      canPop: !_loading,
      child: SessionPanelScaffold(
        title: 'Reorder Participants',
        subtitle: hasKeeper ? 'Drag to set participant order' : null,
        closeLabel: 'Close reorder participants',
        onClose: _loading ? null : _close,
        sheet: widget.sheet,
        body: keeperSlug == null || !hasKeeper
            ? const SingleChildScrollView(
                padding: sessionPanelBodyPadding,
                child: SessionPanelMessage('No participants to reorder'),
              )
            : CustomScrollView(
                shrinkWrap: widget.sheet,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      sessionPanelHorizontalPadding,
                      16,
                      sessionPanelHorizontalPadding,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: item(keeperSlug, 0, isKeeper: true),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      sessionPanelHorizontalPadding,
                      0,
                      sessionPanelHorizontalPadding,
                      16,
                    ),
                    sliver: SliverReorderableList(
                      itemCount: reorderableParticipants.length,
                      onReorderItem: (oldIndex, newIndex) {
                        final updatedOrder = reorderableParticipants.toList();
                        final moved = updatedOrder.removeAt(oldIndex);
                        updatedOrder.insert(newIndex, moved);
                        setState(() {
                          _localOrder = [keeperSlug, ...updatedOrder];
                        });
                      },
                      itemBuilder: (context, index) => item(
                        reorderableParticipants[index],
                        index,
                        isKeeper: false,
                      ),
                    ),
                  ),
                ],
              ),
        footer: !hasKeeper
            ? null
            : Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: SessionButtonStyle.outlined(),
                      onPressed: _loading ? null : _close,
                      child: const Text('Cancel'),
                    ),
                  ),
                  Expanded(
                    child: ElevatedButton(
                      style: SessionButtonStyle.filled(),
                      onPressed: _loading || !canSave ? null : _save,
                      child: _loading
                          ? const LoadingIndicator(
                              color: AppTheme.white,
                              size: 24,
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  bool _rosterReady(
    AsyncValue<KeeperAdmissionRosterStore> roster,
    Iterable<String> connected,
    Set<String> visible,
    String keeper,
  ) {
    final store = roster.value;
    if (roster.isLoading || roster.hasError || store == null) return false;
    final ready = store.members.toSet().difference(
      store.awaitingReadiness.toSet(),
    );
    final expected = connected
        .where((identity) => identity == keeper || ready.contains(identity))
        .toSet();
    return expected.contains(keeper) &&
        const SetEquality<String>().equals(expected, visible);
  }

  void _syncOrder(
    Set<String> visible,
    List<String> talkingOrder,
    String keeper,
  ) {
    final ordered = <String>{
      if (visible.contains(keeper)) keeper,
      ..._localOrder.where(visible.contains),
      ...talkingOrder.where(visible.contains),
      ...visible,
    };
    _localOrder = ordered.toList();
  }

  Future<bool> _updateParticipantOrder(
    SessionController session,
    List<String> newOrder,
  ) async {
    try {
      await ref
          .read(sessionKeeperControllerProvider(session).notifier)
          .reorder(newOrder);
      return true;
    } catch (error) {
      if (mounted) {
        await ErrorHandler.showErrorDialog(
          sessionNavigatorContext(context),
          useRootNavigator: false,
          title: 'Error Reordering Participants',
          message: 'An error occurred while reordering participants',
        );
      }
      return false;
    }
  }
}

class _ParticipantInfo extends ConsumerWidget {
  const _ParticipantInfo({required this.participant});

  final String participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final participant = ref.watch(userProfileProvider(this.participant));
    return DefaultTextStyle.merge(
      style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.slate),
      child: IntrinsicWidth(
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16.0),
            child: participant.when(
              data: (user) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: UserAvatar.fromUserSchema(
                      user,
                      radius: 42,
                      borderWidth: 0,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user.name.value ?? user.slug.value ?? 'Participant',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.slate,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${user.circleCount.value ?? 0}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate,
                    ),
                  ),
                  const Text(
                    'Sessions joined',
                    style: TextStyle(color: AppTheme.slate),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    DateFormat('MMM, yyyy').format(user.dateCreated),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate,
                    ),
                  ),
                  const Text(
                    'Member Since',
                    style: TextStyle(color: AppTheme.slate),
                  ),
                ],
              ),
              error: (error, stackTrace) =>
                  const Text('Error loading user info'),
              loading: () => const LoadingIndicator(),
            ),
          ),
        ),
      ),
    );
  }
}

class _ParticipantReorderItem extends ConsumerWidget {
  const _ParticipantReorderItem({
    required this.participantIdentity,
    required this.participant,
    required this.index,
    required this.isSpeakingNow,
    required this.isKeeper,
    required this.onTap,
    super.key,
  });

  final String participantIdentity;
  final ParticipantInfo? participant;
  final int index;
  final bool isSpeakingNow;
  final bool isKeeper;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileName = ref.watch(
      userProfileProvider(
        participantIdentity,
      ).select((user) => user.value?.name.value),
    );
    final subtitle = [
      if (isKeeper) 'Keeper',
      if (isSpeakingNow) 'Speaking now',
    ].join(' · ');

    final name = participantDisplayName(
      participantIdentity,
      participant: participant,
      profileName: profileName,
    );

    return SessionPanelParticipantTile(
      avatar: SessionPanelAvatar(slug: participantIdentity),
      name: name,
      subtitle: subtitle.isEmpty ? null : subtitle,
      highlighted: isSpeakingNow,
      onTap: onTap,
      trailing: SizedBox.square(
        dimension: 40,
        child: isKeeper
            ? const Center(
                child: TotemIcon(
                  TotemIcons.lock,
                  size: 20,
                  color: AppTheme.gray,
                ),
              )
            : Semantics(
                container: true,
                label: 'Drag to reorder $name',
                button: true,
                excludeSemantics: true,
                child: ReorderableDragStartListener(
                  index: index,
                  child: const MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Center(
                      child: TotemIcon(
                        TotemIcons.dragHandle,
                        size: 20,
                        color: AppTheme.slate,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
