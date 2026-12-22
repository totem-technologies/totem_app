import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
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

class _ActionBarChatButtonState extends ConsumerState<ActionBarChatButton>
    with WidgetsBindingObserver {
  static const _inboxPollInterval = Duration(seconds: 10);

  String? _pollingAccount;
  bool _inboxPollingActive = false;

  final _inboxPollingOwner = Object();
  void Function()? _releaseInboxPolling;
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startInboxPolling();
    } else {
      _stopInboxPolling(clearAccount: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopInboxPolling();
    _notificationController.dispose();
    super.dispose();
  }

  void _syncInboxPolling(String? accountSlug, bool enabled) {
    final nextAccount = enabled ? accountSlug : null;
    if (_pollingAccount == nextAccount) return;
    _stopInboxPolling();
    _pollingAccount = nextAccount;
    _startInboxPolling();
  }

  void _startInboxPolling() {
    final account = _pollingAccount;
    if (!mounted ||
        account == null ||
        _inboxPollingActive ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _inboxPollingActive = true;
    final notifier = ref.read(inboxUnreadProvider(account).notifier);
    _releaseInboxPolling = notifier.startPolling(
      _inboxPollingOwner,
      _inboxPollInterval,
    );
  }

  void _stopInboxPolling({bool clearAccount = true}) {
    _releaseInboxPolling?.call();
    _releaseInboxPolling = null;
    _inboxPollingActive = false;
    if (clearAccount) _pollingAccount = null;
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
    ref.watch(
      currentSessionEventProvider.select(
        (event) =>
            event?.canMessageKeeperOrDefault == true ||
            event?.canMessageParticipantsOrDefault == true,
      ),
    );

    final serverUnreadCount = accountSlug == null
        ? 0
        : ref.watch(inboxUnreadProvider(accountSlug)).totalUnreadCount;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final latestAuth = ref.read(authControllerProvider);
      final latestAccountSlug = latestAuth.user?.slug.value;
      final latestEvent = ref.read(currentSessionEventProvider);
      final canMessage =
          latestEvent?.canMessageKeeperOrDefault == true ||
          latestEvent?.canMessageParticipantsOrDefault == true;
      _syncInboxPolling(
        latestAccountSlug,
        latestAuth.status == AuthStatus.authenticated &&
            latestAccountSlug != null &&
            canMessage,
      );
    });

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
