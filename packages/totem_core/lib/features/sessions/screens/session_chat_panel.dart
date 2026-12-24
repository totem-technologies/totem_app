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

import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';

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
  late final MessageSync _messageSync;

  @override
  void initState() {
    super.initState();
    _messageSync = ref.read(messageSyncProvider.notifier);
    ref.listenManual(
      sessionPresentationProvider.select((state) => state.directChatRequest),
      (previous, next) => _reportDirectVisibility(),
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
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: sessionPanelHorizontalPadding,
                vertical: 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      directMode ? 'Direct messages' : 'Everyone',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (ref.watch(connectionStateProvider) ==
                      RoomConnectionState.connected)
                    TextButton(
                      onPressed: () {
                        final nextDirectMode = !directMode;
                        _setDirectChatMode(nextDirectMode);
                        if (nextDirectMode) {
                          _showDirectConversation(directPanel.conversationId);
                        } else {
                          _clearVisibleDirectConversation();
                        }
                      },
                      child: Text(directMode ? 'Everyone' : 'Direct'),
                    ),
                  IconButton(
                    tooltip: 'Close chat',
                    onPressed: _closePanel,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: directMode
                  ? _SessionDirectPanel(
                      conversationId: directPanel.conversationId,
                      opening: directPanel.openingConversation,

                      key: ValueKey(accountSlug),
                      onBackToInbox: () => ref
                          .read(sessionDirectChatProvider.notifier)
                          .clearConversation(),
                    )
                  : _MessageScrollEdgeFade(
                      child: messages.isEmpty
                          ? const Center(child: Text('No messages yet'))
                          : ListView.separated(
                              controller: scrollController,
                              padding: _messageListPadding,
                              itemCount: messages.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 14),
                              itemBuilder: (context, index) {
                                final message = messages[index];
                                return MessageBubble(
                                  text: message.message,
                                  timestamp: DateFormat.jm().format(
                                    DateTime.fromMillisecondsSinceEpoch(
                                      message.timestamp,
                                    ).toLocal(),
                                  ),
                                  isOwn: message.sender,
                                  onLongPress: chat?.canUnsend(message) == true
                                      ? () => _unsend(message)
                                      : null,
                                );
                              },
                            ),
                    ),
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

class _SessionDirectPanel extends ConsumerStatefulWidget {
  const _SessionDirectPanel({
    super.key,
    required this.conversationId,
    required this.opening,

    required this.onBackToInbox,
  });

  final String? conversationId;
  final bool opening;

  final VoidCallback onBackToInbox;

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

  Future<void> _openRecipient(String? slug) async {
    if (slug == null || slug.isEmpty) return;
    try {
      await ref.read(sessionDirectChatProvider.notifier).openConversation(slug);
    } catch (_) {
      if (mounted) {
        ErrorHandler.showErrorSnackBar(context, 'Could not open conversation.');
      }
    }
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
                        onTap: () => _openRecipient(recipient.slug),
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
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.peer.slug == null ? 'Unknown User' : item.peer.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const Chip(label: Text('Private')),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: widget.onBackToInbox,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to conversations'),
          ),
        ),
        Expanded(
          child: PrivateThreadContent(
            key: ValueKey(item.id),
            conversationId: item.id,
            canSend: item.canSend,

            padding: _messageListPadding,
            itemSpacing: 14,
            composerHint: item.canSend
                ? 'Message privately'
                : 'Messaging is unavailable',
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
