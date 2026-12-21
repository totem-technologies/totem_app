import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'inbox_unread_provider.g.dart';

@riverpod
class InboxUnread extends _$InboxUnread {
  Future<void>? _refreshing;
  Object? _refreshIdentity;
  bool _accountActive = false;
  bool _refreshAgain = false;
  int _lastUnreadCount = 0;
  final Map<Object, Duration> _pollingOwners = {};
  Timer? _pollTimer;
  void Function()? _closePollKeepAlive;

  @override
  int build(String accountSlug) {
    final authAccount = ref.watch(
      authControllerProvider.select(
        (auth) => (
          authenticated: auth.status == AuthStatus.authenticated,
          slug: auth.user?.slug.value,
        ),
      ),
    );
    final accountActive =
        authAccount.authenticated && authAccount.slug == accountSlug;
    if (accountActive != _accountActive) {
      _refreshIdentity = null;
      _refreshing = null;
      _refreshAgain = false;
      _accountActive = accountActive;
      if (!accountActive) {
        _lastUnreadCount = 0;
        _pollingOwners.clear();
        _stopPollTimer();
        _closePollKeepAlive?.call();
        _closePollKeepAlive = null;
      }
    }
    ref.onDispose(() {
      _refreshIdentity = null;
      _refreshing = null;
      _refreshAgain = false;
      _stopPollTimer();
    });
    return _lastUnreadCount;
  }

  void Function() startPolling(Object owner, Duration interval) {
    if (!_isCurrentAccount) return () {};
    final wasEmpty = _pollingOwners.isEmpty;
    _pollingOwners[owner] = interval;
    _closePollKeepAlive ??= ref.keepAlive().close;
    _restartPollTimer();
    if (wasEmpty) unawaited(refresh().catchError((Object _) {}));
    return () => stopPolling(owner);
  }

  void stopPolling(Object owner) {
    _pollingOwners.remove(owner);
    if (_pollingOwners.isEmpty) {
      _stopPollTimer();
      _closePollKeepAlive?.call();
      _closePollKeepAlive = null;
    } else {
      _restartPollTimer();
    }
  }

  void _restartPollTimer() {
    _pollTimer?.cancel();
    if (_pollingOwners.isEmpty || !_isCurrentAccount) return;
    final interval = _pollingOwners.values.reduce(
      (first, second) => first < second ? first : second,
    );
    _pollTimer = Timer.periodic(interval, (_) {
      unawaited(refresh().catchError((Object _) {}));
    });
  }

  void _stopPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> refresh({bool force = false}) {
    if (!_isCurrentAccount) return Future.value();
    final current = _refreshing;
    if (current != null) {
      if (force) _refreshAgain = true;
      return current;
    }
    final identity = Object();
    _refreshIdentity = identity;
    return _refreshing = _load(identity);
  }

  bool get _isCurrentAccount {
    final auth = ref.read(authControllerProvider);
    return _accountActive &&
        auth.status == AuthStatus.authenticated &&
        auth.user?.slug.value == accountSlug;
  }

  Future<void> _load(Object identity) async {
    final keepAlive = ref.keepAlive();
    try {
      do {
        _refreshAgain = false;
        final inbox = await ref.read(messagesRepositoryProvider).getInbox();
        if (ref.mounted &&
            identical(identity, _refreshIdentity) &&
            _isCurrentAccount) {
          _lastUnreadCount = inbox.totalUnreadCount;
          state = _lastUnreadCount;
        }
      } while (_refreshAgain &&
          identical(identity, _refreshIdentity) &&
          _isCurrentAccount);
    } finally {
      keepAlive.close();
      if (identical(identity, _refreshIdentity)) {
        _refreshIdentity = null;
        _refreshing = null;
      }
    }
  }
}
