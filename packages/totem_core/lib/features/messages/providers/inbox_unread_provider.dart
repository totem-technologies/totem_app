import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'inbox_unread_provider.g.dart';

class InboxState {
  const InboxState({
    this.items = const [],
    this.count = 0,
    this.totalUnreadCount = 0,
    this.page = 0,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<ConversationSummarySchema> items;
  final int count;
  final int totalUnreadCount;
  final int page;
  final bool loading;
  final bool loadingMore;
  final Object? error;
  bool get hasMore => page * 50 < count;

  InboxState copyWith({
    List<ConversationSummarySchema>? items,
    int? count,
    int? totalUnreadCount,
    int? page,
    bool? loading,
    bool? loadingMore,
    Object? error,
    bool clearError = false,
  }) => InboxState(
    items: items ?? this.items,
    count: count ?? this.count,
    totalUnreadCount: totalUnreadCount ?? this.totalUnreadCount,
    page: page ?? this.page,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : error ?? this.error,
  );
}

@riverpod
class InboxUnread extends _$InboxUnread {
  static const pageSize = 50;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _accountActive = false;
  bool Function()? _isBuildActive;
  final Map<Object, Duration> _pollingOwners = {};
  Timer? _pollTimer;
  void Function()? _closePollKeepAlive;

  @override
  InboxState build(String accountSlug) {
    var buildActive = true;
    bool isBuildActive() => buildActive;
    _isBuildActive = isBuildActive;
    ref.onDispose(() {
      buildActive = false;
      _refreshing = null;
      _refreshAgain = false;
      _pollingOwners.clear();
      _stopPollTimer();
      _closePollKeepAlive?.call();
      _closePollKeepAlive = null;
    });
    final auth = ref.watch(
      authControllerProvider.select(
        (value) => (
          authenticated: value.status == AuthStatus.authenticated,
          slug: value.user?.slug.value,
        ),
      ),
    );
    final active = auth.authenticated && auth.slug == accountSlug;
    if (_accountActive != active) {
      _accountActive = active;
      if (!active) {
        _pollingOwners.clear();
        _stopPollTimer();
        _closePollKeepAlive?.call();
        _closePollKeepAlive = null;
        _refreshAgain = false;
        _refreshing = null;
      }
    }
    return const InboxState();
  }

  bool get _isCurrentAccount {
    final auth = ref.read(authControllerProvider);
    return _accountActive &&
        auth.status == AuthStatus.authenticated &&
        auth.user?.slug.value == accountSlug;
  }

  Future<void> refresh({bool clear = false, bool force = false}) {
    final isBuildActive = _isBuildActive;
    if (isBuildActive == null || !isBuildActive() || !_isCurrentAccount) {
      return Future.value();
    }
    final pending = _refreshing;
    if (pending != null) {
      if (force) _refreshAgain = true;
      return pending;
    }
    return _refreshing = _load(clear, isBuildActive);
  }

  Future<void> _load(bool clear, bool Function() isBuildActive) async {
    final keepAlive = ref.keepAlive();
    final old = state;
    state = old.copyWith(
      loading: clear || old.items.isEmpty,
      loadingMore: !clear && old.items.isNotEmpty,
      clearError: true,
    );
    try {
      final loaded = <ConversationSummarySchema>[];
      final seen = <String>{};
      final previousTail = old.items.isEmpty ? null : old.items.last.id;
      final coverageTarget = old.items.isEmpty ? pageSize : old.items.length;
      var total = old.count;
      var unread = old.totalUnreadCount;
      var page = 0;
      while (true) {
        final result = await ref
            .read(messagesRepositoryProvider)
            .getInbox(page: ++page, perPage: pageSize);
        if (!isBuildActive() || !ref.mounted || !_isCurrentAccount) return;
        total = result.count;
        unread = result.totalUnreadCount;
        for (final item in result.items) {
          if (seen.add(item.id)) loaded.add(item);
        }
        if (clear ||
            result.items.isEmpty ||
            (previousTail != null && seen.contains(previousTail)) ||
            seen.length >= coverageTarget ||
            page * pageSize >= total) {
          break;
        }
      }
      state = state.copyWith(
        items: loaded,
        count: total,
        totalUnreadCount: unread,
        page: page,
        loading: false,
        loadingMore: false,
        clearError: true,
      );
    } catch (error) {
      if (isBuildActive() && ref.mounted && _isCurrentAccount) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          error: error,
        );
      }
    } finally {
      keepAlive.close();
      if (isBuildActive()) {
        _refreshing = null;
        if (_refreshAgain && _isCurrentAccount) {
          _refreshAgain = false;
          unawaited(refresh(force: true));
        }
      }
    }
  }

  Future<void> loadMore() async {
    final isBuildActive = _isBuildActive;
    if (isBuildActive == null ||
        !isBuildActive() ||
        !_isCurrentAccount ||
        state.loading ||
        state.loadingMore ||
        !state.hasMore) {
      return;
    }
    final nextPage = state.page + 1;
    state = state.copyWith(loadingMore: true, clearError: true);
    try {
      final result = await ref
          .read(messagesRepositoryProvider)
          .getInbox(page: nextPage, perPage: pageSize);
      if (!isBuildActive() || !ref.mounted || !_isCurrentAccount) return;
      final seen = state.items.map((item) => item.id).toSet();
      state = state.copyWith(
        items: [
          ...state.items,
          ...result.items.where((item) => seen.add(item.id)),
        ],
        count: result.count,
        totalUnreadCount: result.totalUnreadCount,
        page: nextPage,
        loadingMore: false,
      );
    } catch (error) {
      if (isBuildActive() && ref.mounted && _isCurrentAccount) {
        state = state.copyWith(loadingMore: false, error: error);
      }
    }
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
    _stopPollTimer();
    if (_pollingOwners.isEmpty || !_isCurrentAccount) return;
    final interval = _pollingOwners.values.reduce((a, b) => a < b ? a : b);
    _pollTimer = Timer.periodic(
      interval,
      (_) => unawaited(refresh().catchError((Object _) {})),
    );
  }

  void _stopPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }
}
