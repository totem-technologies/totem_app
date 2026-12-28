import 'package:material_ui/material_ui.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/widgets/user_avatar.dart';

class ChatCard extends StatelessWidget {
  const ChatCard({
    super.key,
    required this.name,
    required this.lastMessage,
    required this.timestamp,
    required this.avatarSeed,
    this.isUnread = false,
    this.isOwnLastMessage = false,
    this.onTap,
  });

  final String name;
  final String lastMessage;
  final DateTime timestamp;
  final String? avatarSeed;
  final bool isUnread;
  final bool isOwnLastMessage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final timestampLabel = timeago.format(timestamp, allowFromNow: true);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            UserAvatar.custom(seed: avatarSeed, radius: 22, borderWidth: 0),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: AppTheme.textHeading,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        timestampLabel,
                        style: TextStyle(
                          color: isUnread
                              ? AppTheme.messagePurple
                              : AppTheme.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isUnread
                                ? AppTheme.textHeading
                                : isOwnLastMessage
                                ? AppTheme.textMuted
                                : AppTheme.messageReceivedText,
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      if (isUnread) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppTheme.messagePurple,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
