import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/errors/app_exceptions.dart';

import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:uuid/uuid.dart';

part 'thread_provider.g.dart';

class PendingMessage {
  const PendingMessage({
    required this.clientMessageId,
    required this.conversationId,
    required this.text,
    required this.sentAt,
    this.sessionSlug,
    this.failed = false,
    this.permanentFailure = false,
  });

  final String clientMessageId;
  final String conversationId;
  final String text;
  final DateTime sentAt;
  final String? sessionSlug;
  final bool failed;
  final bool permanentFailure;

  PendingMessage markFailed({required bool permanent}) => PendingMessage(
    clientMessageId: clientMessageId,
    conversationId: conversationId,
    text: text,
    sentAt: sentAt,
    sessionSlug: sessionSlug,
    failed: true,
    permanentFailure: permanent,
  );
}

@riverpod
class ThreadNotifier extends _$ThreadNotifier {
  static const _perPage = 50;
  int _page = 1;
  int _loadedCount = 0;
  bool _hasMore = true;
  final _changedDuringRefresh = <String>{};
  final Map<String, Future<void>> _messageMutations = {};
  final Map<String, Future<void>> _messageSends = {};
  final Map<String, PendingMessage> _pendingMessages = {};
  bool _revoked = false;
  bool _serverVerified = false;
  Future<void>? _loadMoreFuture;
  Future<ConversationSummarySchema?>? _refreshFuture;
  late Future<(MessagePageSchema, ConversationSummarySchema)> _buildFuture;
  DateTime? _historyUpdatedAt;
  bool? _canSend;
  String? _loadedAccountSlug;

  String? get loadedAccountSlug => _loadedAccountSlug;

  bool get isRevoked => _revoked;
  bool? get canSend => _canSend;
  DateTime? get historyUpdatedAt => _historyUpdatedAt;

  @override
  Future<List<MessageSchema>> build(String conversationId) {
    // Keep auth status in the selection so initial, logout, and authenticated
    // states remain distinct even when no user slug is available.
    final (authStatus, accountSlug) = ref.watch(
      authControllerProvider.select(
        (auth) => (auth.status, auth.user?.slug.value),
      ),
    );
    if (authStatus != AuthStatus.authenticated) {
      _revoked = true;
      _canSend = false;
      _pendingMessages.clear();
      return Future.syncValue(const []);
    }
    final repository = ref.watch(messagesRepositoryProvider);
    final cache = ref.watch(messageCacheProvider);
    final serverLoad = Future.sync(() async {
      final conversation = await repository.getConversation(conversationId);
      final page = await repository.getMessagePage(conversationId);
      return (page, conversation);
    });
    unawaited(
      serverLoad.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    late final Future<(MessagePageSchema, ConversationSummarySchema)>
    initialLoad;
    initialLoad = Future.sync(() async {
      final cachedConversationFuture = accountSlug == null
          ? Future<ConversationSummarySchema?>.value()
          : cache.readConversation(accountSlug, conversationId);
      final cachedPageFuture = accountSlug == null
          ? Future<MessagePageSchema?>.value()
          : cache.readMessages(accountSlug, conversationId, 1);
      final cachedPage = await cachedPageFuture;

      if (_isCurrent(initialLoad) && cachedPage != null) {
        _loadedAccountSlug = accountSlug;
        _historyUpdatedAt = null;
        _canSend = false;
        _loadedCount = cachedPage.items.length;
        _hasMore = cachedPage.items.length < cachedPage.count;
        state = AsyncData(_orderMessages(cachedPage.items));
      }
      try {
        final (page, conversation) = await serverLoad;
        if (_isCurrent(initialLoad)) _serverVerified = true;
        if (_isCurrent(initialLoad) && accountSlug != null) {
          unawaited(
            Future.wait([
              cache.writeConversation(accountSlug, conversation),
              cache.writeMessages(accountSlug, conversationId, 1, page),
            ]).then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          );
        }
        return (page, conversation);
      } catch (error) {
        final cachedConversation = await cachedConversationFuture;
        if (cachedConversation != null &&
            cachedPage != null &&
            _isNetworkFailure(error)) {
          return (
            cachedPage,
            ConversationSummarySchema(
              id: cachedConversation.id,
              peer: cachedConversation.peer,
              lastMessage: cachedConversation.lastMessage,
              latestActivityAt: cachedConversation.latestActivityAt,
              historyUpdatedAt: cachedConversation.historyUpdatedAt,
              isUnread: cachedConversation.isUnread,
              canSend: false,
            ),
          );
        }
        rethrow;
      }
    });
    _buildFuture = initialLoad;
    _historyUpdatedAt = null;
    _loadMoreFuture = null;
    _refreshFuture = null;
    _page = 1;
    _loadedCount = 0;
    _hasMore = true;
    _changedDuringRefresh.clear();
    _revoked = false;
    _serverVerified = false;
    _pendingMessages.clear();
    return _loadInitial(initialLoad, accountSlug);
  }

  Future<List<MessageSchema>> _loadInitial(
    Future<(MessagePageSchema, ConversationSummarySchema)> initialLoad,
    String? accountSlug,
  ) async {
    try {
      final (page, conversation) = await initialLoad;
      if (!_isCurrent(initialLoad)) return page.items;
      _loadedAccountSlug = accountSlug;
      _historyUpdatedAt = conversation.historyUpdatedAt;
      _canSend = conversation.canSend;
      _loadedCount = page.items.length;
      _hasMore = page.items.length < page.count;
      return _orderMessages(page.items);
    } catch (error) {
      if (_isCurrent(initialLoad) && _isRevocation(error)) {
        _revoke(account: accountSlug);
      }
      rethrow;
    }
  }

  bool _isCurrent(
    Future<(MessagePageSchema, ConversationSummarySchema)> initialLoad,
  ) => ref.mounted && identical(_buildFuture, initialLoad);

  Future<ConversationSummarySchema?> refresh() {
    if (_revoked || !ref.mounted) {
      return Future<ConversationSummarySchema?>.value();
    }
    final pending = _refreshFuture;
    if (pending != null) return pending;
    final completion = Completer<ConversationSummarySchema?>();
    _refreshFuture = completion.future;
    _refresh().then(completion.complete, onError: completion.completeError);
    return completion.future;
  }

  Future<ConversationSummarySchema?> _refresh() async {
    final build = _buildFuture;
    _serverVerified = false;
    _changedDuringRefresh.clear();
    try {
      final loadMore = _loadMoreFuture;
      if (loadMore != null) {
        await loadMore;
        if (!_isCurrent(build) || _revoked) return null;
      }
      if (state.isLoading) {
        await future;
        if (!_isCurrent(build) || _revoked) return null;
      }
      if (!_isCurrent(build) || _revoked) return null;
      for (var attempt = 0; attempt < 3; attempt++) {
        final outcome = await _refreshAttempt(build);
        if (!_isCurrent(build) || _revoked) return null;
        if (!outcome.retry) return outcome.summary;
        if (attempt == 2) {
          throw StateError('Conversation history changed during refresh');
        }
        _historyUpdatedAt = null;
      }
      return null;
    } finally {
      if (_isCurrent(build)) {
        _refreshFuture = null;
        _changedDuringRefresh.clear();
      }
    }
  }

  Future<({bool retry, ConversationSummarySchema? summary})> _refreshAttempt(
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
  ) async {
    try {
      if (!_isCurrent(build) || _revoked) {
        return (retry: false, summary: null);
      }
      final repository = ref.read(messagesRepositoryProvider);
      final conversation = await repository.getConversation(conversationId);
      if (!_isCurrent(build) || _revoked) {
        return (retry: false, summary: null);
      }
      _updateCanSend(conversation.canSend);
      final historyChanged = _historyUpdatedAt != conversation.historyUpdatedAt;
      if (!historyChanged) {
        _serverVerified = true;
        return (retry: false, summary: conversation);
      }
      final previous = state.value ?? const <MessageSchema>[];
      final oldestLoadedAt = previous.isEmpty ? null : previous.last.sentAt;
      final pages = <MessagePageSchema>[];
      for (var page = 1; page <= _page; page++) {
        pages.add(
          await repository.getMessagePage(
            conversationId,
            page: page,
            perPage: _perPage,
          ),
        );
        if (!_isCurrent(build) || _revoked) {
          return (retry: false, summary: null);
        }
      }
      bool crossedBoundary(Iterable<MessageSchema> items) =>
          oldestLoadedAt == null ||
          items.any((message) => message.sentAt.isBefore(oldestLoadedAt));
      var reachedBoundary = crossedBoundary(pages.expand((page) => page.items));
      while (!reachedBoundary && pages.isNotEmpty) {
        final lastPage = pages.last;
        final loadedIds = <String>{
          for (final page in pages)
            for (final message in page.items) message.id,
        };
        if (lastPage.items.isEmpty || loadedIds.length >= lastPage.count) {
          break;
        }
        final result = await repository.getMessagePage(
          conversationId,
          page: pages.length + 1,
          perPage: _perPage,
        );
        if (!_isCurrent(build) || _revoked) {
          return (retry: false, summary: null);
        }
        if (result.items.isEmpty ||
            result.items.every((message) => loadedIds.contains(message.id))) {
          break;
        }
        pages.add(result);
        reachedBoundary = crossedBoundary(result.items);
      }
      final latestConversation = await repository.getConversation(
        conversationId,
      );
      if (!_isCurrent(build) || _revoked) {
        return (retry: false, summary: null);
      }
      if (latestConversation.historyUpdatedAt !=
          conversation.historyUpdatedAt) {
        return (retry: true, summary: null);
      }
      _updateCanSend(latestConversation.canSend);
      _page = pages.length;
      final result = pages.first;
      final refreshed = pages.expand((page) => page.items).toList();
      final latest = state.value ?? const <MessageSchema>[];
      final merged = _mergeMessages(
        refreshed,
        latest,
        preferCurrentKeys: _changedDuringRefresh,
      );
      _historyUpdatedAt = conversation.historyUpdatedAt;
      final account = _loadedAccountSlug;
      if (account != null && _isCurrent(build)) {
        final cache = ref.read(messageCacheProvider);
        await cache.writeConversation(account, latestConversation);
        for (var index = 0; index < pages.length; index++) {
          await cache.writeMessages(
            account,
            conversationId,
            index + 1,
            pages[index],
          );
        }
      }
      for (final message in refreshed) {
        if (_isOwn(message)) _pendingMessages.remove(message.clientMessageId);
      }
      _loadedCount = merged.length;
      _hasMore = _loadedCount < result.count && refreshed.isNotEmpty;
      state = AsyncData(merged);
      _serverVerified = true;
      return (retry: false, summary: latestConversation);
    } catch (error) {
      if (_isCurrent(build) && _isRevocation(error)) _revoke();
      rethrow;
    }
  }

  Future<bool> acknowledgeRead() async {
    if (_revoked || !_serverVerified || !ref.mounted) return false;
    final build = _buildFuture;
    try {
      await ref.read(messagesRepositoryProvider).markAsRead(conversationId);
      return _isCurrent(build) && !_revoked;
    } catch (error) {
      if (ref.mounted && _isCurrent(build) && _isRevocation(error)) {
        _revoke();
      }
      rethrow;
    }
  }

  void clear() => _revoke();

  Future<bool> send(String text, {String? sessionSlug}) async {
    if (text.trim().isEmpty) throw ArgumentError.value(text, 'text');
    if (text.runes.length > 4000) throw ArgumentError.value(text, 'text');
    if (_revoked) throw StateError('Cannot send to a revoked thread');
    if (!ref.mounted) throw StateError('Thread is no longer mounted');
    final clientMessageId = const Uuid().v4();
    _pendingMessages[clientMessageId] = PendingMessage(
      clientMessageId: clientMessageId,
      conversationId: conversationId,
      text: text,
      sentAt: DateTime.now(),
      sessionSlug: sessionSlug,
    );
    state = AsyncData([...?state.value]);
    final build = _buildFuture;
    try {
      await _send(clientMessageId);
      return _isCurrent(build) && !_revoked;
    } catch (_) {
      if (!_isCurrent(build) || _revoked) return false;
      final messages = state.value ?? const <MessageSchema>[];
      if (messages.any(
        (message) =>
            message.clientMessageId == clientMessageId && _isOwn(message),
      )) {
        return true;
      }
      final pending = _pendingMessages[clientMessageId];
      if (pending?.permanentFailure == true) {
        _pendingMessages.remove(clientMessageId);
        state = AsyncData([...?state.value]);
      }
      return pending != null && !pending.permanentFailure;
    }
  }

  Future<void> retry([String? clientMessageId]) async {
    final ids = clientMessageId == null
        ? _pendingMessages.keys
              .where((id) => !_pendingMessages[id]!.permanentFailure)
              .toList()
        : [clientMessageId];
    for (final id in ids) {
      await _send(id);
    }
  }

  Future<void> _send(String clientMessageId) {
    final active = _messageSends[clientMessageId];
    if (active != null) return active;
    final request = _pendingMessages[clientMessageId];
    if (_revoked ||
        request == null ||
        request.permanentFailure ||
        !ref.mounted) {
      return Future<void>.value();
    }
    late final Future<void> sending;
    sending = _performSend(clientMessageId, request).whenComplete(() {
      if (identical(_messageSends[clientMessageId], sending)) {
        _messageSends.remove(clientMessageId);
      }
    });
    _messageSends[clientMessageId] = sending;
    return sending;
  }

  Future<void> _performSend(
    String clientMessageId,
    PendingMessage request,
  ) async {
    final build = _buildFuture;
    try {
      final message = await ref
          .read(messagesRepositoryProvider)
          .sendMessage(
            conversationId,
            request.text,
            clientMessageId: clientMessageId,
            sessionSlug: request.sessionSlug,
          );
      if (!_isCurrent(build) || _revoked) return;
      _pendingMessages.remove(clientMessageId);
      final added = _upsertMessage(message);
      _preserveLocalMessage(message);
      await _cacheConfirmedSend(message, build, added: added);
    } catch (error) {
      await _handleMutationError(error, build);
      if (!_isCurrent(build) || _revoked) rethrow;
      _markFailed(clientMessageId, permanent: _isPermanentSendFailure(error));
      rethrow;
    }
  }

  bool _isPermanentSendFailure(Object error) {
    final statusCode = _httpStatusCode(error);
    return statusCode != null &&
        statusCode >= 400 &&
        statusCode < 500 &&
        statusCode != 401 &&
        statusCode != 403 &&
        statusCode != 404 &&
        statusCode != 408 &&
        statusCode != 429;
  }

  void _markFailed(String clientMessageId, {required bool permanent}) {
    if (!ref.mounted || _revoked) return;
    final messages = state.value ?? const <MessageSchema>[];
    if (messages.any(
      (message) =>
          message.clientMessageId == clientMessageId && _isOwn(message),
    )) {
      _pendingMessages.remove(clientMessageId);
    } else {
      final pending = _pendingMessages[clientMessageId];
      if (pending != null) {
        _pendingMessages[clientMessageId] = pending.markFailed(
          permanent: permanent,
        );
      }
    }
    state = AsyncData([...messages]);
  }

  List<PendingMessage> get pendingMessages => _pendingMessages.values.toList();

  void discardPendingMessage(String clientMessageId) {
    if (_pendingMessages.remove(clientMessageId) == null) return;
    state = AsyncData([...?state.value]);
  }

  bool _upsertMessage(MessageSchema message) {
    final messages = state.value ?? const <MessageSchema>[];
    final index = messages.indexWhere(
      (item) =>
          item.id == message.id ||
          (_isOwn(item) &&
              _isOwn(message) &&
              item.clientMessageId == message.clientMessageId),
    );
    if (index != -1) return false;
    state = AsyncData(_orderMessages([message, ...messages]));
    return true;
  }

  List<MessageSchema> _orderMessages(Iterable<MessageSchema> messages) {
    final indexed = messages.indexed.toList()
      ..sort((a, b) {
        final chronological = b.$2.sentAt.compareTo(a.$2.sentAt);
        return chronological != 0 ? chronological : a.$1.compareTo(b.$1);
      });
    return [for (final (_, message) in indexed) message];
  }

  List<MessageSchema> _mergeMessages(
    List<MessageSchema> refreshed,
    List<MessageSchema> current, {
    Set<String> preferCurrentKeys = const {},
  }) {
    final merged = <MessageSchema>[];
    final indicesById = <String, int>{};
    final indicesByClientId = <String, int>{};

    int? indexOf(MessageSchema message) =>
        indicesById[message.id] ??
        (_isOwn(message) ? indicesByClientId[message.clientMessageId] : null);

    void add(MessageSchema candidate) {
      if (indexOf(candidate) != null) return;
      final indexToAdd = merged.length;
      merged.add(candidate);
      indicesById[candidate.id] = indexToAdd;
      if (_isOwn(candidate)) {
        indicesByClientId[candidate.clientMessageId] = indexToAdd;
      }
    }

    final currentById = {for (final item in current) item.id: item};
    final currentByClientId = {
      for (final item in current)
        if (_isOwn(item)) item.clientMessageId: item,
    };
    for (final message in refreshed) {
      final preserved =
          currentById[message.id] ??
          (_isOwn(message) ? currentByClientId[message.clientMessageId] : null);
      final preferCurrent =
          preserved != null &&
          (preferCurrentKeys.contains(preserved.id) ||
              preferCurrentKeys.contains(preserved.clientMessageId));
      add(preferCurrent ? preserved : message);
    }
    for (final message in current) {
      if (preferCurrentKeys.contains(message.id) ||
          preferCurrentKeys.contains(message.clientMessageId)) {
        add(message);
      }
    }
    return _orderMessages(merged);
  }

  bool _isOwn(MessageSchema message) {
    final currentUserSlug = ref.read(authControllerProvider).user?.slug.value;
    return currentUserSlug != null && message.senderId == currentUserSlug;
  }

  void _preserveLocalMessage(MessageSchema message) {
    if (_refreshFuture != null) {
      _changedDuringRefresh
        ..add(message.id)
        ..add(message.clientMessageId);
    }
  }

  Future<void> edit(String messageId, String text) => _mutateMessage(
    messageId,
    () => ref
        .read(messagesRepositoryProvider)
        .editMessage(conversationId, messageId, text),
  );

  Future<void> delete(String messageId) => _mutateMessage(
    messageId,
    () => ref
        .read(messagesRepositoryProvider)
        .deleteMessage(conversationId, messageId),
  );

  Future<void> _mutateMessage(
    String messageId,
    Future<MessageSchema> Function() mutation,
  ) {
    final build = _buildFuture;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(build) || _revoked) return;
      final message = (state.value ?? const <MessageSchema>[])
          .where((item) => item.id == messageId)
          .firstOrNull;
      if (message == null) {
        throw StateError('Message can no longer be edited or deleted.');
      }
      final age = DateTime.now().difference(message.sentAt);
      if (!_isOwn(message) ||
          message.deletedAt.value != null ||
          age.isNegative ||
          age > const Duration(minutes: 10)) {
        throw StateError('Message can no longer be edited or deleted.');
      }
      try {
        final message = await mutation();
        if (!_isCurrent(build) || _revoked) return;
        _preserveLocalMessage(message);
        state = AsyncData(
          _orderMessages([
            for (final item in state.value ?? <MessageSchema>[])
              if (item.id == message.id) message else item,
          ]),
        );
        await _cacheMessage(message, build);
      } catch (error) {
        await _handleMutationError(error, build);
        rethrow;
      }
    });
  }

  Future<void> _handleMutationError(
    Object error,
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
  ) async {
    if (!_isCurrent(build)) return;
    if (_isAuthenticationFailure(error)) {
      _revoke();
      return;
    }
    if (!_isMutationPermissionError(error)) return;

    try {
      final conversation = await ref
          .read(messagesRepositoryProvider)
          .getConversation(conversationId);
      if (!_isCurrent(build) || _revoked) return;
      _updateCanSend(conversation.canSend);
      _historyUpdatedAt = null;
      final activeRefresh = _refreshFuture;
      if (activeRefresh != null) await activeRefresh;
      if (!_isCurrent(build) || _revoked) return;
      await refresh();
    } catch (error) {
      if (_isCurrent(build) && _isRevocation(error)) {
        _revoke();
        return;
      }
    }
    if (!_isCurrent(build) || _revoked) return;
    final account = ref.read(authControllerProvider).user?.slug.value;
    if (account == null) return;
    try {
      await ref
          .read(inboxUnreadProvider(account).notifier)
          .refresh(force: true);
    } catch (_) {
      // The mutation error remains the operation's primary failure.
    }
  }

  void _updateCanSend(bool value) {
    if (_canSend == value) return;
    _canSend = value;
    if (ref.mounted && state.hasValue) {
      state = AsyncData([...state.requireValue]);
    }
  }

  int? _httpStatusCode(Object error) => switch (error) {
    AppAuthException(code: final code?) => switch (code) {
      'UNAUTHENTICATED' => 401,
      'FORBIDDEN' || 'FORBIDDEN (403)' => 403,
      _ => null,
    },
    AppDataException(code: final code?) => _statusFromCode(code, 'HTTP_ERROR_'),
    AppNetworkException(code: final code?) =>
      _statusFromCode(code, 'HTTP_ERROR_') ??
          _statusFromCode(code, 'SERVER_ERROR_'),
    ApiError<dynamic, dynamic>(statusCode: final code) => code,
    _ => null,
  };

  int? _statusFromCode(String code, String prefix) => code.startsWith(prefix)
      ? int.tryParse(code.substring(prefix.length))
      : null;

  bool _isAuthenticationFailure(Object error) => _httpStatusCode(error) == 401;

  bool _isMutationPermissionError(Object error) =>
      _httpStatusCode(error) == 403 || _httpStatusCode(error) == 404;

  Future<void> _serializeMessageMutation(
    String messageId,
    Future<void> Function() mutation,
  ) {
    final previous = _messageMutations[messageId] ?? Future<void>.value();
    final current = previous.catchError((Object _) {}).then((_) => mutation());
    _messageMutations[messageId] = current;
    return current.whenComplete(() {
      if (identical(_messageMutations[messageId], current)) {
        _messageMutations.remove(messageId);
      }
    });
  }

  Future<void> _cacheConfirmedSend(
    MessageSchema message,
    Future<(MessagePageSchema, ConversationSummarySchema)> build, {
    required bool added,
  }) async {
    final account = _loadedAccountSlug;
    if (account == null || !_isCurrent(build)) return;
    final cache = ref.read(messageCacheProvider);
    final cachedPage = await cache.readMessages(account, conversationId, 1);
    if (!_isCurrent(build) ||
        _revoked ||
        ref.read(authControllerProvider).user?.slug.value != account) {
      return;
    }

    final confirmed =
        state.value
            ?.where(
              (item) =>
                  item.id == message.id ||
                  (_isOwn(message) &&
                      item.clientMessageId == message.clientMessageId),
            )
            .firstOrNull ??
        message;
    final previous =
        cachedPage?.items ?? state.value ?? const <MessageSchema>[];
    final alreadyCached = previous.any(
      (item) =>
          item.id == confirmed.id ||
          (_isOwn(confirmed) &&
              item.clientMessageId == confirmed.clientMessageId),
    );
    final items = _orderMessages([
      confirmed,
      for (final item in previous)
        if (item.id != confirmed.id &&
            (!_isOwn(confirmed) ||
                item.clientMessageId != confirmed.clientMessageId))
          item,
    ]).take(_perPage).toList();
    final count =
        (cachedPage?.count ?? _loadedCount) + (added && !alreadyCached ? 1 : 0);
    await cache.writeMessages(
      account,
      conversationId,
      1,
      MessagePageSchema(
        count: count < items.length ? items.length : count,
        items: items,
      ),
    );
  }

  Future<void> _cacheMessage(
    MessageSchema message,
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
  ) async {
    final account = _loadedAccountSlug;
    if (account == null || !_isCurrent(build)) return;
    final cache = ref.read(messageCacheProvider);
    for (var page = 1; page <= _page; page++) {
      final current = await cache.readMessages(account, conversationId, page);
      if (current == null || !_isCurrent(build)) continue;
      final items = [
        for (final item in current.items)
          if (item.id == message.id) message else item,
      ];
      await cache.writeMessages(
        account,
        conversationId,
        page,
        MessagePageSchema(count: current.count, items: items),
      );
      if (!_isCurrent(build) ||
          ref.read(authControllerProvider).user?.slug.value != account) {
        return;
      }
    }
  }

  bool _isNetworkFailure(Object error) => switch (error) {
    AppNetworkException(code: null) => true,
    AppNetworkException(
      code: 'NO_CONNECTION' || 'TIMEOUT' || 'NETWORK_ERROR',
    ) =>
      true,
    _ => false,
  };

  bool _isRevocation(Object error) =>
      error is AppAuthException ||
      switch (_httpStatusCode(error)) {
        401 || 403 || 404 => true,
        _ => false,
      };

  void _revoke({String? account}) {
    _revoked = true;
    _pendingMessages.clear();
    state = const AsyncData([]);
    final accountToClear = account ?? _loadedAccountSlug;
    if (accountToClear != null) {
      unawaited(ref.read(messageCacheProvider).clearAccount(accountToClear));
    }
  }

  Future<void> loadMore() {
    final pending = _loadMoreFuture;
    if (pending != null) return pending;
    final refresh = _refreshFuture;
    if (refresh != null) {
      final build = _buildFuture;
      final load = _loadAfterRefresh(refresh, build);
      _loadMoreFuture = load;
      return load.whenComplete(() {
        if (identical(_loadMoreFuture, load)) _loadMoreFuture = null;
      });
    }
    final current = state.value;
    if (_revoked || !_hasMore || current == null || current.isEmpty) {
      return Future<void>.value();
    }
    final build = _buildFuture;
    final load = _loadMore(build, current);
    _loadMoreFuture = load;
    return load.whenComplete(() {
      if (identical(_loadMoreFuture, load)) _loadMoreFuture = null;
    });
  }

  Future<void> _loadAfterRefresh(
    Future<ConversationSummarySchema?> refresh,
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
  ) async {
    await refresh;
    if (!_isCurrent(build) || _revoked) return;
    final current = state.value;
    if (!_hasMore || current == null || current.isEmpty) {
      return;
    }
    await _loadMore(build, current);
  }

  Future<void> _loadMore(
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
    List<MessageSchema> current,
  ) async {
    final nextPage = _page + 1;
    final account = _loadedAccountSlug;
    final cache = ref.read(messageCacheProvider);
    MessagePageSchema? cachedPage;
    var cachedOnlyIds = <String>{};
    try {
      cachedPage = account == null
          ? null
          : await cache.readMessages(account, conversationId, nextPage);
      if (!ref.mounted || !_isCurrent(build) || _revoked) return;
      if (cachedPage != null) {
        final latest = state.value ?? current;
        final existingIds = latest.map((message) => message.id).toSet();
        cachedOnlyIds = {
          for (final message in cachedPage.items)
            if (!existingIds.contains(message.id)) message.id,
        };
        state = AsyncData(
          _mergeMessages([...latest, ...cachedPage.items], const []),
        );
        _page = nextPage;
        _loadedCount = (state.value ?? latest).length;
        _hasMore = _loadedCount < cachedPage.count;
      }
      final result = await ref
          .read(messagesRepositoryProvider)
          .getMessagePage(conversationId, page: nextPage, perPage: _perPage);
      final older = result.items;
      if (!ref.mounted || _revoked || !_isCurrent(build)) return;
      if (older.isEmpty) {
        _page = nextPage;
        _hasMore = false;
        if (cachedOnlyIds.isNotEmpty) {
          final latest = state.value ?? current;
          state = AsyncData([
            for (final message in latest)
              if (!cachedOnlyIds.contains(message.id)) message,
          ]);
        }
        if (account != null) {
          await cache.writeMessages(account, conversationId, nextPage, result);
        }
        return;
      }
      _page = nextPage;
      final latest = state.value ?? current;
      final reconciled = [
        for (final message in latest)
          if (!cachedOnlyIds.contains(message.id)) message,
      ];
      state = AsyncData(_mergeMessages([...reconciled, ...older], const []));
      _loadedCount = (state.value ?? latest).length;
      _hasMore = _loadedCount < result.count;
      if (account != null && _isCurrent(build)) {
        await cache.writeMessages(account, conversationId, nextPage, result);
      }
    } catch (error) {
      if (ref.mounted && _isCurrent(build) && _isRevocation(error)) {
        _revoke(account: account);
      }
      if (_isNetworkFailure(error) && cachedPage != null) return;
      rethrow;
    }
  }
}
