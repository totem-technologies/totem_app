import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter/scheduler.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';

import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/providers/recipients_provider.dart';

import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';

import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

const _messageEdgeFadeExtent = 16.0;

const _messageListPadding = EdgeInsetsDirectional.fromSTEB(
  sessionPanelHorizontalPadding,
  _messageEdgeFadeExtent,
  sessionPanelHorizontalPadding,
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

class _SessionChatPanelState extends ConsumerState<SessionChatPanel> {
  ScrollController? _localController;
  ScrollController get scrollController =>
      widget.scrollController ?? (_localController ??= ScrollController());

  String? _visibleDirectConversationId;
  SessionChatMessage? _openMessageMenu;
  SessionChatMessage? _hoveredMessage;
  late final MessageSync _messageSync;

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _closeMenuFor(message);
      _setMessageHovered(message, false);
    });
  }

  @override
  void initState() {
    super.initState();
    _messageSync = ref.read(messageSyncProvider.notifier);
    ref.listenManual(
      sessionPresentationProvider.select((state) => state.directChatRequest),
      (previous, next) => _reportDirectVisibility(),
      fireImmediately: true,
    );
    ref.listenManual(
      authControllerProvider.select((auth) => auth.user?.slug.value),
      (previousAccount, accountSlug) {
        if (accountSlug == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              ref.read(authControllerProvider).user?.slug.value ==
                  accountSlug) {
            ref.read(inboxUnreadProvider(accountSlug).notifier).refresh();
          }
        });
      },
      fireImmediately: true,
    );
    unawaited(_scrollToBottom());
  }

  @override
  void dispose() {
    final conversationId = _visibleDirectConversationId;
    _visibleDirectConversationId = null;
    if (conversationId != null) {
      _messageSync.clearVisibleConversation(conversationId);
    }
    _localController?.dispose();
    super.dispose();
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

  void _reportDirectVisibility() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !ref.read(sessionPresentationProvider).directChatMode ||
          !ref.read(sessionChatSelectedProvider)) {
        return;
      }
      _showDirectConversation(
        ref.read(sessionDirectChatProvider).conversationId,
      );
    });
  }

  void _showDirectConversation(String? conversationId) {
    final previous = _visibleDirectConversationId;
    if (previous != null && previous != conversationId) {
      _messageSync.clearVisibleConversation(previous);
    }
    _visibleDirectConversationId = conversationId;
    _messageSync.setVisibleConversation(conversationId);
  }

  void _clearVisibleDirectConversation() {
    final conversationId = _visibleDirectConversationId;
    _visibleDirectConversationId = null;
    if (conversationId != null) {
      _messageSync.clearVisibleConversation(conversationId);
    }
  }

  Future<void> _unsend(SessionChatMessage message) async {
    final chat = ref.read(currentSessionProvider)?.chat;
    if (chat == null || !chat.canUnsend(message)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsend message?'),
        content: const Text('This message will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unsend'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final outcome = await chat.unsend(message);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          outcome == ChatSendOutcome.sent
              ? 'Message unsent.'
              : 'Could not unsend message. Please try again.',
        ),
      ),
    );
  }

  void _setDirectChatMode(bool direct) {
    ref.read(sessionPresentationProvider.notifier).setDirectChatMode(direct);
  }

  void _selectEveryone() {
    if (ref.read(connectionStateProvider) != RoomConnectionState.connected) {
      return;
    }
    _setDirectChatMode(false);
    _clearVisibleDirectConversation();
  }

  void _openDirectInbox() {
    final directMode = ref.read(sessionPresentationProvider).directChatMode;
    if (directMode) {
      ref.read(sessionDirectChatProvider.notifier).clearConversation();
    }
    _setDirectChatMode(true);
    _showDirectConversation(
      directMode ? null : ref.read(sessionDirectChatProvider).conversationId,
    );
  }

  void _selectDirectConversation(String conversationId) {
    ref
        .read(sessionDirectChatProvider.notifier)
        .selectConversation(conversationId);
    _setDirectChatMode(true);
    _showDirectConversation(conversationId);
  }

  Future<void> _openDirectConversation(String recipientSlug) async {
    if (recipientSlug.isEmpty) return;
    final accountSlug = ref.read(authControllerProvider).user?.slug.value;
    if (accountSlug == null) return;
    try {
      final conversation = await ref
          .read(sessionDirectChatProvider.notifier)
          .openConversation(recipientSlug);
      if (!mounted ||
          ref.read(authControllerProvider).user?.slug.value != accountSlug) {
        return;
      }
      _setDirectChatMode(true);
      _showDirectConversation(conversation.id);
    } catch (_) {
      if (mounted) {
        ErrorHandler.showErrorSnackBar(context, 'Could not open conversation.');
      }
    }
  }

  void _closePanel() {
    _clearVisibleDirectConversation();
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
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final messages = ref.watch(sessionMessagesProvider);
    final directPanel = ref.watch(sessionDirectChatProvider);
    final inbox = accountSlug == null
        ? const InboxState()
        : ref.watch(inboxUnreadProvider(accountSlug));
    final keeperSlug = ref.watch(
      currentSessionEventProvider.select(
        (session) => session?.space.author.slug.value,
      ),
    );
    final canSelectEveryone =
        ref.watch(connectionStateProvider) == RoomConnectionState.connected;
    ref.listen(
      sessionDirectChatProvider.select((state) => state.conversationId),
      (previous, next) {
        if (ref.read(sessionPresentationProvider).directChatMode &&
            ref.read(sessionChatSelectedProvider)) {
          _showDirectConversation(next);
        }
      },
    );
    ref.listen(sessionChatSelectedProvider, (previous, isOpen) {
      if (!isOpen) _clearVisibleDirectConversation();
    });

    ref.listen(
      sessionPresentationProvider.select((state) => state.directChatMode),
      (previous, isDirect) {
        if (!isDirect) _clearVisibleDirectConversation();
      },
    );
    final directMode = ref.watch(
      sessionPresentationProvider.select((state) => state.directChatMode),
    );
    final chat = ref.watch(currentSessionProvider)?.chat;
    final selectedConversationId = directPanel.conversationId;
    ConversationSummarySchema? selectedConversation;
    if (directMode && selectedConversationId != null) {
      for (final item in inbox.items) {
        if (item.id == selectedConversationId) {
          selectedConversation = item;
          break;
        }
      }
      selectedConversation ??= ref
          .watch(messageConversationProvider(selectedConversationId))
          .when(
            data: (item) => item,
            error: (_, _) => null,
            loading: () => null,
          );
    }

    Future<bool> send(String text) async {
      if (chat == null) return false;
      final sent = await chat.send(text) == ChatSendOutcome.sent;
      if (sent) unawaited(_scrollToBottom());
      return sent;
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
              directMode: directMode,
              isKeeper: isKeeper,
              keeperSlug: keeperSlug,
              canSelectEveryone: canSelectEveryone,
              selectedConversation: selectedConversation,
              conversations: inbox.items,
              onSelectEveryone: _selectEveryone,
              onSelectConversation: _selectDirectConversation,
              onOpenDirectInbox: _openDirectInbox,
              onClose: _closePanel,
            ),
            Expanded(
              child: directMode
                  ? _SessionDirectPanel(
                      conversationId: directPanel.conversationId,
                      opening: directPanel.openingConversation,
                      key: ValueKey(accountSlug),
                      onOpenRecipient: _openDirectConversation,
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            sessionPanelHorizontalPadding,
                            16,
                            sessionPanelHorizontalPadding,
                            12,
                          ),
                          child: _PinnedHintPill(
                            text: isKeeper
                                ? 'Messages to Everyone — only you can post'
                                : 'Messages to Everyone — only the Keeper can post',
                          ),
                        ),
                        Expanded(
                          child: _MessageScrollEdgeFade(
                            child: messages.isEmpty
                                ? const Center(
                                    child: SessionPanelMessage(
                                      'No messages yet',
                                    ),
                                  )
                                : ListView.separated(
                                    controller: scrollController,
                                    padding: _messageListPadding,
                                    itemCount: messages.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 14),
                                    itemBuilder: (context, index) {
                                      final message = messages[index];
                                      final canUnsend =
                                          message.sender &&
                                          chat?.canUnsend(message) == true;
                                      final actionOwner =
                                          _openMessageMenu ?? _hoveredMessage;
                                      MessageBubble bubble({
                                        Widget? action,
                                        bool actionOpen = false,
                                        VoidCallback? openMenu,
                                      }) => MessageBubble(
                                        text: message.message,
                                        timestamp: DateFormat.jm().format(
                                          DateTime.fromMillisecondsSinceEpoch(
                                            message.timestamp,
                                          ).toLocal(),
                                        ),
                                        isOwn: message.sender,
                                        action: action,
                                        actionOpen: actionOpen,
                                        actionSuppressed:
                                            actionOwner != null &&
                                            actionOwner != message,
                                        onActionHoverChanged: canUnsend
                                            ? (hovered) => _setMessageHovered(
                                                message,
                                                hovered,
                                              )
                                            : null,
                                        onLongPress: openMenu,
                                      );
                                      if (!canUnsend) return bubble();
                                      return _SessionMessageActions(
                                        key: ObjectKey(message),
                                        onOpen: () => _openMenuFor(message),
                                        onClose: () => _closeMenuFor(message),
                                        onRemoved: () =>
                                            _clearMessageActions(message),
                                        onUnsend: () =>
                                            unawaited(_unsend(message)),
                                        builder: (action, openMenu, isOpen) =>
                                            GestureDetector(
                                              onSecondaryTap: openMenu,
                                              child: bubble(
                                                action: action,
                                                actionOpen: isOpen,
                                                openMenu: openMenu,
                                              ),
                                            ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                      ],
                    ),
            ),
            if (directMode && canSelectEveryone)
              _SessionThreadSwitchChip(
                label: 'View Everyone messages',
                onTap: _selectEveryone,
              )
            else if (!isKeeper && keeperSlug != null)
              _SessionThreadSwitchChip(
                label: 'Message Keeper privately',
                onTap: () => unawaited(_openDirectConversation(keeperSlug)),
              ),
            if (!directMode && isKeeper)
              MessageInputBar(
                autofocus:
                    defaultTargetPlatform != TargetPlatform.android &&
                    defaultTargetPlatform != TargetPlatform.iOS &&
                    defaultTargetPlatform != TargetPlatform.fuchsia,
                maxLength: 2000,
                onSend: send,
              ),
          ],
        ),
      ),
    );
  }
}

class _SessionMessageActions extends StatefulWidget {
  const _SessionMessageActions({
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
  State<_SessionMessageActions> createState() => _SessionMessageActionsState();
}

class _SessionMessageActionsState extends State<_SessionMessageActions> {
  final _controller = MenuController();

  @override
  void dispose() {
    widget.onRemoved();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppTheme.white),
        elevation: WidgetStatePropertyAll(8),
        padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
        ),
      ),
      menuChildren: [
        MenuItemButton(
          style: MenuItemButton.styleFrom(
            foregroundColor: AppTheme.errorColor,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          onPressed: widget.onUnsend,
          child: const Text('Unsend'),
        ),
      ],
      onClose: widget.onClose,
      builder: (context, controller, child) {
        void openMenu() {
          if (controller.isOpen || !widget.onOpen()) return;
          controller.open();
        }

        final trigger = IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'More message actions',
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              openMenu();
            }
          },
          color: AppTheme.slate,
          icon: const RotatedBox(
            quarterTurns: 1,
            child: TotemIcon(TotemIcons.more, size: 14),
          ),
        );
        return widget.builder(trigger, openMenu, controller.isOpen);
      },
    );
  }
}

class _SessionChatHeader extends StatelessWidget {
  const _SessionChatHeader({
    required this.directMode,
    required this.isKeeper,
    required this.keeperSlug,
    required this.canSelectEveryone,
    required this.selectedConversation,
    required this.conversations,
    required this.onSelectEveryone,
    required this.onSelectConversation,
    required this.onOpenDirectInbox,
    required this.onClose,
  });

  final bool directMode;
  final bool isKeeper;
  final String? keeperSlug;
  final bool canSelectEveryone;
  final ConversationSummarySchema? selectedConversation;
  final List<ConversationSummarySchema> conversations;
  final VoidCallback onSelectEveryone;
  final ValueChanged<String> onSelectConversation;
  final VoidCallback onOpenDirectInbox;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final selectedId = directMode ? selectedConversation?.id : null;
    final title = directMode
        ? selectedConversation?.peer.name ?? 'Direct messages'
        : 'Everyone';
    final showKeeperSubtitle =
        !isKeeper && selectedConversation?.peer.slug == keeperSlug;
    final subtitle = showKeeperSubtitle ? 'Keeper' : null;
    final avatar = directMode
        ? selectedConversation == null
              ? const _DirectMessagesAvatar()
              : UserAvatar.custom(
                  seed: selectedConversation!.peer.profileAvatarSeed,
                  radius: 16,
                  borderWidth: 0,
                )
        : const _EveryoneAvatar();

    return SessionPanelHeader(
      onClose: onClose,
      closeLabel: 'Close chat',
      title: MenuAnchor(
        style: const MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppTheme.white),
          elevation: WidgetStatePropertyAll(12),
          padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
          ),
        ),
        menuChildren: [
          _SessionRecipientMenuRow(
            selected: !directMode,
            title: 'Everyone',
            subtitle: isKeeper
                ? 'Messages to Everyone'
                : 'Messages from the Keeper',
            leading: const _EveryoneAvatar(),
            onPressed: canSelectEveryone ? onSelectEveryone : null,
          ),
          for (final conversation in conversations)
            _SessionRecipientMenuRow(
              selected: selectedId == conversation.id,
              title: conversation.peer.name.isEmpty
                  ? 'Unknown User'
                  : conversation.peer.name,
              subtitle: !isKeeper && conversation.peer.slug == keeperSlug
                  ? 'Keeper'
                  : 'Private messages',
              leading: UserAvatar.custom(
                seed: conversation.peer.profileAvatarSeed,
                radius: 16,
                borderWidth: 0,
              ),
              onPressed: () => onSelectConversation(conversation.id),
            ),
          _SessionRecipientMenuRow(
            selected: directMode && selectedConversation == null,
            title: 'Direct',
            subtitle: 'Open private conversations',
            leading: const _DirectMessagesAvatar(),
            onPressed: onOpenDirectInbox,
          ),
        ],
        builder: (context, controller, child) => Semantics(
          button: true,
          expanded: controller.isOpen,
          child: InkWell(
            key: const ValueKey('session-chat-recipient-selector'),
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                spacing: 12,
                children: [
                  avatar,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sessionPanelTitleStyle,
                        ),
                        if (subtitle != null)
                          const Text(
                            'Keeper',
                            style: sessionPanelSubtitleStyle,
                          ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    key: const ValueKey('session-chat-recipient-chevron'),
                    turns: controller.isOpen ? 0.5 : 0,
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
    );
  }
}

class _SessionRecipientMenuRow extends StatelessWidget {
  const _SessionRecipientMenuRow({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.onPressed,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final Widget leading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: MenuItemButton(
        style: MenuItemButton.styleFrom(
          backgroundColor: selected
              ? AppTheme.messagePurpleLight
              : AppTheme.white,
          foregroundColor: AppTheme.slate,
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          shape: shape,
        ),
        leadingIcon: leading,
        trailingIcon: selected
            ? const TotemIcon(
                TotemIcons.checkmark,
                size: 16,
                color: AppTheme.mauve,
              )
            : null,
        onPressed: onPressed,
        child: SizedBox(
          width: 240,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.slate,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.gray,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EveryoneAvatar extends StatelessWidget {
  const _EveryoneAvatar();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppTheme.mauve,
      shape: BoxShape.circle,
    ),
    child: const TotemIcon(TotemIcons.chat, size: 18, color: AppTheme.white),
  );
}

class _DirectMessagesAvatar extends StatelessWidget {
  const _DirectMessagesAvatar();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppTheme.messagePurpleLight,
      shape: BoxShape.circle,
    ),
    child: const TotemIcon(
      TotemIcons.messages,
      size: 18,
      color: AppTheme.mauve,
    ),
  );
}

class _PinnedHintPill extends StatelessWidget {
  const _PinnedHintPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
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

class _SessionThreadSwitchChip extends StatelessWidget {
  const _SessionThreadSwitchChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    left: false,
    right: false,
    child: Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: sessionPanelHorizontalPadding,
        vertical: 12,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Material(
          color: AppTheme.mauve,
          borderRadius: BorderRadius.circular(33),
          elevation: 2,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(33),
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

class _SessionDirectPanel extends ConsumerStatefulWidget {
  const _SessionDirectPanel({
    super.key,
    required this.conversationId,
    required this.opening,
    required this.onOpenRecipient,
  });

  final String? conversationId;
  final bool opening;
  final Future<void> Function(String recipientSlug) onOpenRecipient;

  @override
  ConsumerState<_SessionDirectPanel> createState() =>
      _SessionDirectPanelState();
}

class _SessionDirectPanelState extends ConsumerState<_SessionDirectPanel> {
  final _recipientSearchController = TextEditingController();
  bool _showRecipients = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      authControllerProvider.select((auth) => auth.user?.slug.value),
      (previousAccount, accountSlug) {
        if (previousAccount != accountSlug && previousAccount != null) {
          ref.read(sessionDirectChatProvider.notifier).clearConversation();
        }
        if (accountSlug == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              ref.read(authControllerProvider).user?.slug.value !=
                  accountSlug) {
            return;
          }
          ref.read(inboxUnreadProvider(accountSlug).notifier).refresh();
        });
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _recipientSearchController.dispose();
    super.dispose();
  }

  void _searchRecipients(String value) {
    setState(() {});
  }

  void _loadRecipients() {
    ref
        .read(
          recipientsProvider(_recipientSearchController.text.trim()).notifier,
        )
        .loadNextPage();
  }

  void _selectConversation(String conversationId) {
    ref
        .read(sessionDirectChatProvider.notifier)
        .selectConversation(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    final selectedConversationId = widget.conversationId;
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );

    final directState = ref.watch(sessionDirectChatProvider);
    final recipients = _showRecipients
        ? ref.watch(recipientsProvider(_recipientSearchController.text.trim()))
        : null;

    if (selectedConversationId == null) {
      final inbox = accountSlug == null
          ? null
          : ref.watch(inboxUnreadProvider(accountSlug));
      final inboxItems = inbox?.items ?? const <ConversationSummarySchema>[];

      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 200 &&
              inbox?.hasMore == true &&
              inbox?.loadingMore != true) {
            unawaited(
              ref.read(inboxUnreadProvider(accountSlug!).notifier).loadMore(),
            );
          }
          return false;
        },
        child: CustomScrollView(
          slivers: [
            if (recipients == null) ...[
              SliverToBoxAdapter(
                child: ListTile(
                  title: const Text('Find a recipient'),
                  trailing: const Icon(Icons.person_search),
                  onTap: () => setState(() => _showRecipients = true),
                ),
              ),
              if (inbox?.loading == true && inboxItems.isEmpty)
                const SliverToBoxAdapter(
                  child: ListTile(title: Text('Loading conversations…')),
                )
              else if (inbox?.error != null && inboxItems.isEmpty)
                SliverToBoxAdapter(
                  child: Center(
                    child: TextButton(
                      onPressed: () => ref
                          .read(inboxUnreadProvider(accountSlug!).notifier)
                          .refresh(),
                      child: const Text('Could not load conversations. Retry'),
                    ),
                  ),
                )
              else if (inboxItems.isEmpty)
                const SliverToBoxAdapter(
                  child: ListTile(title: Text('No direct conversations yet.')),
                ),
              if (inboxItems.isNotEmpty)
                SliverList.builder(
                  itemCount: inboxItems.length,
                  itemBuilder: (context, index) {
                    final item = inboxItems[index];
                    return ListTile(
                      title: Text(
                        item.peer.slug == null
                            ? 'Unknown User'
                            : item.peer.name,
                      ),
                      subtitle: Text(item.lastMessage?.text ?? ''),
                      trailing: item.isUnread
                          ? const Icon(Icons.circle, size: 10)
                          : null,
                      enabled: !directState.openingConversation,
                      onTap: () => _selectConversation(item.id),
                    );
                  },
                ),
              if (inbox?.loadingMore == true)
                const SliverToBoxAdapter(
                  child: ListTile(title: Text('Loading more conversations…')),
                ),
              if (inbox?.error != null && inboxItems.isNotEmpty)
                SliverToBoxAdapter(
                  child: TextButton(
                    onPressed: () => ref
                        .read(inboxUnreadProvider(accountSlug!).notifier)
                        .refresh(),
                    child: const Text('Could not refresh conversations. Retry'),
                  ),
                ),
            ] else ...[
              SliverToBoxAdapter(
                child: ListTile(
                  title: const Text('Back to conversations'),
                  leading: const Icon(Icons.arrow_back),
                  onTap: () => setState(() => _showRecipients = false),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 16,
                  ),
                  child: TextField(
                    controller: _recipientSearchController,
                    decoration: const InputDecoration(
                      hintText: 'Search recipients',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: _searchRecipients,
                  ),
                ),
              ),
              if (recipients.isLoading && !recipients.hasLoaded)
                const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (recipients.error != null)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: _loadRecipients,
                      child: const Text('Could not load recipients. Retry'),
                    ),
                  ),
                if (recipients.items.isEmpty &&
                    recipients.hasLoaded &&
                    recipients.error == null)
                  const SliverToBoxAdapter(
                    child: ListTile(title: Text('No recipients found.')),
                  ),
                if (recipients.items.isNotEmpty)
                  SliverList.builder(
                    itemCount: recipients.items.length,
                    itemBuilder: (context, index) {
                      final recipient = recipients.items[index];
                      return ListTile(
                        title: Text(recipient.name),
                        enabled: !directState.openingConversation,
                        onTap: recipient.slug == null
                            ? null
                            : () => unawaited(
                                widget.onOpenRecipient(recipient.slug!),
                              ),
                      );
                    },
                  ),
                if (recipients.isLoadingMore)
                  const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (recipients.error == null &&
                    recipients.items.length < recipients.count)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: _loadRecipients,
                      child: const Text('Load more recipients'),
                    ),
                  ),
              ],
            ],
          ],
        ),
      );
    }

    final conversation = ref.watch(
      messageConversationProvider(selectedConversationId),
    );
    return conversation.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(
            messageConversationProvider(selectedConversationId),
          ),
          child: const Text('Could not load conversation. Retry'),
        ),
      ),
      data: (item) => _buildThread(context, item),
    );
  }

  Widget _buildThread(BuildContext context, ConversationSummarySchema item) {
    return PrivateThreadContent(
      key: ValueKey(item.id),
      conversationId: item.id,
      canSend: item.canSend,
      padding: _messageListPadding,
      itemSpacing: 14,
      composerHint: item.canSend
          ? 'Message privately'
          : 'Messaging is unavailable',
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
