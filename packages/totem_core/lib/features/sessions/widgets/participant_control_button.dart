import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/media/room_media.dart';
import 'package:totem_core/features/sessions/media/room_media_providers.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/presentation/session_time_reminder.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';
import 'package:totem_core/features/sessions/widgets/participant_overlay_metrics.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

class ParticipantControlButton extends ConsumerStatefulWidget {
  const ParticipantControlButton({
    required this.participant,
    required this.menuVerticalOffset,
    required this.metrics,
    this.backgroundColor = Colors.black54,
    super.key,
  });

  final ParticipantInfo participant;

  /// Dy passed to [MenuAnchor.alignmentOffset].
  ///
  /// Positive opens the menu below the badge (grid tiles). Negative opens
  /// it above — used on the featured row, where a downward menu would cover
  /// the speaker name.
  final double menuVerticalOffset;

  final Color backgroundColor;

  /// Chrome sizes, resolved by the card from its own size.
  final ParticipantOverlayMetrics metrics;

  static const _menuTextStyle = TextStyle(
    color: Colors.white,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  @override
  ConsumerState<ParticipantControlButton> createState() =>
      _ParticipantControlButtonState();
}

class _ParticipantControlButtonState
    extends ConsumerState<ParticipantControlButton>
    with WidgetsBindingObserver {
  final _menuController = MenuController();
  bool _sendingReminder = false;
  bool _showTimeReminderItem = false;

  static final ButtonStyle _menuItemStyle = MenuItemButton.styleFrom(
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    disabledForegroundColor: Colors.white54,
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
    textStyle: ParticipantControlButton._menuTextStyle,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _menuController.close();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    _menuController.close();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final media = ref.watch(
      participantMediaProvider(widget.participant.identity),
    );
    final speakingNow = ref.watch(
      currentSessionStateProvider.select((state) => state?.speakingNow),
    );
    final turnStart = ref.watch(featuredTurnStartTimeProvider);
    final liveCanSendTimeReminder =
        speakingNow == widget.participant.identity && turnStart != null;
    final canSendTimeReminder = _menuController.isOpen
        ? _showTimeReminderItem
        : liveCanSendTimeReminder;

    return MenuAnchor(
      controller: _menuController,
      clipBehavior: Clip.hardEdge,
      alignmentOffset: Offset(0, widget.menuVerticalOffset),
      onOpen: () {
        _showTimeReminderItem = liveCanSendTimeReminder;
      },
      menuChildren: _buildMenuItems(
        context,
        media,
        canSendTimeReminder: canSendTimeReminder,
      ),
      animated: true,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          Colors.black.withValues(alpha: 0.8),
        ),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsetsDirectional.zero),
        minimumSize: const WidgetStatePropertyAll(Size(170, 0)),
      ),
      builder: (context, controller, child) {
        return GestureDetector(
          onTap: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              final speakingNow = ref
                  .read(currentSessionStateProvider)
                  ?.speakingNow;
              final turnStart = ref.read(featuredTurnStartTimeProvider);
              _showTimeReminderItem =
                  speakingNow == widget.participant.identity &&
                  turnStart != null;
              controller.open();
            }
          },
          child: child,
        );
      },
      child: Container(
        width: metrics.badgeSize,
        height: metrics.badgeSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.backgroundColor,
          boxShadow: kElevationToShadow[6],
        ),
        padding: EdgeInsetsDirectional.all(metrics.badgePadding),
        alignment: AlignmentDirectional.center,
        child: TotemIcon(
          TotemIcons.moreVertical,
          size: metrics.iconSize,
          color: Colors.white,
        ),
      ),
    );
  }

  List<Widget> _buildMenuItems(
    BuildContext context,
    ParticipantMediaState media, {
    required bool canSendTimeReminder,
  }) {
    return [
      if (canSendTimeReminder)
        MenuItemButton(
          style: _menuItemStyle,
          onPressed: _sendingReminder ? null : _onSendTimeReminder,
          leadingIcon: const TotemIcon(
            TotemIcons.clockCircle,
            size: 18,
            color: Colors.white,
          ),
          child: const Text(
            'Send time reminder',
            style: ParticipantControlButton._menuTextStyle,
          ),
        ),
      MenuItemButton(
        style: _menuItemStyle,
        onPressed: _onMessagePrivately,
        leadingIcon: const TotemIcon(
          TotemIcons.chat,
          size: 18,
          color: Colors.white,
        ),
        child: const Text(
          'Message privately',
          style: ParticipantControlButton._menuTextStyle,
        ),
      ),
      if (media.hasMicrophone)
        MenuItemButton(
          style: _menuItemStyle,
          onPressed: media.isMicrophoneOn
              ? () => _onMuteParticipant(context)
              : null,
          leadingIcon: const TotemIcon(
            TotemIcons.microphoneOff,
            size: 18,
            color: Colors.white,
          ),
          child: Text(
            media.isMicrophoneOn ? 'Mute' : 'Muted',
            style: ParticipantControlButton._menuTextStyle,
          ),
        ),
      if (media.hasCamera)
        MenuItemButton(
          style: _menuItemStyle,
          onPressed: media.isCameraOn
              ? () => _onDisableParticipantCamera(context)
              : null,
          leadingIcon: const TotemIcon(
            TotemIcons.cameraOff,
            size: 18,
            color: Colors.white,
          ),
          child: Text(
            media.isCameraOn ? 'Disable camera' : 'Camera Disabled',
            style: ParticipantControlButton._menuTextStyle,
          ),
        ),
      MenuItemButton(
        style: _menuItemStyle,
        onPressed: () => _onRemoveParticipant(context),
        leadingIcon: const TotemIcon(
          TotemIcons.x,
          size: 18,
          color: Colors.white,
        ),
        child: const Text(
          'Remove',
          style: ParticipantControlButton._menuTextStyle,
        ),
      ),
      MenuItemButton(
        style: _menuItemStyle,
        onPressed: () => _onBanParticipant(context),
        leadingIcon: const TotemIcon(
          TotemIcons.banned,
          size: 18,
          color: Colors.white,
        ),
        child: const Text(
          'Ban',
          style: ParticipantControlButton._menuTextStyle,
        ),
      ),
    ];
  }

  void _onMessagePrivately() {
    ref.read(sessionChatThreadTargetProvider.notifier).target =
        widget.participant.identity;
    ref.read(sessionPresentationProvider.notifier).openPanel(SessionPanel.chat);
  }

  Future<void> _onSendTimeReminder() async {
    if (_sendingReminder) return;
    final name = widget.participant.name;
    final identity = widget.participant.identity;
    final feedback = ref.read(sessionActionFeedbackProvider.notifier);
    final speakingNow = ref.read(currentSessionStateProvider)?.speakingNow;
    final turnStart = ref.read(featuredTurnStartTimeProvider);
    if (turnStart == null || speakingNow != identity) {
      feedback.reportInfo(
        title: '$name is no longer speaking',
        message: 'The time reminder was not sent.',
        subject: name,
      );
      return;
    }

    setState(() => _sendingReminder = true);
    late final ChatSendOutcome outcome;
    try {
      final session = ref.read(currentSessionProvider);
      if (session == null) {
        outcome = ChatSendOutcome.disconnected;
      } else {
        outcome = await session.messaging.send(
          sessionTimeReminderMessage(DateTime.now().difference(turnStart)),
          recipientIdentity: identity,
        );
      }
    } catch (error, stackTrace) {
      feedback.report(
        SessionAction.sendTimeReminder,
        error,
        subject: name,
        stackTrace: stackTrace,
      );
      return;
    } finally {
      if (mounted) setState(() => _sendingReminder = false);
    }

    switch (outcome) {
      case ChatSendOutcome.sent:
        feedback.reportSuccess(
          title: 'Time reminder sent to $name',
          message: 'Sent in your private chat.',
          subject: name,
        );
      case ChatSendOutcome.invalidRecipient:
        feedback.reportCopy(SessionAction.sendTimeReminder, (
          title: '$name is no longer in the session',
          message: 'The time reminder was not sent.',
        ), subject: name);
      case ChatSendOutcome.disconnected:
      case ChatSendOutcome.failed:
        feedback.reportCopy(
          SessionAction.sendTimeReminder,
          sessionActionErrorCopy(
            SessionAction.sendTimeReminder,
            const SessionCommandFailure(
              SessionCommandFailureKind.network,
              'chat send failed',
            ),
            subject: name,
          )!,
          subject: name,
        );
      case ChatSendOutcome.unauthorized:
      case ChatSendOutcome.invalidMessage:
        ErrorHandler.report(
          StateError('Unexpected time-reminder send: $outcome'),
          message: 'Session action failed: sendTimeReminder (${outcome.name})',
          incidentKey: 'session-action-sendTimeReminder',
        );
        feedback.reportCopy(
          SessionAction.sendTimeReminder,
          sessionActionErrorCopy(
            SessionAction.sendTimeReminder,
            const SessionCommandFailure(
              SessionCommandFailureKind.unexpected,
              'unexpected chat send',
            ),
            subject: name,
          )!,
          subject: name,
          kind: SessionCommandFailureKind.unexpected,
        );
    }
  }

  /// The banner is room-level, so the dialog can close either way.
  Future<void> _moderate(
    BuildContext dialogContext,
    WidgetRef dialogRef,
    SessionAction action,
    AsyncValueSetter<SessionKeeperController> command,
  ) async {
    final feedback = dialogRef.read(sessionActionFeedbackProvider.notifier);
    final session = dialogRef.read(currentSessionProvider);
    // The tile can unmount while the command runs, e.g. after a removal.
    final name = widget.participant.name;
    try {
      if (session != null) await command(session.keeper);
    } catch (error, stackTrace) {
      feedback.report(action, error, subject: name, stackTrace: stackTrace);
    } finally {
      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    }
  }

  Future<void> _onMuteParticipant(BuildContext context) async {
    await showDialog<void>(
      context: sessionNavigatorContext(context),
      useRootNavigator: false,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final user = ref.watch(
              userProfileProvider(widget.participant.identity),
            );
            return ConfirmationDialog(
              iconWidget: user
                  .whenData(
                    (user) => UserAvatar.fromUserSchema(user, radius: 40),
                  )
                  .value,
              // Moderation owns the backend deadline.
              actionTimeout: null,
              confirmButtonText: 'Mute',
              title: 'Mute ${widget.participant.name}',
              content: 'They can unmute themselves anytime.',
              onConfirm: () => _moderate(
                context,
                ref,
                SessionAction.muteParticipant,
                (keeper) => keeper.muteParticipant(widget.participant.identity),
              ),
              type: ConfirmationDialogType.standard,
            );
          },
        );
      },
    );
  }

  Future<void> _onDisableParticipantCamera(BuildContext context) async {
    await showDialog<void>(
      context: sessionNavigatorContext(context),
      useRootNavigator: false,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final user = ref.watch(
              userProfileProvider(widget.participant.identity),
            );
            return ConfirmationDialog(
              iconWidget: user
                  .whenData(
                    (user) => UserAvatar.fromUserSchema(user, radius: 40),
                  )
                  .value,
              // Moderation owns the backend deadline.
              actionTimeout: null,
              confirmButtonText: 'Disable Camera',
              title: "Disable ${widget.participant.name}'s camera?",
              content: 'They can enable their camera anytime.',
              onConfirm: () => _moderate(
                context,
                ref,
                SessionAction.disableParticipantCamera,
                (keeper) => keeper.disableParticipantCamera(
                  widget.participant.identity,
                ),
              ),
              type: ConfirmationDialogType.standard,
            );
          },
        );
      },
    );
  }

  Future<void> _onRemoveParticipant(BuildContext context) async {
    await showDialog<void>(
      context: sessionNavigatorContext(context),
      useRootNavigator: false,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final user = ref.watch(
              userProfileProvider(widget.participant.identity),
            );
            return ConfirmationDialog(
              // Moderation owns the backend deadline and reports committed versus
              // unknown outcomes; a second UI timeout would offer a false retry.
              actionTimeout: null,
              iconWidget: user
                  .whenData(
                    (user) => UserAvatar.fromUserSchema(user, radius: 40),
                  )
                  .value,
              confirmButtonText: 'Remove',
              content:
                  'Are you sure you want to remove '
                  '${widget.participant.name}?',
              onConfirm: () => _moderate(
                context,
                ref,
                SessionAction.removeParticipant,
                (keeper) =>
                    keeper.removeParticipant(widget.participant.identity),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _onBanParticipant(BuildContext context) async {
    await showDialog<void>(
      context: sessionNavigatorContext(context),
      useRootNavigator: false,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final user = ref.watch(
              userProfileProvider(widget.participant.identity),
            );
            return ConfirmationDialog(
              iconWidget: user
                  .whenData(
                    (user) => UserAvatar.fromUserSchema(user, radius: 40),
                  )
                  .value,
              // Moderation owns the backend deadline.
              actionTimeout: null,
              confirmButtonText: 'Ban',
              content:
                  'Are you sure you want to ban '
                  '${widget.participant.name}? They will not be able to rejoin the session.',
              onConfirm: () => _moderate(
                context,
                ref,
                SessionAction.banParticipant,
                (keeper) => keeper.banParticipant(widget.participant.identity),
              ),
            );
          },
        );
      },
    );
  }
}
