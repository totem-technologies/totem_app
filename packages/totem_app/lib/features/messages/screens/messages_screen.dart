import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/config/theme.dart';

import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/shared/router.dart';

import '../widgets/chat_card.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final _scrollController = ScrollController();
  String? _accountSlug;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_loadMoreWhenNearEnd);
    final auth = ref.read(authControllerProvider);
    _accountSlug = auth.status == AuthStatus.authenticated
        ? auth.user?.slug.value
        : null;
    final account = _accountSlug;
    if (account != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(inboxUnreadProvider(account).notifier).refresh(clear: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  void _loadMoreWhenNearEnd() {
    if (_scrollController.position.extentAfter < 300 && _accountSlug != null) {
      ref.read(inboxUnreadProvider(_accountSlug!).notifier).loadMore();
    }
  }

  Future<void> _refreshInbox() async {
    final account = _accountSlug;
    if (account != null) {
      await ref.read(inboxUnreadProvider(account).notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      final accountSlug = next.status == AuthStatus.authenticated
          ? next.user?.slug.value
          : null;
      if (_accountSlug == accountSlug) return;
      _accountSlug = accountSlug;
      if (accountSlug != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _accountSlug == accountSlug) {
            ref
                .read(inboxUnreadProvider(accountSlug).notifier)
                .refresh(clear: true);
          }
        });
      }
    });
    final account = _accountSlug;
    final inbox = account == null
        ? const InboxState()
        : ref.watch(inboxUnreadProvider(account));
    final conversations = inbox.items;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: AppTheme.surfaceCard,
            padding: EdgeInsetsDirectional.only(
              top: MediaQuery.of(context).padding.top,
            ),
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Messages',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppTheme.textHeading,
                            fontWeight: FontWeight.w600,
                            fontSize: 21,
                          ),
                        ),
                        if (inbox.totalUnreadCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.messagePurple,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${inbox.totalUnreadCount}',
                              style: const TextStyle(
                                color: AppTheme.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    InkWell(
                      onTap: () => context.push(RouteNames.newMessage),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppTheme.messagePurple,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add,
                          color: AppTheme.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          Expanded(
            child: inbox.loading && conversations.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _refreshInbox,
                    child: inbox.error != null && conversations.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 100),
                              const Center(
                                child: Text('Could not load messages.'),
                              ),
                              Center(
                                child: TextButton(
                                  onPressed: _refreshInbox,
                                  child: const Text('Retry'),
                                ),
                              ),
                            ],
                          )
                        : conversations.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 100),
                              _EmptyState(),
                            ],
                          )
                        : ListView.separated(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              20,
                              12,
                              20,
                              20,
                            ),
                            itemCount:
                                conversations.length +
                                (inbox.loadingMore || inbox.error != null
                                    ? 1
                                    : 0),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              if (index == conversations.length) {
                                if (inbox.loadingMore) {
                                  return const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(12),
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }
                                return Center(
                                  child: TextButton(
                                    onPressed: inbox.paginationError
                                        ? () => account == null
                                              ? null
                                              : ref
                                                    .read(
                                                      inboxUnreadProvider(
                                                        account,
                                                      ).notifier,
                                                    )
                                                    .loadMore(retry: true)
                                        : _refreshInbox,
                                    child: Text(
                                      inbox.paginationError
                                          ? 'Could not load more. Retry'
                                          : 'Could not refresh messages. Retry',
                                    ),
                                  ),
                                );
                              }
                              final conv = conversations[index];
                              final lastMsg = conv.lastMessage;
                              final currentUserSlug = ref
                                  .read(authControllerProvider)
                                  .user
                                  ?.slug
                                  .value;
                              final isOwn =
                                  lastMsg != null &&
                                  currentUserSlug != null &&
                                  lastMsg.senderId == currentUserSlug;
                              final preview = lastMsg == null
                                  ? ''
                                  : isOwn
                                  ? 'You: ${lastMsg.text ?? 'This message is unavailable.'}'
                                  : lastMsg.text ??
                                        'This message is unavailable.';
                              return ChatCard(
                                name: conv.peer.name,
                                lastMessage: preview,
                                timestamp:
                                    conv.latestActivityAt ??
                                    conv.lastMessage?.sentAt ??
                                    DateTime.fromMillisecondsSinceEpoch(0),
                                avatarSeed: conv.peer.profileAvatarSeed,
                                isUnread: conv.isUnread,
                                isOwnLastMessage: isOwn,
                                onTap: () => context.push(
                                  RouteNames.messageThread(conv.id),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsetsDirectional.symmetric(horizontal: 20),
        padding: const EdgeInsetsDirectional.all(20),
        decoration: BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Start a conversation',
              style: TextStyle(
                color: AppTheme.textHeading,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Find someone to start a conversation.',
              style: TextStyle(
                color: AppTheme.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
            SizedBox(height: 15),
          ],
        ),
      ),
    );
  }
}
