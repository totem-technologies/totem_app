import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/models/recipient_schema.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

part 'recipients_provider.g.dart';

class RecipientsState {
  const RecipientsState({
    this.items = const [],
    this.count = 0,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasLoaded = false,
    this.error,
  });

  final List<RecipientSchema> items;
  final int count;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasLoaded;
  final Object? error;

  RecipientsState copyWith({
    List<RecipientSchema>? items,
    int? count,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasLoaded,
    Object? error,
    bool clearError = false,
  }) => RecipientsState(
    items: items ?? this.items,
    count: count ?? this.count,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasLoaded: hasLoaded ?? this.hasLoaded,
    error: clearError ? null : error ?? this.error,
  );
}

@riverpod
class Recipients extends _$Recipients {
  static const _pageSize = 50;
  String? _accountSlug;
  Future<void>? _pageRequest;

  @override
  RecipientsState build(String? search) {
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
    scheduleMicrotask(() {
      if (ref.mounted && _accountSlug != null) loadNextPage();
    });
    return const RecipientsState();
  }

  Future<void> loadNextPage() {
    if (_pageRequest case final pending?) return pending;
    if (!ref.mounted ||
        _accountSlug == null ||
        state.hasLoaded && state.items.length >= state.count) {
      return Future<void>.value();
    }

    final accountSlug = _accountSlug;
    final firstPage = !state.hasLoaded;
    state = state.copyWith(
      isLoading: firstPage,
      isLoadingMore: !firstPage,
      clearError: true,
    );
    late final Future<void> request;
    request =
        Future<void>(
          () => _loadPage(accountSlug, () => identical(_pageRequest, request)),
        ).whenComplete(() {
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
          .getRecipients(
            search: search?.trim().isEmpty ?? true ? null : search,
            limit: _pageSize,
            offset: state.items.length,
          );
      if (!ref.mounted || _accountSlug != accountSlug || !isCurrentRequest()) {
        return;
      }
      state = state.copyWith(
        items: [...state.items, ...page.items],
        count: page.count,
        isLoading: false,
        isLoadingMore: false,
        hasLoaded: true,
      );
    } catch (error) {
      if (ref.mounted && _accountSlug == accountSlug && isCurrentRequest()) {
        state = state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          error: error,
        );
      }
    }
  }
}
