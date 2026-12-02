import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/user_repository.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

Future<void> showParticipantReorderModals(BuildContext context) {
  return showResponsiveModal<void>(
    context: sessionNavigatorContext(context),
    useRootNavigator: false,
    bottomSheetBackgroundColor: AppTheme.cream,
    dialogBackgroundColor: AppTheme.cream,
    bottomSheetBuilder: (context) => const ParticipantReorderWidget(),
    largeScreenBuilder: (context) =>
        const SizedBox(width: 600, child: ParticipantReorderWidget()),
  );
}

class ParticipantReorderWidget extends ConsumerStatefulWidget {
  const ParticipantReorderWidget({super.key});

  @override
  ConsumerState<ParticipantReorderWidget> createState() =>
      _ParticipantReorderWidgetState();
}

class _ParticipantReorderWidgetState
    extends ConsumerState<ParticipantReorderWidget> {
  String? _selectedIdentity;

  List<String> _localOrder = [];
  var _loading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sessionState = ref.watch(
      currentSessionStateProvider.select(
        (state) => state == null
            ? null
            : (
                talkingOrder: state.roomState.talkingOrder,

                connected: state.participants.participants,
                keeper: state.roomState.keeper,
                speakingNow: state.speakingNow,
              ),
      ),
    );
    final visibleParticipants = ref.watch(sessionParticipantsProvider);
    if (sessionState == null) return const SizedBox.shrink();

    final admitted = ref.watch(admittedSessionParticipantIdentitiesProvider);
    final session = ref.watch(currentSessionProvider);
    final recipients = session?.admission.serverDataRecipients;
    final visibleIdentities = _visibleIdentities(
      visibleParticipants: visibleParticipants,
      connectedParticipants: session?.transport?.participants ?? const [],
      talkingOrder: sessionState.talkingOrder,
      admitted: admitted,
    );
    _syncOrder(
      visibleIdentities,
      sessionState.talkingOrder,
      sessionState.keeper,
    );

    final participants = _localOrder;
    final keeperSlug = sessionState.keeper;
    final reorderableParticipants = participants
        .where((participant) => participant != keeperSlug)
        .toList();

    if (!visibleIdentities.contains(keeperSlug)) {
      return const Center(child: Text('No participants to reorder'));
    }

    final canSave = _rosterReady(
      recipients,
      sessionState.connected.map((participant) => participant.identity),
      sessionState.talkingOrder.where(visibleIdentities.contains),
      visibleIdentities,
      keeperSlug,
    );
    final viewportKind = ViewportResolver.getViewportKind(context);

    return PopScope(
      canPop: !_loading,
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              flex: 2,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SheetDragHandle(),
                  Flexible(
                    child: CustomScrollView(
                      shrinkWrap: true,
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 20,
                              end: 20,
                              bottom: 6,
                            ),
                            child: Text(
                              'Reorder Participants',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 20,
                              end: 20,
                              bottom: 20,
                            ),
                            child: Text(
                              'Drag to set participant order',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.black,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsetsDirectional.only(
                            start: 20,
                            end: 20,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _ParticipantReorderItem(
                              key: ValueKey(keeperSlug),
                              participantIdentity: keeperSlug,
                              participant: visibleParticipants.firstWhereOrNull(
                                (p) => p.identity == keeperSlug,
                              ),
                              index: 0,
                              isSpeakingNow:
                                  keeperSlug == sessionState.speakingNow,
                              isKeeper: true,
                              onTap: () {
                                switch (viewportKind) {
                                  case ViewportKind.mediumSmall:
                                  case ViewportKind.mediumPlus:
                                    setState(() {
                                      if (_selectedIdentity == keeperSlug) {
                                        _selectedIdentity = null;
                                      } else {
                                        _selectedIdentity = keeperSlug;
                                      }
                                    });

                                  default:
                                    showResponsiveModal<void>(
                                      context: sessionNavigatorContext(context),
                                      useRootNavigator: false,
                                      showDragHandle: true,
                                      bottomSheetBuilder: (context) => Row(
                                        children: [
                                          Expanded(
                                            child: _ParticipantInfo(
                                              participant: keeperSlug,
                                            ),
                                          ),
                                        ],
                                      ),
                                      largeScreenBuilder: (context) =>
                                          _ParticipantInfo(
                                            participant: keeperSlug,
                                          ),
                                    );
                                }
                              },
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsetsDirectional.only(
                            top: 8,
                            start: 20,
                            end: 20,
                          ),
                          sliver: SliverReorderableList(
                            itemCount: reorderableParticipants.length,
                            onReorderItem: (oldIndex, newIndex) {
                              final updatedOrder = reorderableParticipants
                                  .toList();
                              final item = updatedOrder.removeAt(oldIndex);
                              updatedOrder.insert(newIndex, item);

                              setState(() {
                                _localOrder = [keeperSlug, ...updatedOrder];
                              });
                            },
                            itemBuilder: (context, index) {
                              final participantIdentity =
                                  reorderableParticipants[index];

                              final participant = visibleParticipants
                                  .firstWhereOrNull(
                                    (p) => p.identity == participantIdentity,
                                  );

                              return _ParticipantReorderItem(
                                key: ValueKey(participantIdentity),
                                participantIdentity: participantIdentity,
                                participant: participant,
                                index: index,
                                isSpeakingNow:
                                    participantIdentity ==
                                    sessionState.speakingNow,
                                isKeeper: false,
                                onTap: () {
                                  switch (viewportKind) {
                                    case ViewportKind.mediumSmall:
                                    case ViewportKind.mediumPlus:
                                      setState(() {
                                        if (_selectedIdentity ==
                                            participantIdentity) {
                                          _selectedIdentity = null;
                                        } else {
                                          _selectedIdentity =
                                              participantIdentity;
                                        }
                                      });

                                    default:
                                      showResponsiveModal<void>(
                                        context: sessionNavigatorContext(
                                          context,
                                        ),
                                        useRootNavigator: false,
                                        showDragHandle: true,
                                        bottomSheetBuilder: (context) => Row(
                                          children: [
                                            Expanded(
                                              child: _ParticipantInfo(
                                                participant:
                                                    participantIdentity,
                                              ),
                                            ),
                                          ],
                                        ),
                                        largeScreenBuilder: (context) =>
                                            _ParticipantInfo(
                                              participant: participantIdentity,
                                            ),
                                      );
                                  }
                                },
                              );
                            },
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                              vertical: 20,
                              horizontal: 40,
                            ),
                            child: Row(
                              spacing: 16,
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    style: SessionButtonStyle.outlined(),
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                Expanded(
                                  child: ElevatedButton(
                                    style: SessionButtonStyle.filled(),
                                    onPressed: _loading || !canSave
                                        ? null
                                        : () async {
                                            setState(() => _loading = true);
                                            final session = ref.read(
                                              currentSessionProvider,
                                            );
                                            if (session == null) {
                                              setState(() => _loading = false);
                                              return;
                                            }
                                            final latestState = ref.read(
                                              currentSessionStateProvider,
                                            );
                                            if (latestState == null) {
                                              setState(() => _loading = false);
                                              return;
                                            }
                                            final admitted = ref.read(
                                              admittedSessionParticipantIdentitiesProvider,
                                            );
                                            final latestIdentities =
                                                _visibleIdentities(
                                                  visibleParticipants: ref.read(
                                                    sessionParticipantsProvider,
                                                  ),
                                                  connectedParticipants:
                                                      session
                                                          .transport
                                                          ?.participants ??
                                                      const [],
                                                  talkingOrder: latestState
                                                      .roomState
                                                      .talkingOrder,
                                                  admitted: admitted,
                                                );
                                            if (!_rosterReady(
                                              session
                                                  .admission
                                                  .serverDataRecipients,
                                              latestState
                                                  .participants
                                                  .participants
                                                  .map(
                                                    (participant) =>
                                                        participant.identity,
                                                  ),
                                              latestState.roomState.talkingOrder
                                                  .where(
                                                    latestIdentities.contains,
                                                  ),
                                              latestIdentities,
                                              latestState.roomState.keeper,
                                            )) {
                                              setState(() => _loading = false);
                                              return;
                                            }
                                            _syncOrder(
                                              latestIdentities,
                                              latestState
                                                  .roomState
                                                  .talkingOrder,
                                              latestState.roomState.keeper,
                                            );
                                            final wasSaved =
                                                await _updateParticipantOrder(
                                                  session,
                                                  List.of(_localOrder),
                                                );

                                            if (!mounted) {
                                              return;
                                            }

                                            setState(() => _loading = false);

                                            if (wasSaved && context.mounted) {
                                              Navigator.of(context).pop();
                                            }
                                          },
                                    child: _loading
                                        ? const LoadingIndicator(
                                            color: Colors.white,
                                            size: 24,
                                          )
                                        : const Text('Save'),
                                  ),
                                ),
                              ],
                            ),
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
              ),
            ),
            if (_selectedIdentity != null)
              Padding(
                padding: const EdgeInsetsDirectional.all(16.0),
                child: _ParticipantInfo(participant: _selectedIdentity!),
              ),
          ],
        ),
      ),
    );
  }

  Set<String> _visibleIdentities({
    required Iterable<ParticipantInfo> visibleParticipants,
    required Iterable<ParticipantInfo> connectedParticipants,
    required Iterable<String> talkingOrder,
    required Set<String> admitted,
  }) {
    final connected = {
      for (final participant in connectedParticipants)
        participant.identity: participant,
    };
    return {
      ...visibleParticipants.map((participant) => participant.identity),
      ...talkingOrder.where((identity) {
        if (!admitted.contains(identity)) return false;
        final participant = connected[identity];
        return participant == null || participant.hasSessionPermissions;
      }),
    };
  }

  bool _rosterReady(
    Set<String>? recipients,
    Iterable<String> connected,
    Iterable<String> talkingOrder,
    Set<String> visible,
    String keeper,
  ) {
    if (recipients == null) return false;
    final expected = {...connected, ...talkingOrder}
        .where(
          (identity) => identity == keeper || recipients.contains(identity),
        )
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
    if (_selectedIdentity != null && !visible.contains(_selectedIdentity)) {
      _selectedIdentity = null;
    }
  }

  Future<bool> _updateParticipantOrder(
    SessionController session,
    List<String> newOrder,
  ) async {
    try {
      await session.keeper.reorder(newOrder);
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
      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black),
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
                      color: Colors.black,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${user.circleCount.value ?? 0}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  const Text(
                    'Sessions joined',
                    style: TextStyle(color: Colors.black),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    DateFormat('MMM, yyyy').format(user.dateCreated),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  const Text(
                    'Member Since',
                    style: TextStyle(color: Colors.black),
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
    final theme = Theme.of(context);
    final user = ref.watch(userProfileProvider(participantIdentity));

    final foregroundColor = !isSpeakingNow
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onPrimary;

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: Material(
        type: MaterialType.card,
        color: !isSpeakingNow
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.primaryFixedDim,
        borderRadius: BorderRadius.circular(20),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          leading: SizedBox(
            width: 32,
            height: 32,
            child: AnimatedSwitcher(
              duration: kThemeChangeDuration,
              child: UserAvatar.slug(
                participantIdentity,
                borderRadius: BorderRadius.circular(20),
                borderWidth: 0,
                loading: const SizedBox.shrink(),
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
          ),
          title: user.when(
            data: (userData) => Text(
              userData.name.value ?? participantIdentity,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
            error: (error, stackTrace) => Text(
              participantIdentity,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
            loading: () => Text(
              participant?.name ?? participantIdentity,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
          trailing: isKeeper
              ? TotemIcon(TotemIcons.lock, size: 24, color: foregroundColor)
              : ReorderableDragStartListener(
                  index: index,
                  child: TotemIcon(
                    TotemIcons.dragHandle,
                    size: 24,
                    color: foregroundColor,
                  ),
                ),
          contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
          onTap: onTap,
        ),
      ),
    );
  }
}
