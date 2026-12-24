// Catalog-only copy of the main-tab Messages UI from
// packages/totem_app/lib/features/messages/screens/thread_screen.dart.
// Keep it in sync with the app; navigation calls are removed.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/user_avatar.dart';

import 'day_separator.dart';
import 'message_bubble.dart';
import 'message_input_bar.dart';

class ThreadScreen extends ConsumerWidget {
  const ThreadScreen({
    super.key,
    required this.conversationId,
    required this.conversation,
    this.showBackButton = true,
    this.showHeaderDivider = false,
  });

  final String conversationId;
  final ConversationSummarySchema conversation;

  /// Split layout: the list stays visible on the left, so no back arrow.
  final bool showBackButton;

  /// Split layout: draws a divider line under the header.
  final bool showHeaderDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncMessages = ref.watch(threadProvider(conversationId));

    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Column(
        children: [
          _ThreadHeader(
            conversation: conversation,
            showBackButton: showBackButton,
            showDivider: showHeaderDivider,
          ),
          Expanded(
            child: asyncMessages.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) =>
                  const Center(child: Text('Could not load messages.')),
              data: (messages) => _MessageList(messages: messages),
            ),
          ),
          MessageInputBar(
            onSend: (text) async {
              await ref
                  .read(threadProvider(conversationId).notifier)
                  .send(text);
              return true;
            },
          ),
        ],
      ),
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.messages});

  final List<MessageSchema> messages;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 20),
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return const DaySeparator(label: 'Today');
        }
        final msg = messages[index];
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 19),
          child: MessageBubble(
            text: msg.text ?? 'This message is unavailable.',
            timestamp: DateFormat.jm().format(msg.sentAt),
            isOwn: msg.senderId == 'me',
          ),
        );
      },
    );
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({
    required this.conversation,
    required this.showBackButton,
    required this.showDivider,
  });

  final ConversationSummarySchema conversation;
  final bool showBackButton;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final peer = conversation.peer;
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        border: showDivider
            ? const Border(
                bottom: BorderSide(color: AppTheme.divider, width: 1),
              )
            : null,
      ),
      padding: EdgeInsetsDirectional.only(top: topPadding),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
          child: Row(
            children: [
              if (showBackButton) ...[
                GestureDetector(
                  onTap: () {},
                  child: const TotemIcon(
                    TotemIcons.arrowBack,
                    size: 18,
                    color: AppTheme.textHeading,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              UserAvatar.custom(
                seed: peer.profileAvatarSeed,
                radius: 23,
                borderWidth: 0,
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  peer.name,
                  style: const TextStyle(
                    color: AppTheme.textHeading,
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const Text(
                '⋮',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
