import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:go_router/go_router.dart';

import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';

import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';
import 'package:totem_core/features/messages/providers/message_conversation_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';

import '../widgets/day_separator.dart';

class ThreadScreen extends ConsumerStatefulWidget {
  const ThreadScreen({
    super.key,
    required this.conversationId,
    this.sessionSlug,
  });

  final String conversationId;
  final String? sessionSlug;

  @override
  ConsumerState<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends ConsumerState<ThreadScreen> {
  MessageSync? _messageSync;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reportVisibility();
  }

  @override
  void didUpdateWidget(covariant ThreadScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _reportVisibility();
    }
  }

  @override
  void dispose() {
    _messageSync?.clearVisibleConversation(widget.conversationId);
    super.dispose();
  }

  void _reportVisibility() {
    final conversationId = widget.conversationId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.conversationId != conversationId) return;
      final messageSync = ref.read(messageSyncProvider.notifier);
      _messageSync = messageSync;
      if (ModalRoute.of(context)?.isCurrent == true) {
        messageSync.setVisibleConversation(conversationId);
      } else {
        messageSync.clearVisibleConversation(conversationId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final conversation = ref.watch(
      messageConversationProvider(widget.conversationId),
    );
    return conversation.when(
      skipLoadingOnReload: false,
      loading: () => const Scaffold(
        backgroundColor: AppTheme.cream,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        backgroundColor: AppTheme.cream,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load conversation.'),
              TextButton(
                onPressed: () => ref.invalidate(
                  messageConversationProvider(widget.conversationId),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (conversation) => Scaffold(
        backgroundColor: AppTheme.cream,
        body: Column(
          children: [
            _ThreadHeader(conversation: conversation),
            Expanded(
              child: PrivateThreadContent(
                conversationId: widget.conversationId,
                canSend: conversation.canSend,
                sessionSlug: widget.sessionSlug,
                padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 20),
                itemSpacing: 19,
                footer: const DaySeparator(label: 'Today'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({required this.conversation});

  final ConversationSummarySchema conversation;

  @override
  Widget build(BuildContext context) {
    final peer = conversation.peer;
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      color: AppTheme.surfaceCard,
      padding: EdgeInsetsDirectional.only(top: topPadding),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => context.pop(),
                child: const TotemIcon(
                  TotemIcons.arrowBack,
                  size: 18,
                  color: AppTheme.textHeading,
                ),
              ),
              const SizedBox(width: 10),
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
