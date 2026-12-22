import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

part 'message_sync_provider.g.dart';

@Riverpod(keepAlive: true, dependencies: [currentSessionState])
class MessageSync extends _$MessageSync with WidgetsBindingObserver {
  static const _interval = Duration(seconds: 60);

  Timer? _timer;
  bool? _foreground;
  bool _refreshRequested = false;
  bool _observing = false;
  String? _accountSlug;
  String? _visibleConversationId;
  Future<void>? _outstanding;

  @override
  void build() {
    final auth = ref.read(authControllerProvider);
    final account = auth.status == AuthStatus.authenticated
        ? auth.user?.slug.value
        : null;
    _accountSlug = account;
    final session = ref.read(currentSessionStateProvider);
    ref.listen(authControllerProvider, (_, next) {
      final nextAccount = next.status == AuthStatus.authenticated
          ? next.user?.slug.value
          : null;
      if (_accountSlug == nextAccount) return;
      _accountSlug = nextAccount;
      _visibleConversationId = null;
      _cancelTimer();
      if (_foreground == true && nextAccount != null) refresh();
    });
    ref.listen(currentSessionStateProvider, (previous, next) {
      _cancelTimer();
      if (_sessionConnectionChanged(previous, next)) refresh();
      _scheduleIfAllowed();
    });

    if (!_observing) {
      _observing = true;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
      WidgetsBinding.instance.addObserver(this);
      ref.onDispose(() {
        _observing = false;
        WidgetsBinding.instance.removeObserver(this);
        _cancelTimer();
        _refreshRequested = false;
      });
    }

    if (account != null && _foreground!) {
      scheduleMicrotask(() {
        if (ref.mounted && _accountSlug == account) refresh();
      });
    }
    if (_foreground! && account != null && !_sessionBlocksTimer(session)) {
      _schedule();
    } else {
      _cancelTimer();
    }
  }

  void setVisibleConversation(String? conversationId) {
    if (_visibleConversationId == conversationId) return;
    _visibleConversationId = conversationId;
    if (conversationId != null) refresh();
  }

  Future<void> refresh() {
    if (!ref.mounted) return Future<void>.value();
    _refreshRequested = true;
    _cancelTimer();
    final pending = _outstanding;
    if (pending != null) return pending;

    final run = _drain();
    _outstanding = run;
    return run.whenComplete(() {
      if (identical(_outstanding, run)) _outstanding = null;
      if (ref.mounted && _foreground == true && _accountSlug != null) {
        _scheduleIfAllowed();
      }
    });
  }

  Future<void> refreshFromNotification() {
    if (_sessionBlocksTimer(ref.read(currentSessionStateProvider))) {
      return Future<void>.value();
    }
    return refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _foreground == true;
    _foreground = state == AppLifecycleState.resumed;
    _cancelTimer();
    if (_foreground!) {
      if (!wasForeground) refresh();
      _scheduleIfAllowed();
    }
  }

  Future<void> _drain() async {
    while (_refreshRequested && ref.mounted && _foreground == true) {
      _refreshRequested = false;
      final account = _accountSlug;
      if (account == null) continue;
      try {
        ref.read(inboxUnreadProvider(account));
        await ref
            .read(inboxUnreadProvider(account).notifier)
            .refresh(force: true);
        final conversationId = _visibleConversationId;
        if (!_isCurrent(account) || conversationId == null) continue;
        await ref.read(threadProvider(conversationId).notifier).refresh();
        if (_isCurrent(account) &&
            _visibleConversationId == conversationId &&
            _foreground == true) {
          await ref
              .read(threadProvider(conversationId).notifier)
              .acknowledgeRead();
        }
      } catch (_) {
        // The next explicit trigger or foreground timer retries failed requests.
      }
    }
  }

  bool _isCurrent(String account) =>
      ref.mounted &&
      _foreground == true &&
      _accountSlug == account &&
      ref.read(authControllerProvider).user?.slug.value == account;

  bool _sessionConnectionChanged(
    SessionRoomState? previous,
    SessionRoomState? next,
  ) =>
      (previous == null) != (next == null) ||
      previous?.connection.state != next?.connection.state ||
      previous?.connection.isReconnecting != next?.connection.isReconnecting;

  bool _sessionBlocksTimer(SessionRoomState? session) =>
      session != null &&
      (session.connection.state == RoomConnectionState.connecting ||
          session.connection.state == RoomConnectionState.connected ||
          session.connection.isReconnecting);

  void _scheduleIfAllowed() {
    if (_sessionBlocksTimer(ref.read(currentSessionStateProvider))) return;
    _schedule();
  }

  void _schedule() {
    if (_timer != null ||
        !ref.mounted ||
        !_foreground! ||
        _accountSlug == null) {
      return;
    }
    if (_sessionBlocksTimer(ref.read(currentSessionStateProvider))) return;
    _timer = Timer(_interval, () {
      _timer = null;
      unawaited(refresh());
    });
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }
}
