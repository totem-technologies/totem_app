import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';

part 'message_sync_provider.g.dart';

@Riverpod(keepAlive: true)
class MessageSync extends _$MessageSync with WidgetsBindingObserver {
  static const _interval = Duration(seconds: 60);
  static const _maxRetryDelayExponent = 5;
  static const _maxRetries = 5;

  Timer? _timer;
  int _retryAttempt = 0;
  bool? _foreground;
  bool _refreshRequested = false;
  bool _notificationRequested = false;
  bool _observing = false;
  bool _sessionActive = false;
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

    ref.listen(authControllerProvider, (_, next) {
      final nextAccount = next.status == AuthStatus.authenticated
          ? next.user?.slug.value
          : null;
      if (_accountSlug == nextAccount) return;
      _accountSlug = nextAccount;
      _visibleConversationId = null;
      _cancelTimer();
      _retryAttempt = 0;
      if (_foreground == true && nextAccount != null) refresh();
    });

    if (!_observing) {
      _observing = true;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
      WidgetsBinding.instance.addObserver(this);
      ref.onDispose(() {
        _sessionActive = false;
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
  }

  void setVisibleConversation(String? conversationId) {
    if (_visibleConversationId == conversationId) return;
    _visibleConversationId = conversationId;
    if (conversationId != null) refresh();
  }

  void clearVisibleConversation(String conversationId) {
    if (_visibleConversationId == conversationId) setVisibleConversation(null);
  }

  void setSessionActive(bool active) {
    if (!ref.mounted || _sessionActive == active) return;
    _sessionActive = active;
    _cancelTimer();
    if (active) {
      refresh();
    } else if (_foreground == true && _accountSlug != null) {
      _scheduleIfAllowed();
    }
  }

  Future<void> refresh({bool resetRetryBudget = true}) {
    if (!ref.mounted) return Future<void>.value();
    final pending = _outstanding;
    if (pending != null) {
      _refreshRequested = true;
      return pending;
    }
    if (resetRetryBudget) _resetRetryBackoff();
    _refreshRequested = true;
    _cancelTimer();

    final run = Future.microtask(_drain);
    final completion = run.whenComplete(() {
      _outstanding = null;
      if (ref.mounted &&
          _refreshRequested &&
          _timer == null &&
          _retryAttempt < _maxRetries &&
          (_foreground == true || _notificationRequested)) {
        return refresh();
      }
      if (ref.mounted && _foreground == true && _accountSlug != null) {
        _scheduleIfAllowed();
      }
    });
    _outstanding = completion;
    return completion;
  }

  Future<void> refreshFromNotification() {
    _notificationRequested = true;
    return refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _foreground == true;
    _foreground = state == AppLifecycleState.resumed;
    _cancelTimer();
    if (_foreground!) {
      if (!wasForeground) refresh();
    }
  }

  Future<void> _drain() async {
    while (_refreshRequested &&
        ref.mounted &&
        (_foreground == true || _notificationRequested)) {
      _refreshRequested = false;
      final allowBackground = _notificationRequested;
      _notificationRequested = false;
      final account = _accountSlug;
      if (account == null) continue;
      try {
        ref.read(inboxUnreadProvider(account));
        await ref.read(inboxUnreadProvider(account).notifier).refresh();
        if (!_isRequestCurrent(account, allowBackground: allowBackground)) {
          continue;
        }
        if (ref.read(inboxUnreadProvider(account)).error != null) {
          throw StateError('Inbox refresh failed');
        }
        final conversationId = _visibleConversationId;
        if (!_isRequestCurrent(account, allowBackground: allowBackground) ||
            conversationId == null) {
          _resetRetryBackoff();
          continue;
        }
        final thread = ref.read(threadProvider(conversationId).notifier);
        final conversation = await thread.refresh();
        if (!_isRequestCurrent(account, allowBackground: allowBackground) ||
            _visibleConversationId != conversationId) {
          continue;
        }
        if (conversation == null) continue;
        if (conversation.isUnread &&
            _foreground == true &&
            _isCurrent(account) &&
            _visibleConversationId == conversationId) {
          final acknowledged = await thread.acknowledgeRead();
          if (acknowledged &&
              _isCurrent(account) &&
              _visibleConversationId == conversationId) {
            await ref
                .read(inboxUnreadProvider(account).notifier)
                .markRead(conversationId);
          }
        }
        _resetRetryBackoff();
      } catch (_) {
        _scheduleRetry();
        break;
      }
    }
  }

  void _scheduleRetry() {
    if (!ref.mounted ||
        !_foreground! ||
        _accountSlug == null ||
        _timer != null ||
        _retryAttempt >= _maxRetries) {
      return;
    }
    final delay = Duration(
      seconds: 1 << (_retryAttempt++).clamp(0, _maxRetryDelayExponent),
    );
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(refresh(resetRetryBudget: false));
    });
  }

  void _resetRetryBackoff() {
    _retryAttempt = 0;
  }

  bool _isCurrent(String account) =>
      _isRequestCurrent(account, allowBackground: false);

  bool _isRequestCurrent(String account, {required bool allowBackground}) {
    if (!ref.mounted ||
        _accountSlug != account ||
        (_foreground != true && !allowBackground)) {
      return false;
    }
    return ref.read(authControllerProvider).user?.slug.value == account;
  }

  void _scheduleIfAllowed() {
    if (_sessionActive ||
        _timer != null ||
        !ref.mounted ||
        !_foreground! ||
        _accountSlug == null) {
      return;
    }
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
