import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:flutter/physics.dart';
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

import 'package:totem_core/features/messages/widgets/message_action_menu.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';

import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

const _recipientMenuRadius = 20.0;
const _recipientRowInset = 6.0;
const double _recipientRowRadius = _recipientMenuRadius - _recipientRowInset;
const _recipientRowHorizontalPadding = 12.0;
const _recipientRowVerticalPadding = 12.0;
const double _recipientMenuLeading =
    sessionPanelHorizontalPadding -
    (_recipientRowInset + _recipientRowHorizontalPadding);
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
const _messageChromeGap = 12.0;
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
    this.sessionSlug,
    this.initialKeeperSlug,
    this.initialIsKeeper,
  });

  final ScrollController? scrollController;

  /// True when the panel is the docked desktop sidebar (close toggles provider).
  final bool embedded;

  final bool showDragHandle;
  final String? sessionSlug;
  final String? initialKeeperSlug;
  final bool? initialIsKeeper;

  @override
  ConsumerState<SessionChatPanel> createState() => _SessionChatPanelState();
}

class _SessionChatPanelState extends ConsumerState<SessionChatPanel>
    with SingleTickerProviderStateMixin {
  ScrollController? _localController;
  ScrollController get scrollController =>
      widget.scrollController ?? (_localController ??= ScrollController());
  String get sessionSlug =>
      widget.sessionSlug ??
      ref.read(sessionScopeProvider)?.sessionSlug ??
      ref.read(currentSessionEventProvider)?.slug ??
      '';
  SessionDirectChatProvider get directChatProvider =>
      sessionDirectChatProvider(sessionSlug);

  String? _visibleDirectConversationId;
  var _dropdownOpen = false;
  late final AnimationController _dropdownController;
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
    _dropdownController = AnimationController.unbounded(vsync: this);
    _messageSync = ref.read(messageSyncProvider.notifier);
    ref.listenManual(
      sessionPresentationProvider.select((state) => state.directChatRequest),
      (previous, next) => _reportDirectVisibility(),
      fireImmediately: true,
    );
    ref.listenManual(
      authControllerProvider.select((auth) => auth.user?.slug.value),
      (previousAccount, accountSlug) {
        if (previousAccount != null && previousAccount != accountSlug) {
          ref
              .read(sessionPresentationProvider.notifier)
              .clearRememberedDirectConversation();
          ref.read(directChatProvider.notifier).clearConversation();
        }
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
    final accountSlugAtInitialization = ref
        .read(authControllerProvider)
        .user
        ?.slug
        .value;
    final sessionSlugAtInitialization = sessionSlug;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          ref.read(authControllerProvider).user?.slug.value !=
              accountSlugAtInitialization ||
          sessionSlug != sessionSlugAtInitialization) {
        return;
      }
      final session = ref.read(currentSessionProvider);
      final keeperSlug =
          widget.initialKeeperSlug ??
          session?.session?.space.author.slug.value ??
          ref.read(currentSessionEventProvider)?.space.author.slug.value;
      final accountSlug = ref.read(authControllerProvider).user?.slug.value;
      final directChat = ref.read(directChatProvider);
      final rememberedConversationId =
          directChat.rememberedAccountSlug == accountSlug
          ? directChat.rememberedConversationId
          : null;
      if (rememberedConversationId != null) {
        ref
            .read(directChatProvider.notifier)
            .selectConversation(rememberedConversationId);
        _setDirectChatMode(true);
      }
      if (widget.initialIsKeeper == true) {
        if (rememberedConversationId == null) {
          _setDirectChatMode(false);
          _setDropdownOpen(true);
        }
      } else if (widget.initialIsKeeper == false &&
          keeperSlug != null &&
          rememberedConversationId == null) {
        unawaited(_openDirectConversation(keeperSlug));
      } else if (ref.read(connectionStateProvider) ==
          RoomConnectionState.connected) {
        if (rememberedConversationId == null) _setDirectChatMode(false);
      } else if (ref.read(isCurrentUserKeeperProvider)) {
        _setDirectChatMode(false);
        _setDropdownOpen(true);
      } else if (keeperSlug != null && rememberedConversationId == null) {
        unawaited(_openDirectConversation(keeperSlug));
      }
    });
  }

  @override
  void dispose() {
    final conversationId = _visibleDirectConversationId;
    _visibleDirectConversationId = null;
    if (conversationId != null) {
      _messageSync.clearVisibleConversation(conversationId);
    }
    _dropdownController.dispose();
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
      _showDirectConversation(ref.read(directChatProvider).conversationId);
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

  void _setDropdownOpen(bool open) {
    if (_dropdownOpen == open) return;
    setState(() => _dropdownOpen = open);
    const spring = SpringDescription(mass: 1, stiffness: 400, damping: 40);
    _dropdownController.animateWith(
      SpringSimulation(
        spring,
        _dropdownController.value,
        open ? 1 : 0,
        _dropdownController.velocity,
      ),
    );
  }

  void _setDirectChatMode(bool direct) {
    ref.read(sessionPresentationProvider.notifier).setDirectChatMode(direct);
  }

  void _selectEveryone() {
    _setDropdownOpen(false);
    if (ref.read(connectionStateProvider) != RoomConnectionState.connected) {
      return;
    }
    ref
        .read(sessionPresentationProvider.notifier)
        .clearRememberedDirectConversation();
    ref.read(directChatProvider.notifier).clearRememberedDirectConversation();
    ref.read(directChatProvider.notifier).clearConversation();
    _setDirectChatMode(false);
    _clearVisibleDirectConversation();
  }

  void _selectDirectConversation(String conversationId) {
    _setDropdownOpen(false);
    ref.read(directChatProvider.notifier).selectConversation(conversationId);
    final accountSlug = ref.read(authControllerProvider).user?.slug.value;
    if (accountSlug != null) {
      ref
          .read(directChatProvider.notifier)
          .rememberDirectConversation(accountSlug, conversationId);
      ref
          .read(sessionPresentationProvider.notifier)
          .rememberDirectConversation(accountSlug, conversationId);
    }
    _setDirectChatMode(true);
    _showDirectConversation(conversationId);
  }

  Future<void> _openDirectConversation(String recipientSlug) async {
    _setDropdownOpen(false);
    if (recipientSlug.isEmpty) return;
    final accountSlug = ref.read(authControllerProvider).user?.slug.value;
    if (accountSlug == null) return;
    final sessionSlug = this.sessionSlug;
    try {
      final conversation = await ref
          .read(directChatProvider.notifier)
          .openConversation(recipientSlug);
      if (!mounted ||
          ref.read(authControllerProvider).user?.slug.value != accountSlug ||
          this.sessionSlug != sessionSlug) {
        return;
      }
      ref
          .read(directChatProvider.notifier)
          .rememberDirectConversation(accountSlug, conversation.id);
      ref
          .read(sessionPresentationProvider.notifier)
          .rememberDirectConversation(accountSlug, conversation.id);
      _setDropdownOpen(false);
      _setDirectChatMode(true);
      _showDirectConversation(conversation.id);
    } catch (_) {
      if (mounted) {
        ErrorHandler.showErrorSnackBar(context, 'Could not open conversation.');
      }
    }
  }

  void _closePanel() {
    _setDropdownOpen(false);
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
    final bool isKeeper =
        widget.initialIsKeeper ?? ref.watch(isCurrentUserKeeperProvider);
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final messages = ref.watch(sessionMessagesProvider);
    final directPanel = ref.watch(directChatProvider);
    final inbox = accountSlug == null
        ? const InboxState()
        : ref.watch(inboxUnreadProvider(accountSlug));
    final keeperSlug =
        widget.initialKeeperSlug ??
        ref.watch(
          currentSessionEventProvider.select(
            (session) => session?.space.author.slug.value,
          ),
        );
    final canSelectEveryone =
        ref.watch(connectionStateProvider) == RoomConnectionState.connected;
    ref.listen(directChatProvider.select((state) => state.conversationId), (
      previous,
      next,
    ) {
      if (ref.read(sessionPresentationProvider).directChatMode &&
          ref.read(sessionChatSelectedProvider)) {
        _showDirectConversation(next);
      }
    });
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
              dropdownOpen: _dropdownOpen,
              onToggleDropdown: () => _setDropdownOpen(!_dropdownOpen),
              selectedConversation: selectedConversation,
              onClose: _closePanel,
            ),
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: directMode
                        ? _SessionDirectPanel(
                            conversationId: directPanel.conversationId,
                            key: ValueKey(accountSlug),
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
                                                chat?.canUnsend(message) ==
                                                    true;
                                            final actionOwner =
                                                _openMessageMenu ??
                                                _hoveredMessage;
                                            MessageBubble bubble({
                                              Widget? action,
                                              bool actionOpen = false,
                                              VoidCallback? openMenu,
                                              VoidCallback? onSecondaryTap,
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
                                                  ? (hovered) =>
                                                        _setMessageHovered(
                                                          message,
                                                          hovered,
                                                        )
                                                  : null,
                                              onLongPress: openMenu,
                                              onSecondaryTap: onSecondaryTap,
                                            );
                                            if (!canUnsend) return bubble();
                                            return MessageActionMenu(
                                              key: ObjectKey(message),
                                              onOpen: () =>
                                                  _openMenuFor(message),
                                              onClose: () =>
                                                  _closeMenuFor(message),
                                              onRemoved: () =>
                                                  _clearMessageActions(message),
                                              onUnsend: () =>
                                                  unawaited(_unsend(message)),
                                              builder:
                                                  (action, openMenu, isOpen) =>
                                                      bubble(
                                                        action: action,
                                                        actionOpen: isOpen,
                                                        openMenu: openMenu,
                                                        onSecondaryTap:
                                                            openMenu,
                                                      ),
                                            );
                                          },
                                        ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  if (_dropdownOpen)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _setDropdownOpen(false),
                        child: const ColoredBox(color: Colors.transparent),
                      ),
                    ),
                  _SessionRecipientDropdownOverlay(
                    animation: _dropdownController,
                    interactive: _dropdownOpen,
                    directMode: directMode,
                    isKeeper: isKeeper,
                    keeperSlug: keeperSlug,
                    selectedConversation: selectedConversation,
                    conversations: inbox.items,
                    canSelectEveryone: canSelectEveryone,
                    onSelectEveryone: _selectEveryone,
                    onSelectConversation: _selectDirectConversation,
                    onOpenRecipient: _openDirectConversation,
                  ),
                ],
              ),
            ),
            if (directMode && selectedConversation != null && canSelectEveryone)
              _SessionThreadSwitchChip(
                label: 'View Everyone messages',
                clearBottomSafeArea: false,
                onTap: _selectEveryone,
              )
            else if (!directMode && !isKeeper && keeperSlug != null)
              _SessionThreadSwitchChip(
                label: 'Message Keeper privately',
                clearBottomSafeArea: true,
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

class _SessionChatHeader extends StatelessWidget {
  const _SessionChatHeader({
    required this.directMode,
    required this.isKeeper,
    required this.keeperSlug,
    required this.dropdownOpen,
    required this.onToggleDropdown,
    required this.selectedConversation,
    required this.onClose,
  });

  final bool directMode;
  final bool isKeeper;
  final String? keeperSlug;
  final bool dropdownOpen;
  final VoidCallback onToggleDropdown;
  final ConversationSummarySchema? selectedConversation;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final title = directMode
        ? selectedConversation?.peer.name ?? 'People'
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
      title: Semantics(
        button: true,
        expanded: dropdownOpen,
        child: InkWell(
          key: const ValueKey('session-chat-recipient-selector'),
          onTap: onToggleDropdown,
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
                        const Text('Keeper', style: sessionPanelSubtitleStyle),
                    ],
                  ),
                ),
                AnimatedRotation(
                  key: const ValueKey('session-chat-recipient-chevron'),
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
    );
  }
}

class _SessionRecipientDropdownOverlay extends ConsumerStatefulWidget {
  const _SessionRecipientDropdownOverlay({
    required this.animation,
    required this.interactive,
    required this.directMode,
    required this.isKeeper,
    required this.keeperSlug,
    required this.selectedConversation,
    required this.conversations,
    required this.canSelectEveryone,
    required this.onSelectEveryone,
    required this.onSelectConversation,
    required this.onOpenRecipient,
  });

  final Animation<double> animation;
  final bool interactive;
  final bool directMode;
  final bool isKeeper;
  final String? keeperSlug;
  final ConversationSummarySchema? selectedConversation;
  final List<ConversationSummarySchema> conversations;
  final bool canSelectEveryone;
  final VoidCallback onSelectEveryone;
  final ValueChanged<String> onSelectConversation;
  final ValueChanged<String> onOpenRecipient;

  @override
  ConsumerState<_SessionRecipientDropdownOverlay> createState() =>
      _SessionRecipientDropdownOverlayState();
}

class _SessionRecipientDropdownOverlayState
    extends ConsumerState<_SessionRecipientDropdownOverlay> {
  final _searchController = TextEditingController();
  String? _search;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final maxMenuHeight = math.max(0.0, availableHeight * 0.6);
    final recipients = widget.interactive && _search != null
        ? ref.watch(recipientsProvider(_search))
        : null;

    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, child) {
        final value = widget.animation.value.clamp(0.0, 1.0);
        if (value <= 0) return const SizedBox.shrink();
        return PositionedDirectional(
          top: 10,
          start: _recipientMenuLeading,
          end: sessionPanelHorizontalPadding,
          child: IgnorePointer(
            ignoring: !widget.interactive || value < 0.5,
            child: Opacity(
              opacity: value,
              child: Transform.scale(
                alignment: Alignment.topCenter,
                scale: 0.96 + (0.04 * value),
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
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (_search != null &&
                      notification.metrics.maxScrollExtent > 0 &&
                      notification.metrics.extentAfter < 80 &&
                      recipients?.hasLoaded == true &&
                      recipients!.items.length < recipients.count &&
                      !recipients.isLoadingMore) {
                    ref
                        .read(recipientsProvider(_search).notifier)
                        .loadNextPage();
                  }
                  return false;
                },
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: [
                    _SessionRecipientMenuRow(
                      selected: !widget.directMode,
                      title: 'Everyone',
                      subtitle: widget.isKeeper
                          ? 'Messages to Everyone'
                          : 'Messages from the Keeper',
                      leading: const _EveryoneAvatar(),
                      onPressed: widget.canSelectEveryone
                          ? widget.onSelectEveryone
                          : null,
                    ),
                    for (final conversation in widget.conversations)
                      _SessionRecipientMenuRow(
                        selected:
                            widget.directMode &&
                            widget.selectedConversation?.id == conversation.id,
                        title: conversation.peer.name.isEmpty
                            ? 'Unknown User'
                            : conversation.peer.name,
                        subtitle:
                            !widget.isKeeper &&
                                conversation.peer.slug == widget.keeperSlug
                            ? 'Keeper'
                            : 'Private messages',
                        unread: conversation.isUnread,
                        leading: UserAvatar.custom(
                          seed: conversation.peer.profileAvatarSeed,
                          radius: 16,
                          borderWidth: 0,
                        ),
                        onPressed: () =>
                            widget.onSelectConversation(conversation.id),
                      ),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16,
                        8,
                        16,
                        8,
                      ),
                      child: TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          hintText: 'Find people',
                          isDense: true,
                        ),
                        onChanged: (value) => setState(() {
                          _search = value.trim().isEmpty ? null : value.trim();
                        }),
                      ),
                    ),
                    if (_search != null) ...[
                      if (recipients?.isLoading == true)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: LoadingIndicator(),
                        )
                      else if (recipients?.error != null)
                        ListTile(
                          title: const Text('Could not load people'),
                          trailing: TextButton(
                            onPressed: () =>
                                ref.invalidate(recipientsProvider(_search)),
                            child: const Text('Retry'),
                          ),
                        )
                      else if (recipients?.items.isEmpty ?? true)
                        const ListTile(title: Text('No people found'))
                      else
                        for (final recipient in recipients!.items)
                          _SessionRecipientMenuRow(
                            selected: false,
                            title: recipient.name,
                            subtitle:
                                recipient.recentSessionTitle ??
                                'Start a private conversation',
                            leading: UserAvatar.custom(
                              seed: recipient.profileAvatarSeed,
                              radius: 16,
                              borderWidth: 0,
                            ),
                            onPressed: recipient.slug == null
                                ? null
                                : () => widget.onOpenRecipient(recipient.slug!),
                          ),
                      if (recipients?.isLoadingMore == true)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: LoadingIndicator(),
                        )
                      else if (recipients?.hasLoaded == true &&
                          recipients!.items.length < recipients.count)
                        ListTile(
                          title: const Text('Load more people'),
                          onTap: () => ref
                              .read(recipientsProvider(_search).notifier)
                              .loadNextPage(),
                        ),
                    ],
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

class _SessionRecipientMenuRow extends StatelessWidget {
  const _SessionRecipientMenuRow({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.onPressed,
    this.unread = false,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final Widget leading;
  final VoidCallback? onPressed;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(_recipientRowRadius)),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onPressed != null,
      inMutuallyExclusiveGroup: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _recipientRowInset,
          vertical: 2,
        ),
        child: Material(
          color: selected ? AppTheme.messagePurpleLight : AppTheme.white,
          shape: shape,
          child: Opacity(
            opacity: onPressed == null ? 0.5 : 1,
            child: InkWell(
              onTap: onPressed,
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
                    if (selected)
                      const TotemIcon(
                        TotemIcons.checkmark,
                        size: 16,
                        color: AppTheme.mauve,
                      )
                    else if (unread)
                      Semantics(
                        label: 'Unread',
                        child: const SizedBox.square(
                          dimension: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppTheme.mauve,
                              shape: BoxShape.circle,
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
  const _SessionThreadSwitchChip({
    required this.label,
    required this.clearBottomSafeArea,
    required this.onTap,
  });

  final String label;
  final bool clearBottomSafeArea;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    left: false,
    right: false,
    bottom: clearBottomSafeArea,
    child: Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: sessionPanelHorizontalPadding,
        vertical: _messageChromeGap,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(33),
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
            borderRadius: BorderRadius.circular(33),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(33),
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
    ),
  );
}

class _SessionDirectPanel extends ConsumerStatefulWidget {
  const _SessionDirectPanel({super.key, required this.conversationId});

  final String? conversationId;

  @override
  ConsumerState<_SessionDirectPanel> createState() =>
      _SessionDirectPanelState();
}

class _SessionDirectPanelState extends ConsumerState<_SessionDirectPanel> {
  String? _loadedAccountSlug;

  @override
  Widget build(BuildContext context) {
    final id = widget.conversationId;
    if (id == null) {
      return const Center(
        child: SessionPanelMessage('Choose a person from the menu'),
      );
    }

    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final conversation = ref.watch(messageConversationProvider(id));
    final preserveConversation = _loadedAccountSlug == accountSlug;
    return conversation.when(
      skipLoadingOnReload: preserveConversation,
      skipError: preserveConversation,
      loading: () => const LoadingIndicator(),
      error: (_, _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(messageConversationProvider(id)),
          child: const Text('Could not load conversation. Retry'),
        ),
      ),
      data: (item) {
        _loadedAccountSlug = accountSlug;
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
      },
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
