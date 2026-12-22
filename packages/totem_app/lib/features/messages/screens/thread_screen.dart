import 'package:material_ui/material_ui.dart';

import 'package:go_router/go_router.dart';

import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';

import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/widgets/user_avatar.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import '../widgets/day_separator.dart';

class ThreadScreen extends StatelessWidget {
  const ThreadScreen({
    super.key,
    required this.conversationId,
    required this.conversation,
    this.sessionSlug,
  });

  final String conversationId;
  final ConversationSummarySchema conversation;
  final String? sessionSlug;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Column(
        children: [
          _ThreadHeader(conversation: conversation),
          Expanded(
            child: PrivateThreadContent(
              conversationId: conversationId,
              canSend: conversation.canSend,
              sessionSlug: sessionSlug,
              padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 20),
              itemSpacing: 19,
              footer: const DaySeparator(label: 'Today'),
            ),
          ),
        ],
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
