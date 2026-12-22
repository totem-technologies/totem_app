import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart'
    show SessionChatMessage;
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/notifications.dart';

class ActionBarChatButton extends ConsumerStatefulWidget {
  const ActionBarChatButton({super.key});

  @override
  ConsumerState<ActionBarChatButton> createState() =>
      _ActionBarChatButtonState();
}

class _ActionBarChatButtonState extends ConsumerState<ActionBarChatButton> {
  final _notificationController = NotificationController();
  NotificationRequest? _notification;
  SessionChatMessage? _announcedMessage;

  String _notificationTitle(SessionChatMessage message) {
    final participant = message.participant;
    final keeperIdentity = ref
        .read(currentSessionStateProvider)
        ?.roomState
        .keeper;
    final isFromKeeper =
        message.isEveryoneThread ||
        (keeperIdentity != null &&
            keeperIdentity.isNotEmpty &&
            participant?.identity == keeperIdentity);
    if (isFromKeeper) return 'New message from Keeper';

    final name = participant?.name;
    return 'New message from ${name != null && name.isNotEmpty ? name : 'someone'}';
  }

  String? _localIdentity() {
    final user = ref.read(authControllerProvider).user;
    return sessionChatLocalIdentity(
      roomIdentity: ref.read(localParticipantIdentityProvider),
      userSlug: user?.slug.value,
      userEmail: user?.email,
    );
  }

  @override
  void dispose() {
    _notificationController.dispose();
    super.dispose();
  }

  void _toggleChat({required bool fromUnread, String? thread}) {
    if (!mounted) return;
    _notification?.dismissActive();

    if (fromUnread) {
      ref.read(sessionChatThreadTargetProvider.notifier).target = thread;
    }

    final chat = ref.read(sessionPresentationProvider.notifier);
    if (fromUnread || !ref.read(sessionChatSelectedProvider)) {
      chat.openPanel(SessionPanel.chat);
    } else {
      chat.closePanel(expectedPanel: SessionPanel.chat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isChatOpen = ref.watch(sessionChatSelectedProvider);
    final visibleThread = ref.watch(sessionChatThreadTargetProvider);
    final hasUnreadThreads = ref.watch(
      sessionChatUnreadThreadsProvider.select((threads) => threads.isNotEmpty),
    );
    final auth = ref.watch(authControllerProvider);
    final accountSlug = auth.user?.slug.value;

    final serverUnreadCount = accountSlug == null
        ? 0
        : ref.watch(inboxUnreadProvider(accountSlug)).totalUnreadCount;

    ref.listen(sessionMessagesProvider, (previous, next) {
      if (!mounted) return;
      final local = _localIdentity();
      final unread = ref.read(sessionChatUnreadThreadsProvider.notifier);
      if (previous != null) {
        final remaining = next.toSet();
        for (final message in previous) {
          if (remaining.contains(message)) continue;
          unread.removeMessage(message.threadTargetFor(local), message);
          if (identical(_announcedMessage, message)) {
            _notification?.dismissActive();
            _announcedMessage = null;
          }
        }
      }
      if (next.isEmpty) return;
      final message = next.last;
      if (message.sender || (previous?.contains(message) ?? false)) return;
      final thread = message.threadTargetFor(local);
      // Only the thread on screen is already "read"; anything else still
      // needs to be announced even while the panel is open.
      if (isChatOpen && thread == visibleThread) return;
      _notification?.dismissActive();
      _announcedMessage = message;
      _notification = _notificationController.showTimed(
        context,
        icon: TotemIcons.chat,
        title: _notificationTitle(message),
        message: message.message,
        onTap: () {
          _toggleChat(thread: thread, fromUnread: true);
        },
      );
      unread.markUnread(thread, message: message);
    });

    return ActionBarTooltip(
      message: '${isChatOpen ? 'Close' : 'Open'} chat (C)',
      child: ActionBarButton(
        semanticsLabel: 'Chat',
        role: ActionBarButtonRole.sheet(open: isChatOpen),
        onPressed: () {
          final latestUnread = ref
              .read(sessionChatUnreadThreadsProvider.notifier)
              .latestUnreadThread;
          _toggleChat(
            thread: latestUnread?.thread,
            fromUnread: latestUnread != null,
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const TotemIcon(TotemIcons.chat),
            if (hasUnreadThreads || serverUnreadCount > 0)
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
