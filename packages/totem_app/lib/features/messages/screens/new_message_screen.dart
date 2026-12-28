import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/features/messages/providers/recipients_provider.dart';
import 'package:totem_core/core/config/theme.dart';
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
  var _searchTerm = '';
  bool _opening = false;

  Future<void> _loadMore() =>
      ref.read(recipientsProvider(_searchTerm).notifier).loadNextPage();

  void _search(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() => _searchTerm = value.trim());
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
      context.pushReplacement(RouteNames.messageThread(summary.id));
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
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipients = ref.watch(recipientsProvider(_searchTerm));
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
            child: recipients.isLoading
                ? const Center(child: CircularProgressIndicator())
                : recipients.error != null && recipients.items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load recipients.'),
                        TextButton(
                          onPressed: _loadMore,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : recipients.items.isEmpty
                ? const Center(child: Text('No recipients found.'))
                : ListView.builder(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      8,
                      16,
                      24,
                    ),
                    itemCount:
                        recipients.items.length +
                        (recipients.items.length < recipients.count ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == recipients.items.length) {
                        return Center(
                          child: TextButton(
                            onPressed: recipients.isLoadingMore
                                ? null
                                : _loadMore,
                            child: recipients.isLoadingMore
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    recipients.error == null
                                        ? 'Load more'
                                        : 'Retry',
                                  ),
                          ),
                        );
                      }
                      final recipient = recipients.items[index];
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
                  ),
          ),
        ],
      ),
    );
  }
}
