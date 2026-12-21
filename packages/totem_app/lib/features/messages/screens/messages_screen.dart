import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/shared/router.dart';

import '../widgets/chat_card.dart';
import '../widgets/message_search_field.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  static const _pageSize = 50;
  final _scrollController = ScrollController();
  final _conversations = <Conversation>[];
  int _page = 0;
  int _totalCount = 0;
  int _totalUnreadCount = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _providerHasLoaded = false;
  bool _refreshRequested = false;
  Object _requestOwner = Object();
  String? _accountSlug;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_loadMoreWhenNearEnd);
    final auth = ref.read(authControllerProvider);
    _accountSlug = auth.status == AuthStatus.authenticated
        ? auth.user?.slug.value
        : null;
    if (_accountSlug != null) _refreshInbox(clear: true);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  void _loadMoreWhenNearEnd() {
    if (_scrollController.position.extentAfter < 300) _loadPage();
  }

  Future<void> _loadPage() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    final page = _page + 1;
    final requestOwner = _requestOwner;
    try {
      final result = await ref
          .read(messagesRepositoryProvider)
          .getInbox(page: page, perPage: _pageSize);
      if (!mounted || !identical(requestOwner, _requestOwner)) return;
      final seen = _conversations
          .map((conversation) => conversation.id)
          .toSet();
      final conversations = result.items
          .where((item) => seen.add(item.id))
          .map(Conversation.fromApi)
          .toList();
      setState(() {
        _conversations.addAll(conversations);
        _page = page;
        _totalCount = result.count;
        _hasMore = page * _pageSize < result.count;
        _totalUnreadCount = result.totalUnreadCount;
        _error = null;
      });
    } catch (error) {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
        if (_refreshRequested) {
          _refreshRequested = false;
          _refreshInbox();
        }
      }
    }
  }

  Future<void> _refreshInbox({bool clear = false}) async {
    if (clear) {
      _requestOwner = Object();
      setState(() {
        _conversations.clear();
        _page = 0;
        _totalCount = 0;
        _hasMore = true;
        _totalUnreadCount = 0;
        _error = null;
        _loading = true;
        _loadingMore = false;
      });
    }
    if (_accountSlug == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
          _refreshRequested = false;
        });
      }
      return;
    }
    if (_loadingMore) {
      _refreshRequested = true;
      return;
    }

    final requestOwner = _requestOwner;
    final loadedCount = _conversations.length;
    final previousTailId = _conversations.isEmpty
        ? null
        : _conversations.last.id;
    setState(() => _loadingMore = true);
    try {
      final repository = ref.read(messagesRepositoryProvider);
      final refreshed = <Conversation>[];
      final seen = <String>{};
      var totalCount = _totalCount;
      var totalUnreadCount = _totalUnreadCount;
      var completedPage = 0;
      for (var page = 1; ; page++) {
        final result = await repository.getInbox(
          page: page,
          perPage: _pageSize,
        );
        if (!mounted || !identical(requestOwner, _requestOwner)) return;
        totalCount = result.count;
        totalUnreadCount = result.totalUnreadCount;
        for (final item in result.items) {
          if (seen.add(item.id)) refreshed.add(Conversation.fromApi(item));
        }
        completedPage = page;
        final growth = (totalCount - _totalCount).clamp(0, totalCount);
        final coverageTarget = loadedCount == 0
            ? totalCount.clamp(0, _pageSize)
            : (loadedCount + growth).clamp(0, totalCount);
        final tailFound =
            previousTailId != null && seen.contains(previousTailId);
        if (clear ||
            result.items.isEmpty ||
            tailFound ||
            seen.length >= coverageTarget ||
            page * _pageSize >= totalCount) {
          break;
        }
      }
      setState(() {
        _conversations
          ..clear()
          ..addAll(refreshed);
        _page = completedPage;
        _totalCount = totalCount;
        _hasMore = completedPage * _pageSize < totalCount;
        _totalUnreadCount = totalUnreadCount;
        _error = null;
      });
    } catch (error) {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
        if (_refreshRequested) {
          _refreshRequested = false;
          _refreshInbox();
        }
      }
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
      _refreshRequested = false;
      _refreshInbox(clear: true);
    });
    ref.listen(conversationsProvider, (previous, next) {
      if (!next.hasValue || next.isLoading) return;
      if (_providerHasLoaded) {
        _refreshInbox();
      } else {
        _providerHasLoaded = true;
      }
    });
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
                        if (_totalUnreadCount > 0) ...[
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
                              '$_totalUnreadCount',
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
          const SizedBox(
            height: 80,
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: 20,
                vertical: 18,
              ),
              child: MessageSearchField(),
            ),
          ),
          Expanded(
            child: _loading && _conversations.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _refreshInbox,
                    child: _error != null && _conversations.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 100),
                              Center(child: Text('Could not load messages.')),
                            ],
                          )
                        : _conversations.isEmpty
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
                                _conversations.length + (_loadingMore ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              if (index == _conversations.length) {
                                return const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(12),
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }
                              final conv = _conversations[index];
                              final lastMsg = conv.lastMessage;
                              final preview = lastMsg == null
                                  ? ''
                                  : lastMsg.isOwn
                                  ? 'You: ${lastMsg.text ?? 'This message is unavailable.'}'
                                  : lastMsg.text ??
                                        'This message is unavailable.';
                              return ChatCard(
                                name: conv.peer?.name ?? 'Unknown',
                                lastMessage: preview,
                                timestamp: conv.updatedAt,
                                avatarSeed: conv.peer?.profileAvatarSeed,
                                isUnread: conv.unreadCount > 0,
                                isOwnLastMessage: lastMsg?.isOwn ?? false,
                                onTap: () => context.push(
                                  RouteNames.messageThread(conv.id),
                                  extra: conv,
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
