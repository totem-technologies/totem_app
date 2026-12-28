import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'session_participants_provider.g.dart';

class SessionParticipantsState {
  const SessionParticipantsState({
    this.items = const [],
    this.count = 0,
    this.isLoading = false,
    this.hasLoaded = false,
    this.error,
  });

  final List<SessionParticipantSchema> items;
  final int count;
  final bool isLoading;
  final bool hasLoaded;
  final Object? error;

  SessionParticipantsState copyWith({
    List<SessionParticipantSchema>? items,
    int? count,
    bool? isLoading,
    bool? hasLoaded,
    Object? error,
    bool clearError = false,
  }) => SessionParticipantsState(
    items: items ?? this.items,
    count: count ?? this.count,
    isLoading: isLoading ?? this.isLoading,
    hasLoaded: hasLoaded ?? this.hasLoaded,
    error: clearError ? null : error ?? this.error,
  );
}

@riverpod
class SessionParticipants extends _$SessionParticipants {
  static const pageSize = 50;
  String? _accountSlug;
  Future<void>? _pageRequest;
  Future<void>? _reloadRequest;

  @override
  SessionParticipantsState build(String sessionSlug) {
    final auth = ref.watch(
      authControllerProvider.select(
        (auth) => (
          authenticated: auth.status == AuthStatus.authenticated,
          accountSlug: auth.user?.slug.value,
        ),
      ),
    );
    _accountSlug = auth.authenticated ? auth.accountSlug : null;
    _pageRequest = null;
    _reloadRequest = null;
    scheduleMicrotask(() {
      if (ref.mounted && _accountSlug != null) loadNextPage();
    });
    return const SessionParticipantsState();
  }

  Future<void> loadNextPage() {
    if (_pageRequest case final pending?) return pending;
    if (!ref.mounted ||
        _accountSlug == null ||
        state.hasLoaded && state.items.length >= state.count) {
      return Future<void>.value();
    }

    final accountSlug = _accountSlug;
    state = state.copyWith(isLoading: true, clearError: true);

    late final Future<void> request;
    request = _loadPage(accountSlug, () => identical(_pageRequest, request))
        .whenComplete(() {
          if (identical(_pageRequest, request)) _pageRequest = null;
        });
    _pageRequest = request;
    return request;
  }

  Future<void> _loadPage(
    String? accountSlug,
    bool Function() isCurrentRequest,
  ) async {
    try {
      final page = await ref
          .read(messagesRepositoryProvider)
          .getSessionParticipants(
            sessionSlug,
            limit: pageSize,
            offset: state.items.length,
          );
      if (!ref.mounted || _accountSlug != accountSlug || !isCurrentRequest()) {
        return;
      }
      state = state.copyWith(
        items: [...state.items, ...page.items],
        count: page.count,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (error) {
      if (ref.mounted && _accountSlug == accountSlug && isCurrentRequest()) {
        state = state.copyWith(isLoading: false, error: error);
      }
    }
  }

  Future<void> reload() {
    if (_reloadRequest case final pending?) return pending;

    late final Future<void> request;
    request = _reload(() => identical(_reloadRequest, request)).whenComplete(
      () {
        if (identical(_reloadRequest, request)) _reloadRequest = null;
      },
    );
    _reloadRequest = request;
    return request;
  }

  Future<void> _reload(bool Function() isCurrentRequest) async {
    final accountSlug = _accountSlug;
    await _pageRequest;
    if (!ref.mounted ||
        accountSlug == null ||
        _accountSlug != accountSlug ||
        !isCurrentRequest()) {
      return;
    }
    state = const SessionParticipantsState();
    await loadNextPage();
  }
}
