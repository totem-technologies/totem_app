import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/config/theme.dart';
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
  List<SessionChatMessage> _pendingMessages = const [];

  void _dismissNotification(
    NotificationRequest? notification, {
    bool immediately = false,
  }) {
    if (notification == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (immediately) {
        notification.dismissImmediately();
      } else {
        notification.dismissActive();
      }
    });
  }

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
    _pendingMessages = const [];
    _dismissNotification(_notification);

    if (fromUnread) {
      ref.read(sessionChatThreadTargetProvider.notifier).selectThread(thread);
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

    ref.listen(sessionScopeProvider, (previous, next) {
      if (previous == next) return;
      _pendingMessages = const [];
      _dismissNotification(_notification, immediately: true);
      _announcedMessage = null;
    });

    ref.listen(sessionMessagesProvider, (previous, next) {
      if (!mounted) return;
      final remaining = next.toSet();
      if (_pendingMessages.any((message) => !remaining.contains(message))) {
        _pendingMessages = _pendingMessages
            .where(remaining.contains)
            .toList(growable: false);
      }
      if (previous != null) {
        for (final message in previous) {
          if (!remaining.contains(message) &&
              identical(_announcedMessage, message)) {
            final notification = _notification;
            _notification = null;
            _announcedMessage = null;
            _pendingMessages = const [];
            _dismissNotification(notification, immediately: true);
          }
        }
      }

      final previousMessages =
          previous?.toSet() ?? const <SessionChatMessage>{};
      final localIdentity = _localIdentity();
      final candidates = next
          .where((message) {
            if (message.sender || previousMessages.contains(message)) {
              return false;
            }
            final thread = message.threadTargetFor(localIdentity);
            return !isChatOpen || thread != visibleThread;
          })
          .toList(growable: false);
      if (candidates.isEmpty) return;

      _pendingMessages = candidates;
      final session = ref.read(sessionScopeProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(_pendingMessages, candidates)) return;
        _pendingMessages = const [];
        if (ref.read(sessionScopeProvider) != session) return;

        final currentMessages = ref.read(sessionMessagesProvider).toSet();
        final currentChatOpen = ref.read(sessionChatSelectedProvider);
        final currentThread = ref.read(sessionChatThreadTargetProvider);
        SessionChatMessage? message;
        for (final candidate in candidates.reversed) {
          final thread = candidate.threadTargetFor(_localIdentity());
          if (currentMessages.contains(candidate) &&
              (!currentChatOpen || thread != currentThread)) {
            message = candidate;
            break;
          }
        }
        if (message == null) return;

        _notification?.dismissImmediately();
        final thread = message.threadTargetFor(_localIdentity());
        _announcedMessage = message;
        _notification = _notificationController.showTimed(
          context,
          icon: TotemIcons.chat,
          title: _notificationTitle(message),
          message: message.message,
          onTap: () => _toggleChat(thread: thread, fromUnread: true),
        );
      });
    });

    return ActionBarTooltip(
      message: '${isChatOpen ? 'Close' : 'Open'} chat (C)',
      child: ActionBarButton(
        semanticsLabel: 'Chat',
        role: ActionBarButtonRole.sheet(open: isChatOpen),
        onPressed: () {
          final latestUnread = ref.read(latestUnreadSessionChatThreadProvider);
          _toggleChat(
            thread: latestUnread?.thread,
            fromUnread: latestUnread != null,
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const TotemIcon(TotemIcons.chat),
            if (hasUnreadThreads)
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
