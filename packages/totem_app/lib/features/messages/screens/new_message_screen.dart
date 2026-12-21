import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

class NewMessageScreen extends ConsumerStatefulWidget {
  const NewMessageScreen({super.key});

  @override
  ConsumerState<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends ConsumerState<NewMessageScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  static const _pageSize = 50;
  late Future<PagedRecipientSchema> _recipients;
  final _items = <RecipientSchema>[];
  int _count = 0;
  int _offset = 0;
  Object _requestOwner = Object();
  String? _accountSlug;
  bool _loadingMore = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _accountSlug = ref.read(authControllerProvider).user?.slug.value;
    _recipients = _loadRecipients();
  }

  Future<PagedRecipientSchema> _loadRecipients([String? search]) async {
    final requestOwner = _requestOwner = Object();
    final page = await ref
        .read(messagesRepositoryProvider)
        .getRecipients(
          search: search?.trim().isEmpty ?? true ? null : search,
          limit: _pageSize,
        );
    if (mounted && identical(requestOwner, _requestOwner)) {
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _count = page.count;
        _offset = page.items.length;
        _loadingMore = false;
      });
    }
    return page;
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _offset >= _count) return;
    final requestOwner = _requestOwner;
    setState(() => _loadingMore = true);
    try {
      final search = _searchController.text.trim();
      final page = await ref
          .read(messagesRepositoryProvider)
          .getRecipients(
            search: search.isEmpty ? null : search,
            limit: _pageSize,
            offset: _offset,
          );
      if (!mounted || !identical(requestOwner, _requestOwner)) return;
      setState(() {
        _items.addAll(page.items);
        _offset += page.items.length;
        _count = page.count;
      });
    } finally {
      if (mounted && identical(requestOwner, _requestOwner)) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _search(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() {
        _items.clear();
        _count = 0;
        _offset = 0;
        _recipients = _loadRecipients(value);
      });
    });
  }

  Future<void> _open(String slug) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final summary = await ref
          .read(messagesRepositoryProvider)
          .openConversation(slug);
      if (!mounted) return;
      final conversation = Conversation.fromApi(summary);
      context.pushReplacement(
        RouteNames.messageThread(conversation.id),
        extra: conversation,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open conversation.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    _requestOwner = Object();
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      final accountSlug = next.user?.slug.value;
      if (_accountSlug != accountSlug) {
        _accountSlug = accountSlug;
        _searchDebounce?.cancel();
        setState(() {
          _items.clear();
          _count = 0;
          _offset = 0;
          _recipients = _loadRecipients(_searchController.text);
        });
      }
    });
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
            child: Column(
              children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: const TotemIcon(
                          TotemIcons.arrowBack,
                          size: 18,
                          color: AppTheme.textHeading,
                        ),
                      ),
                      Text(
                        'New Message',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppTheme.textHeading,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 1, color: AppTheme.divider),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: 'Search people',
                filled: true,
                fillColor: AppTheme.fieldFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<PagedRecipientSchema>(
              future: _recipients,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load recipients.'),
                  );
                }
                final recipients = _items;
                if (recipients.isEmpty) {
                  return const Center(child: Text('No recipients found.'));
                }
                return ListView.builder(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
                  itemCount: recipients.length + (_offset < _count ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == recipients.length) {
                      return Center(
                        child: TextButton(
                          onPressed: _loadingMore ? null : _loadMore,
                          child: _loadingMore
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Load more'),
                        ),
                      );
                    }
                    final recipient = recipients[index];
                    final subtitle = recipient.recentSessionTitle;
                    return Material(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        enabled: !_opening && recipient.slug != null,
                        leading: UserAvatar.custom(
                          seed: recipient.profileAvatarSeed,
                          radius: 22,
                          borderWidth: 0,
                        ),
                        title: Text(recipient.name),
                        subtitle: subtitle == null ? null : Text(subtitle),
                        trailing: _opening
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: recipient.slug == null
                            ? null
                            : () => _open(recipient.slug!),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
