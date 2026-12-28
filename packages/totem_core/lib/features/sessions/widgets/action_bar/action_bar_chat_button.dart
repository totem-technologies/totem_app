import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/sessions/providers/session_direct_chat_provider.dart';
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
  static const _maxSeenMessageIds = 256;

  final _notificationController = NotificationController();
  final _seenMessageIds = <String>{};
  String? _notificationAccountSlug;
  bool _inboxInitialized = false;

  @override
  void dispose() {
    _notificationController.dispose();
    super.dispose();
  }

  void _showNotification({
    required String title,
    required String message,
    required VoidCallback onTap,
  }) {
    _notificationController.showTimed(
      context,
      icon: TotemIcons.chat,
      title: title,
      message: message,
      onTap: onTap,
    );
  }

  void _rememberMessage(String messageKey) {
    _seenMessageIds.add(messageKey);
    if (_seenMessageIds.length > _maxSeenMessageIds) {
      _seenMessageIds.remove(_seenMessageIds.first);
    }
  }

  void _resetDirectMessageState() {
    _inboxInitialized = false;
    _seenMessageIds.removeWhere(
      (messageKey) => messageKey.startsWith('direct:'),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notificationController.dismissAll(immediate: true);
    });
  }

  bool _shouldNotify(
    String messageKey, {
    required bool incoming,
    required bool visible,
  }) {
    if (_seenMessageIds.contains(messageKey)) return false;
    _rememberMessage(messageKey);
    return incoming && !visible;
  }

  @override
  Widget build(BuildContext context) {
    final sessionSlug = ref.watch(sessionScopeProvider)?.sessionSlug ?? '';
    final directChatProvider = sessionDirectChatProvider(sessionSlug);
    final isChatOpen = ref.watch(sessionChatSelectedProvider);
    final everyoneUnread = ref.watch(
      sessionPresentationProvider.select((state) => state.everyoneUnread),
    );
    final accountSlug = ref.watch(
      authControllerProvider.select((auth) => auth.user?.slug.value),
    );
    if (_notificationAccountSlug != accountSlug) {
      _notificationAccountSlug = accountSlug;
      _resetDirectMessageState();
    }
    final directUnread = accountSlug == null
        ? 0
        : ref.watch(inboxUnreadProvider(accountSlug)).totalUnreadCount;
    ref.listen(sessionMessagesProvider, (previous, next) {
      final nextKeys = {
        for (final message in next)
          'everyone:${message.senderIdentity}:${message.id}': message,
      };
      if (previous == null) {
        nextKeys.keys.forEach(_rememberMessage);
        return;
      }
      final previousKeys = {
        for (final message in previous)
          'everyone:${message.senderIdentity}:${message.id}',
      };
      final currentPresentation = ref.read(sessionPresentationProvider);
      final chatOpen = ref.read(sessionChatSelectedProvider);
      for (final entry in nextKeys.entries) {
        if (previousKeys.contains(entry.key)) continue;
        final message = entry.value;
        final visible = chatOpen && !currentPresentation.directChatMode;
        if (!_shouldNotify(
          entry.key,
          incoming: !message.sender,
          visible: visible,
        )) {
          continue;
        }
        _showNotification(
          title: 'New message from Keeper',
          message: message.message,
          onTap: () {
            ref.read(sessionPresentationProvider.notifier)
              ..setDirectChatMode(false)
              ..markEveryoneRead()
              ..openPanel(SessionPanel.chat);
          },
        );
      }
    });

    if (accountSlug != null) {
      ref.listen(inboxUnreadProvider(accountSlug), (previous, next) {
        if (!_inboxInitialized) {
          if (next.loading || next.loadingMore) return;
          _inboxInitialized = true;
          for (final item in next.items) {
            final message = item.lastMessage;
            if (message != null) {
              _rememberMessage('direct:${item.id}:${message.id}');
            }
          }
          return;
        }
        for (final item in next.items) {
          final message = item.lastMessage;
          if (message == null || !item.isUnread) continue;
          final currentPresentation = ref.read(sessionPresentationProvider);
          final visible =
              ref.read(sessionChatSelectedProvider) &&
              currentPresentation.directChatMode &&
              ref.read(directChatProvider).conversationId == item.id;
          final localSlug = ref.read(authControllerProvider).user?.slug.value;
          if (!_shouldNotify(
            'direct:${item.id}:${message.id}',
            incoming: message.senderId != localSlug,
            visible: visible,
          )) {
            continue;
          }
          _showNotification(
            title: 'New direct message from ${item.peer.name}',
            message: message.text ?? '',
            onTap: () {
              if (ref.read(authControllerProvider).user?.slug.value !=
                  accountSlug) {
                return;
              }
              ref.read(directChatProvider.notifier).selectConversation(item.id);
              ref
                  .read(sessionPresentationProvider.notifier)
                  .rememberDirectConversation(accountSlug, item.id);
              ref.read(sessionPresentationProvider.notifier).openDirectChat();
            },
          );
        }
      });
    }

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
