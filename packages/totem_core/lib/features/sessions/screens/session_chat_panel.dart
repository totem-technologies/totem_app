import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter/scheduler.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/error_handler.dart';

import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';

import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import 'package:totem_core/features/sessions/providers/session_direct_panel_provider.dart';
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

  MessageSync? _messageSync;
  String? _visibleDirectConversationId;
  var _directMode = false;
  var _lastDirectChatRequest = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_scrollToBottom());
  }

  @override
  void dispose() {
    _clearVisibleDirectConversation();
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
      if (!mounted || !_directMode || !ref.read(sessionChatSelectedProvider)) {
        return;
      }
      _showDirectConversation(
        ref.read(sessionDirectPanelProvider).conversationId,
      );
    });
  }

  void _showDirectConversation(String? conversationId) {
    final previous = _visibleDirectConversationId;
    if (previous != null && previous != conversationId) {
      _messageSync?.clearVisibleConversation(previous);
    }
    _visibleDirectConversationId = conversationId;
    _messageSync?.setVisibleConversation(conversationId);
  }

  void _clearVisibleDirectConversation() {
    final conversationId = _visibleDirectConversationId;
    _visibleDirectConversationId = null;
    if (conversationId != null) {
      _messageSync?.clearVisibleConversation(conversationId);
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
    _messageSync ??= ref.read(messageSyncProvider.notifier);
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    final messages = ref.watch(sessionMessagesProvider);
    final directPanel = ref.watch(sessionDirectPanelProvider);
    ref.listen(
      sessionDirectPanelProvider.select((state) => state.conversationId),
      (previous, next) {
        if (_directMode && ref.read(sessionChatSelectedProvider)) {
          _showDirectConversation(next);
        }
      },
    );
    ref.listen(sessionChatSelectedProvider, (previous, isOpen) {
      if (!isOpen) _clearVisibleDirectConversation();
    });
    final request = ref.watch(
      sessionPresentationProvider.select((state) => state.directChatRequest),
    );
    if (request != _lastDirectChatRequest) {
      _lastDirectChatRequest = request;
      _directMode = true;
      _reportDirectVisibility();
    }
    final directMode = _directMode;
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
                  TextButton(
                    onPressed: () {
                      setState(() => _directMode = !directMode);
                      if (_directMode) {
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
                      isKeeper: isKeeper,
                      conversationId: directPanel.conversationId,
                      opening: directPanel.openingConversation,

                      onBackToInbox: () => ref
                          .read(sessionDirectPanelProvider.notifier)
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
    required this.isKeeper,
    required this.conversationId,
    required this.opening,

    required this.onBackToInbox,
  });

  final bool isKeeper;
  final String? conversationId;
  final bool opening;

  final VoidCallback onBackToInbox;

  @override
  ConsumerState<_SessionDirectPanel> createState() =>
      _SessionDirectPanelState();
}

class _SessionDirectPanelState extends ConsumerState<_SessionDirectPanel> {
  static const _recipientPageSize = 50;
  final _recipientSearchController = TextEditingController();
  List<RecipientSchema> _recipients = const [];
  int _recipientCount = 0;
  String _recipientSearch = '';
  bool _showRecipients = false;
  bool _loadingRecipients = false;
  String? _loadedInboxAccount;

  @override
  void dispose() {
    _recipientSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecipients({bool reset = false}) async {
    if (_loadingRecipients) return;
    final search = _recipientSearch;
    final offset = reset ? 0 : _recipients.length;
    setState(() => _loadingRecipients = true);
    try {
      final page = await ref
          .read(messagesRepositoryProvider)
          .getRecipients(
            search: search.isEmpty ? null : search,
            limit: _recipientPageSize,
            offset: offset,
          );
      if (!mounted || search != _recipientSearch) return;
      setState(() {
        _recipients = reset ? page.items : [..._recipients, ...page.items];
        _recipientCount = page.count;
      });
    } catch (_) {
      if (mounted) {
        ErrorHandler.showErrorSnackBar(context, 'Could not load recipients.');
      }
    } finally {
      if (mounted) {
        setState(() => _loadingRecipients = false);
        if (search != _recipientSearch) _loadRecipients(reset: true);
      }
    }
  }

  void _searchRecipients(String value) {
    setState(() {
      _recipientSearch = value.trim();
      _recipients = const [];
      _recipientCount = 0;
    });
    _loadRecipients(reset: true);
  }

  Future<void> _openRecipient(String? slug) async {
    if (slug == null || slug.isEmpty) return;
    try {
      await ref
          .read(sessionDirectPanelProvider.notifier)
          .openConversation(slug);
    } catch (_) {
      if (mounted) {
        ErrorHandler.showErrorSnackBar(context, 'Could not open conversation.');
      }
    }
  }

  void _selectConversation(String conversationId) {
    ref
        .read(sessionDirectPanelProvider.notifier)
        .selectConversation(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    final isKeeper = widget.isKeeper;
    final selectedConversationId = widget.conversationId;

    final inboxItems = ref.watch(conversationsProvider);
    final directState = ref.watch(sessionDirectPanelProvider);
    final recipients = _showRecipients ? _recipients : null;
    if (selectedConversationId == null) {
      final accountSlug = ref.watch(
        authControllerProvider.select((auth) => auth.user?.slug.value),
      );
      final inbox = accountSlug == null
          ? null
          : ref.watch(inboxUnreadProvider(accountSlug));
      if (accountSlug != null && _loadedInboxAccount != accountSlug) {
        _loadedInboxAccount = accountSlug;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(inboxUnreadProvider(accountSlug).notifier).refresh();
          }
        });
      }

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
        child: ListView(
          children: [
            if (isKeeper && recipients == null)
              ListTile(
                title: const Text('Find a recipient'),
                trailing: const Icon(Icons.person_search),
                onTap: () {
                  setState(() => _showRecipients = true);
                  _loadRecipients(reset: true);
                },
              )
            else if (isKeeper && recipients != null) ...[
              ListTile(
                title: const Text('Back to conversations'),
                leading: const Icon(Icons.arrow_back),
                onTap: () => setState(() => _showRecipients = false),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                child: TextField(
                  controller: _recipientSearchController,
                  decoration: const InputDecoration(
                    hintText: 'Search recipients',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: _searchRecipients,
                ),
              ),
              for (final recipient in recipients)
                ListTile(
                  title: Text(recipient.name),
                  enabled: !directState.openingConversation,
                  onTap: () => _openRecipient(recipient.slug),
                ),
              if (_loadingRecipients)
                const Center(child: CircularProgressIndicator())
              else if (recipients.length < _recipientCount)
                TextButton(
                  onPressed: _loadRecipients,
                  child: const Text('Load more recipients'),
                ),
            ],
            if (!isKeeper || recipients == null) ...[
              if (inboxItems.isEmpty)
                const ListTile(title: Text('No direct conversations yet.')),
              for (final item in inboxItems)
                ListTile(
                  title: Text(item.peer.name),
                  subtitle: Text(item.lastMessage?.text ?? ''),
                  enabled: !directState.openingConversation,
                  onTap: () => _selectConversation(item.id),
                ),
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
      data: (item) => Column(
        children: [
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
      ),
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
