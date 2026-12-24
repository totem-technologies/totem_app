import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/shared/totem_icons.dart';

class ActionBarChatButton extends ConsumerWidget {
  const ActionBarChatButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isChatOpen = ref.watch(sessionChatSelectedProvider);
    final everyoneUnread = ref.watch(
      sessionPresentationProvider.select((state) => state.everyoneUnread),
    );
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    final directUnread = accountSlug == null
        ? 0
        : ref.watch(inboxUnreadProvider(accountSlug)).totalUnreadCount;

    return ActionBarTooltip(
      message: '${isChatOpen ? 'Close' : 'Open'} chat (C)',
      child: ActionBarButton(
        semanticsLabel: 'Chat',
        role: ActionBarButtonRole.sheet(open: isChatOpen),
        onPressed: () {
          final presentation = ref.read(sessionPresentationProvider.notifier);
          if (isChatOpen) {
            presentation.closePanel(expectedPanel: SessionPanel.chat);
          } else if (directUnread > 0) {
            presentation.openDirectChat();
          } else {
            presentation
              ..markEveryoneRead()
              ..openPanel(SessionPanel.chat);
          }
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const TotemIcon(TotemIcons.chat),
            if (everyoneUnread || directUnread > 0)
              Container(
                height: 4,
                width: 4,
                decoration: const BoxDecoration(
                  color: AppTheme.green,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
