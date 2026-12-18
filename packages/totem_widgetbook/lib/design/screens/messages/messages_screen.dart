// Catalog-only copy of the main-tab Messages UI from
// packages/totem_app/lib/features/messages/screens/messages_screen.dart.
// Keep it in sync with the app; navigation calls are removed.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

import 'chat_card.dart';
import 'message_mocks.dart';
import 'message_search_field.dart';

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({
    super.key,
    this.selectedConversationId,
    this.onConversationTap,
    this.reserveBottomNavSpace = false,
    this.splitPane = false,
  });

  /// Split layout: highlights this conversation in the list.
  final String? selectedConversationId;

  /// Split layout: called when a conversation is tapped.
  final ValueChanged<Conversation>? onConversationTap;

  /// Split layout: keeps the list above the bottom tab bar, which the
  /// screen otherwise draws behind (the tab shell uses extendBody).
  final bool reserveBottomNavSpace;

  /// Split layout: the list pane sits on [AppTheme.surfaceCard] with a
  /// header divider line, and conversations are flat rows.
  final bool splitPane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final asyncConversations = ref.watch(conversationsProvider);

    return Scaffold(
      backgroundColor: splitPane ? AppTheme.surfaceCard : AppTheme.cream,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard,
              border: splitPane
                  ? const Border(
                      bottom: BorderSide(color: AppTheme.divider, width: 1),
                    )
                  : null,
            ),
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
                    Text(
                      'Messages',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppTheme.textHeading,
                        fontWeight: FontWeight.w600,
                        fontSize: 21,
                      ),
                    ),
                    InkWell(
                      onTap: () {},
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
            child: asyncConversations.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) =>
                  const Center(child: Text('Could not load messages.')),
              data: (conversations) => conversations.isEmpty
                  ? const _EmptyState()
                  : _ConversationList(
                      conversations: conversations,
                      selectedConversationId: selectedConversationId,
                      onConversationTap: onConversationTap,
                      reserveBottomNavSpace: reserveBottomNavSpace,
                      flatRows: splitPane,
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Column(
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
                  'Recommended Keepers for you',
                  style: TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            ...mockRecommendedKeepers.map(
              (k) => _KeeperCard(name: k.name, seed: k.seed),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeeperCard extends StatelessWidget {
  const _KeeperCard({required this.name, required this.seed});

  final String name;
  final String seed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
      child: Row(
        children: [
          UserAvatar.custom(seed: seed, radius: 24, borderWidth: 0),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                color: AppTheme.textHeading,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: AppTheme.messagePurpleLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Message',
              style: TextStyle(
                color: AppTheme.mauve,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({
    required this.conversations,
    this.selectedConversationId,
    this.onConversationTap,
    this.reserveBottomNavSpace = false,
    this.flatRows = false,
  });

  final List<Conversation> conversations;
  final String? selectedConversationId;
  final ValueChanged<Conversation>? onConversationTap;
  final bool reserveBottomNavSpace;
  final bool flatRows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        12,
        20,
        // With extendBody, the shell's bottom padding already includes the
        // tab bar height and the device safe area.
        reserveBottomNavSpace ? MediaQuery.paddingOf(context).bottom + 20 : 20,
      ),
      itemCount: conversations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final conv = conversations[index];
        final lastMsg = conv.lastMessage;
        final preview = lastMsg == null
            ? ''
            : lastMsg.isOwn
            ? 'You: ${lastMsg.text}'
            : lastMsg.text;

        return ChatCard(
          name: conv.peer.name.value ?? 'Unknown',
          lastMessage: preview,
          timestamp: conv.updatedAt,
          avatarSeed: conv.peer.profileAvatarSeed,
          unreadCount: conv.unreadCount,
          isOwnLastMessage: lastMsg?.isOwn ?? false,
          onTap: onConversationTap == null
              ? () {}
              : () => onConversationTap!(conv),
          selected: conv.id == selectedConversationId,
          flat: flatRows,
        );
      },
    );
  }
}
