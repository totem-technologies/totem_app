import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:flutter/physics.dart';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';

import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';

import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

const _headerHorizontalPadding = 20.0;
const _recipientMenuRadius = 20.0;
const _chatPopupDecoration = BoxDecoration(
  color: AppTheme.white,
  borderRadius: BorderRadius.all(Radius.circular(_recipientMenuRadius)),
  boxShadow: [
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.12),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ],
);

/// Horizontal inset from the menu card edges.
const _recipientRowInset = 6.0;

/// Concentric with the menu card: card radius minus the edge inset.
const double _recipientRowRadius = _recipientMenuRadius - _recipientRowInset;
const _recipientRowHorizontalPadding = 12.0;
const _recipientRowVerticalPadding = 12.0;

/// Leading offset so row content (inset + padding) lines up with the header.
const double _recipientMenuLeading =
    _headerHorizontalPadding -
    (_recipientRowInset + _recipientRowHorizontalPadding);

const _messageChromeGap = 12.0;
const _messageEdgeFadeExtent = 16.0;

const _messageListPadding = EdgeInsetsDirectional.fromSTEB(
  20,
  _messageEdgeFadeExtent,
  20,
  _messageEdgeFadeExtent,
);

/// In-call chat panel used as a phone sheet, tablet dialog, or docked sidebar.
class SessionChatPanel extends ConsumerStatefulWidget {
  const SessionChatPanel({
    super.key,
    this.scrollController,
    this.embedded = false,
    this.showDragHandle = false,
  });

  final ScrollController? scrollController;

  /// True when the panel is the docked desktop sidebar (close toggles provider).
  final bool embedded;

  final bool showDragHandle;

  @override
  ConsumerState<SessionChatPanel> createState() => _SessionChatPanelState();
}

class _SessionChatPanelState extends ConsumerState<SessionChatPanel>
    with SingleTickerProviderStateMixin {
  static const _autoScrollThreshold = 80.0;

  ScrollController? _localController;
  ScrollController get scrollController =>
      widget.scrollController ?? (_localController ??= ScrollController());

  var _dropdownOpen = false;
  SessionChatMessage? _openMessageMenu;
  SessionChatMessage? _hoveredMessage;

  bool _openMenuFor(SessionChatMessage message) {
    if (_openMessageMenu == message) return true;
    if (_openMessageMenu != null) return false;
    setState(() => _openMessageMenu = message);
    return true;
  }

  void _closeMenuFor(SessionChatMessage message) {
    if (_openMessageMenu == message) setState(() => _openMessageMenu = null);
  }

  void _setMessageHovered(SessionChatMessage message, bool hovered) {
    if (hovered) {
      setState(() => _hoveredMessage = message);
    } else if (_hoveredMessage == message) {
      setState(() => _hoveredMessage = null);
    }
  }

  void _clearMessageActions(SessionChatMessage message) {
    if (_openMessageMenu != message && _hoveredMessage != message) return;
    // Slivers can unmount a message during layout, so clear the lock after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _closeMenuFor(message);
      _setMessageHovered(message, false);
    });
  }

  /// Critically damped spring so the recipient menu can be grabbed mid-flight.
  late final AnimationController _dropdownController;

  @override
  void initState() {
    super.initState();
    _dropdownController = AnimationController.unbounded(vsync: this);
    // Open on the most recent message; [ref.listen] only covers later arrivals.
    unawaited(_scrollToBottom());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _markVisibleThreadRead();
    });
  }

  @override
  void dispose() {
    _dropdownController.dispose();
    _localController?.dispose();
    super.dispose();
  }

  bool get _isNearBottom {
    if (!scrollController.hasClients) return false;
    final position = scrollController.position;
    if (!position.hasContentDimensions) return false;
    return position.maxScrollExtent - position.pixels <= _autoScrollThreshold;
  }

  Future<void> _scrollToBottom() async {
    Future<void> jumpToBottom() async {
      if (!scrollController.hasClients) return;
      final position = scrollController.position;
      if (!position.hasContentDimensions) return;
      scrollController.jumpTo(position.maxScrollExtent);
    }

    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    await jumpToBottom();
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    await jumpToBottom();
  }

  void _setDropdownOpen(bool open) {
    if (_dropdownOpen == open) return;
    setState(() => _dropdownOpen = open);

    // Damping 2√k gives a critically damped settle (~0.3s response).
    const spring = SpringDescription(mass: 1, stiffness: 400, damping: 40);
    final simulation = SpringSimulation(
      spring,
      _dropdownController.value,
      open ? 1 : 0,
      _dropdownController.velocity,
    );
    _dropdownController.animateWith(simulation);
  }

  String? _localIdentity() {
    final user = ref.read(authControllerProvider).user;
    return sessionChatLocalIdentity(
      roomIdentity: ref.read(localParticipantIdentityProvider),
      userSlug: user?.slug.value,
      userEmail: user?.email,
    );
  }

  void _markVisibleThreadRead() {
    ref
        .read(sessionChatUnreadThreadsProvider.notifier)
        .markRead(ref.read(sessionChatThreadTargetProvider));
  }

  void _closePanel() {
    _setDropdownOpen(false);
    if (widget.embedded || ref.read(currentSessionProvider) != null) {
      ref
          .read(sessionPresentationProvider.notifier)
          .closePanel(expectedPanel: SessionPanel.chat);
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    ref
      // Scroll on arrival rather than on a length change during build: a thread
      // switch no longer counts as an arrival, and two threads of equal length
      // no longer mask one.
      ..listen(sessionMessagesProvider, (previous, next) {
        if (next.isEmpty) return;
        final message = next.last;
        if (previous?.contains(message) ?? false) return;
        final belongs = message.belongsToThread(
          localIdentity: _localIdentity(),
          threadTarget: ref.read(sessionChatThreadTargetProvider),
        );
        if (belongs && _isNearBottom) unawaited(_scrollToBottom());
      })
      // A newly selected thread should open at its most recent message.
      ..listen(sessionChatThreadTargetProvider, (previous, next) {
        unawaited(_scrollToBottom());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _markVisibleThreadRead();
        });
      });

    final session = ref.watch(currentSessionProvider);
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    // Reevaluate the chat service's authorization on room lifecycle changes.
    ref.watch(roomStatusProvider);
    final threadTarget = ref.watch(sessionChatThreadTargetProvider);
    final participants = ref.watch(sessionParticipantsProvider);
    final user = ref.watch(authControllerProvider.select((auth) => auth.user));
    final roomIdentity = ref.watch(
      currentSessionStateProvider.select(
        (_) => session?.transport?.localIdentity,
      ),
    );
    final chat = session?.transport == null ? null : session?.chat;
    final localIdentity = sessionChatLocalIdentity(
      roomIdentity: roomIdentity,
      userSlug: user?.slug.value,
      userEmail: user?.email,
    );
    final keeperIdentity = sessionChatKeeperIdentity(
      roomKeeper: ref.watch(keeperIdentityProvider),
      spaceAuthor: ref.watch(
        currentSessionEventProvider.select(
          (session) => session?.space.author.slug.value,
        ),
      ),
    );

    final privatePeer = sessionChatTwoPersonPeer(
      participants,
      localIdentity,
      keeperIdentity,
    );

    final hasEveryoneHistory = ref.watch(
      sessionMessagesProvider.select(
        (messages) => messages.any((message) => message.isEveryoneThread),
      ),
    );
    final canViewEveryone = privatePeer == null || hasEveryoneHistory;
    final threadMessages = ref.watch(
      sessionThreadMessagesProvider((
        localIdentity: localIdentity,
        threadTarget: threadTarget,
      )),
    );
    final timeFormat = DateFormat.jm();

    final isPrivateThread = threadTarget != null;
    final canCompose = isKeeper || isPrivateThread;
    final autofocus = switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
      _ => true,
    };
    final keeperIsPresent =
        _participantFor(participants, keeperIdentity) != null;
    final recipientName = _participantFor(participants, threadTarget)?.name;
    final hintText = _pinnedHint(
      isKeeper: isKeeper,
      isPrivateThread: isPrivateThread,
      recipientName: recipientName,
    );

    Future<bool> send(String text) async {
      final messaging = ref.read(currentSessionProvider)?.messaging;
      if (messaging == null) return false;
      final accepted = await messaging.sendMessage(
        text,
        recipientIdentity: threadTarget,
      );
      if (accepted) unawaited(_scrollToBottom());
      return accepted;
    }

    Future<void> unsend(SessionChatMessage message) async {
      final chat = ref.read(currentSessionProvider)?.chat;
      if (chat == null) return;
      final outcome = await chat.unsend(message);
      if (!context.mounted ||
          outcome == ChatSendOutcome.sent ||
          !identical(ref.read(currentSessionProvider)?.chat, chat)) {
        return;
      }
      ErrorHandler.showErrorSnackBar(context, 'Couldn’t unsend the message.');
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Material(
        color: AppTheme.cream,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showDragHandle)
              const ColoredBox(
                color: AppTheme.surfaceCard,
                child: SheetDragHandle(),
              ),
            _SessionChatHeader(
              isKeeper: isKeeper,
              threadTarget: threadTarget,
              keeperIdentity: keeperIdentity,
              participants: participants,
              dropdownOpen: _dropdownOpen,
              onClose: _closePanel,
              onToggleDropdown: () => _setDropdownOpen(!_dropdownOpen),
            ),
            Expanded(
              child: Stack(
                // Let the popover shadow paint past the stack bounds.
                clipBehavior: Clip.none,
                children: [
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          20,
                          16,
                          20,
                          _messageChromeGap,
                        ),
                        child: _PinnedHintPill(text: hintText),
                      ),
                      Expanded(
                        child: _MessageScrollEdgeFade(
                          child: CustomScrollView(
                            controller: scrollController,
                            slivers: [
                              if (threadMessages.isEmpty)
                                const SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Padding(
                                    padding: _messageListPadding,
                                    child: IgnorePointer(
                                      child: Center(
                                        child: Text(
                                          'No messages yet',
                                          style: TextStyle(
                                            color: AppTheme.gray,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: _messageListPadding,
                                  sliver: SliverList.separated(
                                    itemCount: threadMessages.length,
                                    findItemIndexCallback: (key) {
                                      final index = threadMessages.indexOf(
                                        (key as ObjectKey).value!
                                            as SessionChatMessage,
                                      );
                                      return index < 0 ? null : index;
                                    },
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 14),
                                    itemBuilder: (context, index) {
                                      final message = threadMessages[index];
                                      final actionOwner =
                                          _openMessageMenu ?? _hoveredMessage;
                                      final timestamp = timeFormat.format(
                                        DateTime.fromMillisecondsSinceEpoch(
                                          message.timestamp,
                                        ).toLocal(),
                                      );
                                      MessageBubble bubble({
                                        Widget? action,
                                        bool actionOpen = false,
                                        VoidCallback? onLongPress,
                                      }) => MessageBubble(
                                        key: ObjectKey(message),
                                        text: message.message,
                                        timestamp: timestamp,
                                        isOwn: message.sender,
                                        action: action,
                                        actionOpen: actionOpen,
                                        actionSuppressed:
                                            actionOwner != null &&
                                            actionOwner != message,
                                        onActionHoverChanged: action == null
                                            ? null
                                            : (hovered) => _setMessageHovered(
                                                message,
                                                hovered,
                                              ),
                                        onLongPress: onLongPress,
                                      );
                                      if (chat?.canUnsend(message) != true) {
                                        return bubble();
                                      }
                                      return _MessageActions(
                                        key: ObjectKey(message),
                                        onOpen: () => _openMenuFor(message),
                                        onClose: () => _closeMenuFor(message),
                                        onRemoved: () =>
                                            _clearMessageActions(message),
                                        onUnsend: () =>
                                            unawaited(unsend(message)),
                                        builder: (action, openMenu, isOpen) =>
                                            bubble(
                                              action: action,
                                              actionOpen: isOpen,
                                              onLongPress: openMenu,
                                            ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_dropdownOpen)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _setDropdownOpen(false),
                        child: const ColoredBox(color: Colors.transparent),
                      ),
                    ),
                  _RecipientDropdownOverlay(
                    animation: _dropdownController,
                    interactive: _dropdownOpen,
                    isKeeper: isKeeper,
                    threadTarget: threadTarget,
                    keeperIdentity: keeperIdentity,
                    localIdentity: localIdentity,
                    participants: participants,
                    onSelectEveryone: !canViewEveryone
                        ? null
                        : () {
                            ref
                                    .read(
                                      sessionChatThreadTargetProvider.notifier,
                                    )
                                    .target =
                                null;
                            _setDropdownOpen(false);
                          },
                    onSelectParticipant: (identity) {
                      ref
                              .read(sessionChatThreadTargetProvider.notifier)
                              .target =
                          identity;
                      _setDropdownOpen(false);
                    },
                  ),
                ],
              ),
            ),
            if (!isKeeper &&
                canViewEveryone &&
                (isPrivateThread || keeperIsPresent))
              _ParticipantThreadChip(
                isPrivateThread: isPrivateThread,
                onMessageKeeper: () {
                  final keeper = keeperIdentity;
                  if (keeper == null || keeper.isEmpty) return;
                  _setDropdownOpen(false);
                  ref.read(sessionChatThreadTargetProvider.notifier).target =
                      keeper;
                },
                onViewEveryone: () {
                  _setDropdownOpen(false);
                  ref.read(sessionChatThreadTargetProvider.notifier).target =
                      null;
                },
              ),
            if (canCompose)
              MessageInputBar(
                // A fresh State per thread, so a private draft can
                // never be sent to Everyone after a thread switch.
                key: ValueKey(threadTarget),
                hintText: _composerHint(
                  isPrivateThread: isPrivateThread,
                  threadTarget: threadTarget,
                  participants: participants,
                  keeperIdentity: keeperIdentity,
                ),
                autofocus: autofocus,
                onSend: send,
              ),
          ],
        ),
      ),
    );
  }
}

ParticipantInfo? _participantFor(
  List<ParticipantInfo> participants,
  String? identity,
) {
  return participants.cast<ParticipantInfo?>().firstWhere(
    (participant) => participant?.identity == identity,
    orElse: () => null,
  );
}

String _pinnedHint({
  required bool isKeeper,
  required bool isPrivateThread,
  required String? recipientName,
}) {
  if (isPrivateThread) {
    if (!isKeeper) return 'Private messages — only the Keeper can see them';
    final name = recipientName;
    return 'Private messages with ${name != null && name.isNotEmpty ? name : 'this participant'}';
  }
  if (isKeeper) {
    return 'Messages to Everyone — only you can post';
  }
  return 'Messages to Everyone — only the Keeper can post';
}

String _composerHint({
  required bool isPrivateThread,
  required String? threadTarget,
  required List<ParticipantInfo> participants,
  required String? keeperIdentity,
}) {
  if (!isPrivateThread) {
    return 'Message Everyone';
  }
  if (threadTarget == keeperIdentity) {
    return 'Message Keeper privately';
  }
  final match = _participantFor(participants, threadTarget);
  final name = match?.name;
  if (name != null && name.isNotEmpty) {
    return 'Message $name privately';
  }
  return 'Type a message...';
}

class _MessageActions extends StatefulWidget {
  const _MessageActions({
    required this.onUnsend,
    required this.onOpen,
    required this.onClose,
    required this.onRemoved,
    required this.builder,
    super.key,
  });

  final VoidCallback onUnsend;
  final ValueGetter<bool> onOpen;
  final VoidCallback onClose;
  final VoidCallback onRemoved;
  final Widget Function(Widget action, VoidCallback openMenu, bool isOpen)
  builder;

  @override
  State<_MessageActions> createState() => _MessageActionsState();
}

class _MessageActionsState extends State<_MessageActions> {
  final _portal = OverlayPortalController();
  final _triggerFocus = FocusNode();
  final _optionFocus = FocusNode();

  @override
  void dispose() {
    widget.onRemoved();
    _optionFocus.dispose();
    _triggerFocus.dispose();
    super.dispose();
  }

  void _show() {
    if (widget.onOpen()) setState(_portal.show);
  }

  void _dismiss({bool restoreFocus = false}) {
    if (!_portal.isShowing) return;
    setState(_portal.hide);
    widget.onClose();
    if (restoreFocus) _triggerFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final trigger = TextFieldTapRegion(
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        overlayChildBuilder: (context, info) {
          final anchor = MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          );
          return CustomSingleChildLayout(
            delegate: _MessagePopupPosition(
              anchor: anchor,
              bottomInset: MediaQuery.viewInsetsOf(context).bottom,
              rtl: Directionality.of(context) == TextDirection.rtl,
            ),
            child: TapRegion(
              groupId: _portal,
              onTapOutside: (_) => _dismiss(),
              child: TextFieldTapRegion(
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () =>
                        _dismiss(restoreFocus: true),
                  },
                  child: DecoratedBox(
                    decoration: _chatPopupDecoration,
                    child: Material(
                      color: AppTheme.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: _chatPopupDecoration.borderRadius!,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(_recipientRowInset),
                        child: TextButton(
                          focusNode: _optionFocus,
                          onPressed: () {
                            _dismiss();
                            widget.onUnsend();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.errorColor,
                            padding: const EdgeInsets.symmetric(
                              horizontal: _recipientRowHorizontalPadding,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                _recipientRowRadius,
                              ),
                            ),
                          ),
                          child: const Text(
                            'Unsend',
                            style: TextStyle(decoration: TextDecoration.none),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: TapRegion(
          groupId: _portal,
          child: IconButton(
            key: const ValueKey('session-message-more'),
            focusNode: _triggerFocus,

            visualDensity: VisualDensity.compact,
            onPressed: () {
              if (_portal.isShowing) {
                _dismiss();
                return;
              }
              _show();
              if (_portal.isShowing && _triggerFocus.hasFocus) {
                _optionFocus.requestFocus();
              }
            },
            color: AppTheme.slate,
            icon: Semantics(
              label: 'More message actions',
              child: const RotatedBox(
                quarterTurns: 1,
                child: TotemIcon(TotemIcons.more, size: 14),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.builder(trigger, _show, _portal.isShowing);
  }
}

class _MessagePopupPosition extends SingleChildLayoutDelegate {
  _MessagePopupPosition({
    required this.anchor,
    required this.bottomInset,
    required this.rtl,
  });

  final Rect anchor;
  final double bottomInset;
  final bool rtl;
  static const _margin = 8.0;
  static const _gap = 4.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(0, constraints.maxWidth - 2 * _margin),
        maxHeight: math.max(
          0,
          constraints.maxHeight - bottomInset - 2 * _margin,
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(_margin, size.width - childSize.width - _margin);
    final maxY = math.max(
      _margin,
      size.height - bottomInset - childSize.height - _margin,
    );
    final below = anchor.bottom + _gap;
    final y = below <= maxY ? below : anchor.top - _gap - childSize.height;
    final x = rtl ? anchor.right - childSize.width : anchor.left;
    return Offset(x.clamp(_margin, maxX), y.clamp(_margin, maxY));
  }

  @override
  bool shouldRelayout(_MessagePopupPosition oldDelegate) =>
      anchor != oldDelegate.anchor ||
      bottomInset != oldDelegate.bottomInset ||
      rtl != oldDelegate.rtl;
}

class _SessionChatHeader extends StatelessWidget {
  const _SessionChatHeader({
    required this.isKeeper,
    required this.threadTarget,
    required this.keeperIdentity,
    required this.participants,
    required this.dropdownOpen,
    required this.onClose,
    required this.onToggleDropdown,
  });

  final bool isKeeper;
  final String? threadTarget;
  final String? keeperIdentity;
  final List<ParticipantInfo> participants;
  final bool dropdownOpen;
  final VoidCallback onClose;
  final VoidCallback onToggleDropdown;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceCard,
        border: Border(bottom: BorderSide(color: AppTheme.divider)),
      ),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: _headerHorizontalPadding,
      ),
      child: Row(
        spacing: 12.0,
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: InkWell(
                onTap: onToggleDropdown,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      _HeaderAvatar(threadTarget: threadTarget),
                      const SizedBox(width: 12),
                      Flexible(
                        child: _HeaderTitle(
                          threadTarget: threadTarget,
                          keeperIdentity: keeperIdentity,
                          isKeeper: isKeeper,
                          participants: participants,
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      AnimatedRotation(
                        turns: dropdownOpen ? 0.5 : 0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: const TotemIcon(
                          TotemIcons.chevronDown,
                          size: 12,
                          color: AppTheme.gray,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 44, child: VerticalDivider(width: 1)),
          Semantics(
            button: true,
            label: 'Close chat',
            child: IconButton(
              onPressed: onClose,
              mouseCursor: SystemMouseCursors.click,
              padding: EdgeInsetsDirectional.zero,
              constraints: const BoxConstraints.tightFor(
                width: 32.0,
                height: 32.0,
              ),
              icon: const TotemIcon(
                TotemIcons.close,
                size: 18,
                color: AppTheme.textHeading,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderAvatar extends StatelessWidget {
  const _HeaderAvatar({required this.threadTarget});

  final String? threadTarget;

  @override
  Widget build(BuildContext context) {
    if (threadTarget == null) {
      return const _EveryoneAvatar();
    }
    return _ParticipantAvatar(identity: threadTarget!);
  }
}

class _EveryoneAvatar extends StatelessWidget {
  const _EveryoneAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: const BoxDecoration(
        color: AppTheme.mauve,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const TotemIcon(TotemIcons.chat, size: 18, color: AppTheme.white),
    );
  }
}

class _ParticipantAvatar extends ConsumerWidget {
  const _ParticipantAvatar({required this.identity});

  final String identity;
  static const double radius = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return UserAvatar.slug(identity, radius: radius, borderWidth: 0);
  }
}

class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({
    required this.threadTarget,
    required this.keeperIdentity,
    required this.isKeeper,
    required this.participants,
  });

  final String? threadTarget;
  final String? keeperIdentity;
  final bool isKeeper;
  final List<ParticipantInfo> participants;

  @override
  Widget build(BuildContext context) {
    if (threadTarget == null) {
      return const Text(
        'Everyone',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppTheme.textHeading,
          fontSize: 17,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    final match = _participantFor(participants, threadTarget);
    final name = (match?.name != null && match!.name.isNotEmpty)
        ? match.name
        : threadTarget!;
    final showKeeperSubtitle = !isKeeper && threadTarget == keeperIdentity;

    if (!showKeeperSubtitle) {
      return Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppTheme.textHeading,
          fontSize: 17,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppTheme.textHeading,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Text(
          'Keeper',
          style: TextStyle(
            color: AppTheme.gray,
            fontSize: 12,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

enum _MessageFadeEdge {
  top(Key('session-chat-message-edge-fade-top')),
  bottom(Key('session-chat-message-edge-fade-bottom'));

  const _MessageFadeEdge(this.bandKey);

  final Key bandKey;
}

class _MessageScrollEdgeFade extends StatelessWidget {
  const _MessageScrollEdgeFade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        const _MessageEdgeFadeBand(edge: _MessageFadeEdge.top),
        const _MessageEdgeFadeBand(edge: _MessageFadeEdge.bottom),
      ],
    );
  }
}

class _MessageEdgeFadeBand extends StatelessWidget {
  const _MessageEdgeFadeBand({required this.edge});

  final _MessageFadeEdge edge;

  @override
  Widget build(BuildContext context) {
    final fromTop = edge == _MessageFadeEdge.top;
    const cream = AppTheme.cream;

    return PositionedDirectional(
      key: edge.bandKey,
      top: fromTop ? 0 : null,
      bottom: fromTop ? null : 0,
      start: 0,
      end: 0,
      height: _messageEdgeFadeExtent,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
              end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [
                cream,
                cream.withValues(alpha: 0.55),
                cream.withValues(alpha: 0),
              ],
              stops: const [0, 0.4, 1],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinnedHintPill extends StatelessWidget {
  const _PinnedHintPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: AppTheme.messageDaySeparatorBg,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.gray,
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _ParticipantThreadChip extends StatelessWidget {
  const _ParticipantThreadChip({
    required this.isPrivateThread,
    required this.onMessageKeeper,
    required this.onViewEveryone,
  });

  final bool isPrivateThread;
  final VoidCallback onMessageKeeper;
  final VoidCallback onViewEveryone;

  @override
  Widget build(BuildContext context) {
    final label = isPrivateThread
        ? 'View Everyone messages'
        : 'Message Keeper privately';
    const radius = 33.0;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          20,
          _messageChromeGap,
          math.max(20, MediaQuery.paddingOf(context).right),
          10,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.25),
                offset: Offset(2, 2),
                blurRadius: 2,
              ),
            ],
          ),
          child: Material(
            color: AppTheme.mauve,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              onTap: isPrivateThread ? onViewEveryone : onMessageKeeper,
              borderRadius: BorderRadius.circular(radius),
              splashColor: AppTheme.white.withValues(alpha: 0.22),
              highlightColor: AppTheme.white.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 15,
                  vertical: 10,
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppTheme.white,
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecipientDropdownOverlay extends StatelessWidget {
  const _RecipientDropdownOverlay({
    required this.animation,
    required this.interactive,
    required this.isKeeper,
    required this.threadTarget,
    required this.keeperIdentity,
    required this.localIdentity,
    required this.participants,
    required this.onSelectEveryone,
    required this.onSelectParticipant,
  });

  final Animation<double> animation;
  final bool interactive;
  final bool isKeeper;
  final String? threadTarget;
  final String? keeperIdentity;
  final String? localIdentity;
  final List<ParticipantInfo> participants;
  final VoidCallback? onSelectEveryone;
  final ValueChanged<String> onSelectParticipant;

  @override
  Widget build(BuildContext context) {
    final rows = <ParticipantInfo>[];
    if (isKeeper) {
      for (final participant in participants) {
        if (participant.identity == localIdentity) continue;
        rows.add(participant);
      }
    } else if (keeperIdentity != null) {
      final keeper = _participantFor(participants, keeperIdentity);
      if (keeper != null) {
        rows.add(keeper);
      }
    }

    final count = participants.length;
    final countLabel = '$count ${count == 1 ? 'participant' : 'participants'}';
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final maxMenuHeight = math.max(
      0.0,
      // height * recipient menu max height factor
      availableHeight * 0.6,
    );

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        if (t <= 0) {
          return const SizedBox.shrink();
        }
        return PositionedDirectional(
          top: 10,
          start: _recipientMenuLeading,
          end: _headerHorizontalPadding,
          child: IgnorePointer(
            ignoring: !interactive || t < 0.5,
            child: Opacity(
              opacity: t,
              child: Transform.scale(
                alignment: Alignment.topCenter,
                scale: 0.96 + (0.04 * t),
                child: child,
              ),
            ),
          ),
        );
      },
      child: DecoratedBox(
        decoration: _chatPopupDecoration,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_recipientMenuRadius),
          child: Material(
            color: AppTheme.white,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxMenuHeight),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: rows.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _RecipientRow(
                      selected: threadTarget == null,
                      title: 'Everyone',
                      subtitle: onSelectEveryone == null
                          ? 'Available when more participants join'
                          : isKeeper
                          ? '$countLabel · messages to everyone'
                          : '$countLabel · messages from the Keeper',
                      leading: const _EveryoneAvatar(),
                      onTap: onSelectEveryone,
                    );
                  }

                  final participant = rows[index - 1];
                  return _RecipientRow(
                    selected: threadTarget == participant.identity,
                    title: participant.name.isNotEmpty
                        ? participant.name
                        : participant.identity,
                    subtitle: isKeeper
                        ? 'Private messages'
                        : 'Private messages with the Keeper',
                    leading: _ParticipantAvatar(identity: participant.identity),
                    onTap: () => onSelectParticipant(participant.identity),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecipientRow extends StatelessWidget {
  const _RecipientRow({
    required this.selected,
    required this.title,
    required this.leading,
    required this.onTap,
    this.subtitle,
  });

  final bool selected;
  final String title;
  final String? subtitle;
  final Widget leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Inset the selection from the menu card so it reads against white siblings.
    final fill = selected ? AppTheme.messagePurpleLight : AppTheme.white;
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(_recipientRowRadius)),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onTap != null,
      inMutuallyExclusiveGroup: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _recipientRowInset,
          vertical: 2,
        ),
        child: Material(
          color: fill,
          shape: shape,
          child: Opacity(
            opacity: onTap == null ? 0.5 : 1,
            child: InkWell(
              onTap: onTap,
              customBorder: shape,
              splashColor: AppTheme.mauve.withValues(alpha: 0.16),
              highlightColor: AppTheme.mauve.withValues(alpha: 0.10),
              hoverColor: AppTheme.mauve.withValues(alpha: 0.06),
              focusColor: AppTheme.mauve.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: _recipientRowHorizontalPadding,
                  vertical: _recipientRowVerticalPadding,
                ),
                child: Row(
                  children: [
                    leading,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: AppTheme.slate,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: const TextStyle(
                                color: AppTheme.gray,
                                fontSize: 11,
                                height: 1.3,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (selected)
                      const TotemIcon(
                        TotemIcons.checkmark,
                        size: 16,
                        color: AppTheme.mauve,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
