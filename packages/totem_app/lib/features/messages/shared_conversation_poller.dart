import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';

class SharedConversationPoller extends ConsumerStatefulWidget {
  const SharedConversationPoller({
    required this.child,
    this.conversationId,
    super.key,
  });

  final Widget child;
  final String? conversationId;

  @override
  ConsumerState<SharedConversationPoller> createState() =>
      _SharedConversationPollerState();
}

class _SharedConversationPollerState
    extends ConsumerState<SharedConversationPoller>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _foreground = true;
  bool _authenticated = false;
  String? _userSlug;
  bool _polling = false;
  bool _entryPollScheduled = false;
  ProviderSubscription<AuthState>? _authSubscription;
  final _inboxPollingOwner = Object();
  String? _inboxPollingAccount;
  void Function()? _stopInboxPollingLease;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final auth = ref.read(authControllerProvider);
    _authenticated = auth.status == AuthStatus.authenticated;
    _userSlug = auth.user?.slug.value;
    _authSubscription = ref.listenManual(authControllerProvider, (
      previous,
      next,
    ) {
      final authenticated = next.status == AuthStatus.authenticated;
      final userSlug = next.user?.slug.value;
      final accountChanged =
          _authenticated &&
          authenticated &&
          (_userSlug == null || userSlug == null || _userSlug != userSlug);
      if (_authenticated && (!authenticated || accountChanged)) {
        final id = widget.conversationId;
        if (id != null) ref.read(threadProvider(id).notifier).clear();
      }
      final id = widget.conversationId;
      if (accountChanged) {
        if (_userSlug != null) {
          unawaited(
            ref.read(inboxUnreadProvider(_userSlug!).notifier).refresh(),
          );
        }
        if (id != null) ref.invalidate(threadProvider(id));
      }
      _authenticated = authenticated;
      _userSlug = userSlug;
      _restartTimer();
      if (authenticated) unawaited(_poll());
    });
    _foreground =
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.detached;
    _restartTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entryPollScheduled || widget.conversationId == null) return;
    _entryPollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_poll());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _restartTimer();
    if (_foreground) unawaited(_poll());
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void didUpdateWidget(covariant SharedConversationPoller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    _syncInboxPolling();
    if (!_foreground || !_authenticated) return;

    final interval = widget.conversationId == null
        ? const Duration(seconds: 60)
        : const Duration(seconds: 10);
    _timer = Timer.periodic(interval, (_) => unawaited(_poll()));
  }

  void _syncInboxPolling() {
    final account =
        widget.conversationId == null && _foreground && _authenticated
        ? _userSlug
        : null;
    if (_inboxPollingAccount == account) return;
    _inboxPollingAccount = account;
    _stopInboxPollingLease?.call();
    _stopInboxPollingLease = null;
    if (account != null) {
      _stopInboxPollingLease = ref
          .read(inboxUnreadProvider(account).notifier)
          .startPolling(_inboxPollingOwner, const Duration(seconds: 60));
    }
  }

  Future<void> _poll() async {
    if (!_foreground || !_authenticated || !mounted || _polling) return;
    if (widget.conversationId != null &&
        (ModalRoute.of(context)?.isCurrent != true || !mounted)) {
      return;
    }
    _polling = true;
    try {
      final id = widget.conversationId;
      final account = _userSlug;
      if (id == null) {
        if (account != null) {
          await ref.read(inboxUnreadProvider(account).notifier).refresh();
        }
        return;
      }
      await ref.read(threadProvider(id).notifier).refresh();
      if (!_isCurrentVisibleThread(account, id)) return;
      await ref.read(threadProvider(id).notifier).acknowledgeRead();
      if (_isCurrentVisibleThread(account, id)) {
        await ref.read(inboxUnreadProvider(account!).notifier).refresh();
      }
    } catch (_) {
      // The providers retain their current state and the next poll retries.
    } finally {
      _polling = false;
    }
  }

  bool _isCurrentVisibleThread(String? account, String id) =>
      _isVisibleThread && _userSlug == account && widget.conversationId == id;

  bool get _isVisibleThread =>
      mounted &&
      _foreground &&
      _authenticated &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _authSubscription?.close();
    _authSubscription = null;
    _stopInboxPollingLease?.call();
    _stopInboxPollingLease = null;
    _inboxPollingAccount = null;
    super.dispose();
  }
}
