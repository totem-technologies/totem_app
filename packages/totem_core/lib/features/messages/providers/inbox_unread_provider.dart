import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/message_cache.dart';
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
    this.paginationError = false,
    this.error,
  });

  final List<ConversationSummarySchema> items;
  final int count;
  final int totalUnreadCount;
  final int page;
  final bool loading;
  final bool loadingMore;
  final bool paginationError;
  final Object? error;
  bool get hasMore => page * 50 < count;

  InboxState copyWith({
    List<ConversationSummarySchema>? items,
    int? count,
    int? totalUnreadCount,
    int? page,
    bool? loading,
    bool? loadingMore,
    bool? paginationError,
    Object? error,
    bool clearError = false,
  }) => InboxState(
    items: items ?? this.items,
    count: count ?? this.count,
    totalUnreadCount: totalUnreadCount ?? this.totalUnreadCount,
    page: page ?? this.page,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    paginationError: !clearError && (paginationError ?? this.paginationError),
    error: clearError ? null : error ?? this.error,
  );
}

@riverpod
class InboxUnread extends _$InboxUnread {
  static const pageSize = 50;
  Future<void>? _refreshing;
  Future<void>? _loadingMore;
  bool _refreshAgain = false;
  bool _accountActive = false;
  bool Function()? _isBuildActive;

  @override
  InboxState build(String accountSlug) {
    var buildActive = true;
    bool isBuildActive() => buildActive;
    _isBuildActive = isBuildActive;
    ref.onDispose(() {
      buildActive = false;
      _refreshing = null;
      _loadingMore = null;
      _refreshAgain = false;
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
    final pagination = _loadingMore;
    if (pagination != null) {
      if (force) _refreshAgain = true;
      return pagination.then((_) => refresh(clear: clear, force: force));
    }
    final completion = Completer<void>();
    _refreshing = completion.future;
    _runRefresh(
      clear,
      isBuildActive,
    ).then(completion.complete, onError: completion.completeError);
    return completion.future;
  }

  Future<void> _runRefresh(bool clear, bool Function() isBuildActive) async {
    try {
      var clearNext = clear;
      do {
        _refreshAgain = false;
        await _load(clearNext, isBuildActive);
        clearNext = false;
      } while (_refreshAgain && isBuildActive() && _isCurrentAccount);
    } finally {
      if (isBuildActive()) _refreshing = null;
    }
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
      if (old.items.isEmpty) {
        final cached = await ref
            .read(messageCacheProvider)
            .readInbox(accountSlug);
        if (!isBuildActive() || !ref.mounted || !_isCurrentAccount) return;
        if (cached != null) {
          state = state.copyWith(
            items: cached.items,
            count: cached.count,
            totalUnreadCount: cached.totalUnreadCount,
            page: 1,
            loading: false,
            loadingMore: true,
          );
        }
      }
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
        if (page == 1) {
          await ref.read(messageCacheProvider).writeInbox(accountSlug, result);
          if (!isBuildActive() || !ref.mounted || !_isCurrentAccount) return;
        }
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
        final statusCode = switch (error) {
          ApiError<dynamic, dynamic>(:final statusCode) => statusCode,
          AppException(code: final code?) when code.contains('FORBIDDEN') =>
            403,
          AppException(code: final code?)
              when code.contains('UNAUTHENTICATED') =>
            401,
          AppException(code: final code?) => int.tryParse(code),
          _ => null,
        };
        final securityError = statusCode == 401 || statusCode == 403;
        state = state.copyWith(
          items: securityError ? const [] : null,
          count: securityError ? 0 : null,
          totalUnreadCount: securityError ? 0 : null,
          page: securityError ? 0 : null,
          loading: false,
          loadingMore: false,
          error: error,
        );
        if (securityError) {
          try {
            await ref.read(messageCacheProvider).clearAccount(accountSlug);
          } catch (_) {
            // Keep the inbox cleared even when secure storage cannot be updated.
          }
        }
      }
    } finally {
      keepAlive.close();
    }
  }

  Future<void> loadMore({bool retry = false}) async {
    final isBuildActive = _isBuildActive;
    if (isBuildActive == null || !isBuildActive() || !_isCurrentAccount) {
      return;
    }
    final refresh = _refreshing;
    if (refresh != null) {
      await refresh;
      await loadMore();
      return;
    }
    final pagination = _loadingMore;
    if (pagination != null) {
      await pagination;
      return;
    }
    if (state.loading || !state.hasMore || (state.error != null && !retry)) {
      return;
    }
    final completion = Completer<void>();
    _loadingMore = completion.future;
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
        state = state.copyWith(
          loadingMore: false,
          paginationError: true,
          error: error,
        );
      }
    } finally {
      if (identical(_loadingMore, completion.future)) _loadingMore = null;
      completion.complete();
    }
  }

  Future<void> markRead(String conversationId) async {
    final isBuildActive = _isBuildActive;
    if (isBuildActive == null ||
        !isBuildActive() ||
        !ref.mounted ||
        !_isCurrentAccount) {
      return;
    }
    final index = state.items.indexWhere((item) => item.id == conversationId);
    if (index < 0) {
      await refresh(force: true);
      return;
    }
    if (!state.items[index].isUnread) return;
    final items = [...state.items];
    items[index] = items[index].copyWith(isUnread: false);
    state = state.copyWith(
      items: items,
      totalUnreadCount: (state.totalUnreadCount - 1).clamp(
        0,
        state.totalUnreadCount,
      ),
    );
  }
}
