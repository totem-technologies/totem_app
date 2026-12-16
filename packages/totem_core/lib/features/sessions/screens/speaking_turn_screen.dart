// ignore_for_file: unused_element_parameter

import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/providers/session_cues_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/features/sessions/widgets/adaptive_call_layout.dart';
import 'package:totem_core/features/sessions/widgets/participant_card.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_prompts_modal.dart';
import 'package:totem_core/features/sessions/widgets/session_text.dart';
import 'package:totem_core/features/sessions/widgets/transition_card.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

class SpeakingTurnScreen extends ConsumerStatefulWidget {
  const SpeakingTurnScreen({required this.session, super.key});

  final SessionDetailSchema session;

  @override
  ConsumerState<SpeakingTurnScreen> createState() => _SpeakingTurnState();
}

class _SpeakingTurnState extends ConsumerState<SpeakingTurnScreen> {
  Future<bool> _onPassTotem({
    required String nextText,
    String? customPrompt,
    int? sessionPromptId,
    bool clearPrompt = false,
  }) async {
    final session = ref.read(currentSessionProvider);
    final isKeeper = ref.read(isCurrentUserKeeperProvider);
    final shouldPass =
        !isKeeper ||
        (!(customPrompt != null) ||
            (await showDialog<bool>(
                  context: sessionNavigatorContext(context),
                  useRootNavigator: false,
                  builder: (context) => ConfirmationDialog(
                    title: 'Pass Totem',
                    content:
                        'Are you sure you want to pass the totem? \n\nThe custom prompt is:\n"$customPrompt"',
                    type: ConfirmationDialogType.standard,
                    confirmButtonText: nextText,
                    onConfirm: () async {
                      Navigator.of(context).pop(true);
                    },
                  ),
                ) ??
                false));

    if (shouldPass) {
      if (session == null || !mounted) return false;
      final keeper = ref.read(
        sessionKeeperControllerProvider(session).notifier,
      );
      final cues = ref.read(sessionCuesServiceProvider);
      final feedback = ref.read(sessionActionFeedbackProvider.notifier);
      final turnBefore = feedback.turnSnapshot();
      try {
        if (clearPrompt) {
          await keeper.setPrompt(clearPrompt: true);
        }
        await keeper.passTotem(
          customPrompt: customPrompt,
          sessionPromptId: sessionPromptId,
        );
        cues.pulseActionCompletion();
        return true;
      } catch (error, stackTrace) {
        // Room state already shows an unconfirmed pass, so nothing failed.
        if (feedback.turnAppliedDespite(
          error,
          turnBefore,
          action: SessionAction.passTotem,
          localIdentity: ref
              .read(sessionRuntimeProvider(session))
              .transport
              ?.localIdentity,
        )) {
          await keeper.silenceIfNoLongerSpeaking();
          cues.pulseActionCompletion();
          return true;
        }
        feedback.report(SessionAction.passTotem, error, stackTrace: stackTrace);
        // The turn was handed off; only muting the microphone failed.
        final passed =
            SessionCommandFailure.from(error).kind ==
            SessionCommandFailureKind.partialSuccess;
        if (passed) cues.pulseActionCompletion();
        return passed;
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final turnState = ref.watch(turnStateProvider);
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    final nextUp = ref.watch(speakingNextParticipantProvider);
    final selfViewEnabled = ref.watch(
      selfViewSettingsProvider.select((s) => s.enabled),
    );
    final roundPrompt = ref.watch(currentSessionPromptProvider);
    final activePreparedPromptId = ref.watch(
      currentSessionStateProvider.select(
        (state) => state?.roomState.roundPromptId.value,
      ),
    );
    final isWaitingReceive = turnState == TurnState.passing;
    final preparedPrompt = isKeeper && !isWaitingReceive
        ? ref
              .watch(sessionPromptsControllerProvider(widget.session.slug))
              .prompts
              .where((prompt) => prompt.id == activePreparedPromptId)
              .firstOrNull
        : null;

    final body = ViewportResolver(
      builder: (context, viewportKind) {
        final participantGrid = _SpeakingTurnGrid(
          session: widget.session,
          viewportKind: viewportKind,
        );

        final nextText = 'Pass ${nextUp != null ? 'to ${nextUp.name}' : ''}'
            .trim();

        final normalPassCard = isWaitingReceive
            ? const WaitingReceiveTransitionCard()
            : PassTransitionCard(
                onActionPressed: () => _onPassTotem(nextText: nextText),
                actionText: nextText,
              );

        final passCard = () {
          if (isWaitingReceive) {
            return normalPassCard;
          } else if (isKeeper) {
            return PromptTransitionCard(
              initialPrompt: roundPrompt,
              initialSessionPromptId: preparedPrompt?.id,
              onManagePrompts: () => showSessionPromptsModal(
                context,
                sessionSlug: widget.session.slug,
              ),
              onActionPressed:
                  ({customPrompt, sessionPromptId, clearPrompt = false}) {
                    return _onPassTotem(
                      customPrompt: customPrompt,
                      sessionPromptId: sessionPromptId,
                      clearPrompt: clearPrompt,
                      nextText: nextText,
                    );
                  },
              actionText: nextText,
            );
          } else {
            return normalPassCard;
          }
        }();
        final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
        final restingBottom = switch (viewportKind) {
          ViewportKind.smallPortrait => 80,
          ViewportKind.smallLandscape => 180,
          ViewportKind.mediumSmall || ViewportKind.mediumPlus => 130,
        };

        // Calculate how far up we need to visually push the card.
        // If the keyboard is lower than the resting position, offset is 0 (it doesn't move).
        // If the keyboard is higher, push it up by the difference.
        final double yOffset = keyboardInset > 0
            ? -math.max(0.0, (keyboardInset + 16) - restingBottom)
            : 0.0;
        final promptText = roundPromptText(roundPrompt);

        switch (viewportKind) {
          case ViewportKind.smallPortrait:
            return Column(
              spacing: 20,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(40.0),
                    child: participantGrid,
                  ),
                ),
                // Prompt, pass pill and dock read as one cluster.
                Column(
                  spacing: 16,
                  children: [
                    ?promptText,
                    Transform.translate(
                      offset: Offset(0, yOffset),
                      child: passCard,
                    ),
                    const SessionActionBar(),
                  ],
                ),
              ],
            );
          case ViewportKind.smallLandscape:
            return Column(
              spacing: 16,
              children: [
                Expanded(
                  child: Row(
                    spacing: 16,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            vertical: 40.0,
                            horizontal: 12.0,
                          ),
                          child: participantGrid,
                        ),
                      ),
                      Flexible(
                        // A long prompt scrolls so the pass pill and dock
                        // stay on short landscape screens.
                        child: Column(
                          spacing: 16,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (promptText != null)
                              Flexible(
                                child: SingleChildScrollView(child: promptText),
                              ),
                            Transform.translate(
                              offset: Offset(0, yOffset),
                              child: passCard,
                            ),
                            const SessionActionBar(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          case ViewportKind.mediumSmall:
          case ViewportKind.mediumPlus:
            return Padding(
              padding: const EdgeInsetsDirectional.only(
                top: 40.0,
                bottom: 28,
                start: 60.0,
                end: 60.0,
              ),
              child: Column(
                spacing: 40,
                children: [
                  const SessionTitle(),
                  Expanded(child: Center(child: participantGrid)),
                  // Prompt, pass pill and dock read as one cluster.
                  Column(
                    spacing: 16,
                    children: [
                      ?promptText,
                      Transform.translate(
                        offset: Offset(0, yOffset),
                        child: passCard,
                      ),
                      const SessionActionBar(),
                    ],
                  ),
                ],
              ),
            );
        }
      },
    );

    return SafeArea(
      child: selfViewEnabled
          ? Stack(
              children: [
                Positioned.fill(child: body),
                const SelfView(),
              ],
            )
          : body,
    );
  }
}

/// The grid layout for the speaking turn screen.
///
/// When in a small screen, the grid is controlled.
///
/// When in a large screen, the grid is an adaptive layout.
class _SpeakingTurnGrid extends ConsumerWidget {
  const _SpeakingTurnGrid({
    required this.session,
    required this.viewportKind,
    this.maxPerLineCount = 10,
    this.gap = 6,
  });

  final SessionDetailSchema session;
  final int maxPerLineCount;
  final double gap;
  final ViewportKind viewportKind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(visibleSessionParticipantLayoutProvider);
    final sortedParticipants = participantsSorting(
      originalParticipants: layout.participants,
      talkingOrder: layout.talkingOrder,
      speakingNow: layout.speakingNow,
      nextSpeaker: layout.nextSpeaker,
      showSpeakingNow: false,
    );

    // debug:
    // sortedParticipants = [for (var i = 0; i < 13; i++) ...sortedParticipants];

    return ViewportResolver(
      builder: (context, viewportKind) {
        switch (viewportKind) {
          case ViewportKind.smallPortrait:
          case ViewportKind.smallLandscape:
            final itemCount = sortedParticipants.length;
            if (itemCount == 0) return const SizedBox.shrink();

            late final int crossAxisCount;
            switch (viewportKind) {
              case ViewportKind.smallPortrait:
                crossAxisCount = math
                    .sqrt(itemCount)
                    // Uses .round() to round to the nearest integer.
                    // This distributes the cards alongside the available space better
                    // than .ceil() when in portrait screens.
                    .round()
                    .clamp(1, maxPerLineCount);
              case ViewportKind.smallLandscape:
              case ViewportKind.mediumSmall:
              case ViewportKind.mediumPlus:
                if (itemCount <= 2) {
                  crossAxisCount = 2;
                } else if (itemCount <= 6) {
                  crossAxisCount = 3;
                } else if (itemCount <= 9) {
                  crossAxisCount = 4;
                } else {
                  crossAxisCount = math
                      .sqrt(itemCount)
                      // Uses .ceil() to round up to the nearest integer.
                      // This distributes the cards alongside the available space better
                      // than .round() when in landscape screens.
                      .ceil()
                      .clamp(3, maxPerLineCount);
                }
            }

            final rowCount = (itemCount / crossAxisCount).ceil();

            return Column(
              mainAxisSize: MainAxisSize.min,
              spacing: gap,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(rowCount, (rowIndex) {
                final startIndex = rowIndex * crossAxisCount;

                return Flexible(
                  child: Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(crossAxisCount, (colIndex) {
                      final itemIndex = startIndex + colIndex;
                      if (itemIndex < itemCount) {
                        final participant = sortedParticipants[itemIndex];
                        return Expanded(
                          child: ParticipantCard(
                            key: ValueKey(participant.sid),
                            participant: participant,
                          ),
                        );
                      } else {
                        return const Expanded(child: SizedBox.shrink());
                      }
                    }),
                  ),
                );
              }),
            );
          case ViewportKind.mediumSmall:
          case ViewportKind.mediumPlus:
            return AdaptiveCallLayout(
              participants: [
                for (final participant in sortedParticipants)
                  ParticipantCard(
                    key: ValueKey(participant.sid),
                    participant: participant,
                  ),
              ],
            );
        }
      },
    );
  }
}

/// A floating self-view that shows the current participant's video.
///
/// This only works inside a Stack widget.
@visibleForTesting
class SelfView extends ConsumerStatefulWidget {
  const SelfView({super.key});

  @override
  ConsumerState<SelfView> createState() => _SelfViewState();
}

class _SelfViewState extends ConsumerState<SelfView>
    with SingleTickerProviderStateMixin {
  Offset _visualOffset = Offset.zero;
  late final AnimationController _snapController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final _animation = CurvedAnimation(
    parent: _snapController,
    curve: Curves.easeOutCubic,
  );

  // Cache the layout size to use inside the drag callbacks
  Size _containerSize = Size.zero;

  static const double _cardWidth = 70;
  // Aspect ratio is 3/4, so height is 70 * (4 / 3) = 93.33
  static const double _cardHeight = _cardWidth * (4 / 3);
  static const double _padding = 16;

  @override
  void dispose() {
    _snapController.dispose();
    _animation.dispose();
    super.dispose();
  }

  // Helper to get the top-left or top-right snap position based on actual container bounds
  Offset get _targetPosition {
    final position = ref.read(selfViewSettingsProvider).position;
    final containerWidth = _containerSize.width;
    final left = position == SelfViewPosition.start
        ? _padding
        : containerWidth - _cardWidth - _padding;

    // Always snaps to the top padding
    return Offset(left, _padding);
  }

  void _onPanStart(DragStartDetails details) {
    _snapController.stop();
    setState(() {
      _visualOffset = _visualOffset * (1 - _animation.value);
      _snapController.value = 0;
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final size = _containerSize;
    final currentPos = _targetPosition + _visualOffset + details.delta;

    // Clamp dynamically to the exact parent container size
    final clampedX = currentPos.dx.clamp(
      _padding,
      math.max<double>(_padding, size.width - _cardWidth - _padding),
    );
    final clampedY = currentPos.dy.clamp(
      _padding,
      math.max<double>(_padding, size.height - _cardHeight - _padding),
    );

    setState(() {
      _visualOffset = Offset(clampedX, clampedY) - _targetPosition;
    });
  }

  void _onPanEnd(DragEndDetails details) {
    final containerWidth = _containerSize.width;
    final currentPos = _targetPosition + _visualOffset;

    final midpoint = containerWidth / 2;
    final newPosition = currentPos.dx + _cardWidth / 2 < midpoint
        ? SelfViewPosition.start
        : SelfViewPosition.end;

    final newTargetLeft = newPosition == SelfViewPosition.start
        ? _padding
        : containerWidth - _cardWidth - _padding;
    final newTargetPosition = Offset(newTargetLeft, _padding);

    final remainingOffset = currentPos - newTargetPosition;

    setState(() {
      _visualOffset = remainingOffset;
    });

    ref.read(selfViewSettingsProvider.notifier).setPosition(newPosition);

    _snapController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    // Watch position so the UI updates if it changes externally
    ref.watch(selfViewSettingsProvider.select((s) => s.position));
    final theme = Theme.of(context);

    final currentUserSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final participants = ref.watch(sessionParticipantsProvider);
    final participantKeys = ref.watch(sessionParticipantKeysProvider);
    final currentParticipant = participants.firstWhereOrNull(
      (p) => p.identity == currentUserSlug,
    );

    if (currentParticipant == null) return const SizedBox.shrink();

    final borderRadius = BorderRadius.circular(16);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _containerSize = Size(constraints.maxWidth, constraints.maxHeight);

          return AnimatedBuilder(
            animation: _animation,
            builder: (context, child) {
              final offset = _visualOffset * (1 - _animation.value);
              final target = _targetPosition;
              return Stack(
                children: [
                  Positioned(
                    top: target.dy + offset.dy,
                    left: target.dx + offset.dx,
                    child: child!,
                  ),
                ],
              );
            },
            child: Semantics(
              label: 'Your self view, draggable',
              excludeSemantics: true,
              child: SizedBox(
                width: _cardWidth,
                height: _cardHeight,
                child: GestureDetector(
                  onPanStart: _onPanStart,
                  onPanUpdate: _onPanUpdate,
                  onPanEnd: _onPanEnd,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      boxShadow: kElevationToShadow[6],
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        border: Border.all(width: 1.5, color: AppTheme.blue),
                      ),
                      position: DecorationPosition.foreground,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: borderRadius,
                              child: ParticipantVideo(
                                key: participantKeys.getKey(
                                  currentParticipant.sid,
                                ),
                                participant: currentParticipant,
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            top: 6,
                            start: 6,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              child: Text(
                                'You',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 8,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
