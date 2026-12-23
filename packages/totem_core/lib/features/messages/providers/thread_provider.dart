import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/errors/app_exceptions.dart';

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
  });

  final String clientMessageId;
  final String conversationId;
  final String text;
  final DateTime sentAt;
  final String? sessionSlug;
  final bool failed;

  PendingMessage markFailed() => PendingMessage(
    clientMessageId: clientMessageId,
    conversationId: conversationId,
    text: text,
    sentAt: sentAt,
    sessionSlug: sessionSlug,
    failed: true,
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
  final Map<String, PendingMessage> _pendingMessages = {};
  bool _revoked = false;
  Future<void>? _loadMoreFuture;
  Future<void>? _refreshFuture;
  late Future<(MessagePageSchema, ConversationSummarySchema)> _buildFuture;
  DateTime? _historyUpdatedAt;

  bool get isRevoked => _revoked;

  @override
  Future<List<MessageSchema>> build(String conversationId) {
    state = const AsyncLoading();
    ref.watch(authControllerProvider);
    final repository = ref.watch(messagesRepositoryProvider);
    final initialLoad = Future.sync(() async {
      final conversation = await repository.getConversation(conversationId);
      final page = await repository.getMessagePage(conversationId);
      return (page, conversation);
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
    _pendingMessages.clear();
    return _loadInitial(initialLoad);
  }

  Future<List<MessageSchema>> _loadInitial(
    Future<(MessagePageSchema, ConversationSummarySchema)> initialLoad,
  ) async {
    try {
      final (page, conversation) = await initialLoad;
      if (!_isCurrent(initialLoad)) return page.items;
      _historyUpdatedAt = conversation.historyUpdatedAt;
      _loadedCount = page.items.length;
      _hasMore = page.items.length < page.count;
      return page.items;
    } catch (error) {
      if (_isCurrent(initialLoad) && _isRevocation(error)) {
        _revoked = true;
        _pendingMessages.clear();
      }
      rethrow;
    }
  }

  bool _isCurrent(
    Future<(MessagePageSchema, ConversationSummarySchema)> initialLoad,
  ) => ref.mounted && identical(_buildFuture, initialLoad);

  Future<void> refresh() {
    if (_revoked || !ref.mounted) return Future<void>.value();
    final pending = _refreshFuture;
    if (pending != null) return pending;
    final completion = Completer<void>();
    _refreshFuture = completion.future;
    _refresh().then(completion.complete, onError: completion.completeError);
    return completion.future;
  }

  Future<void> _refresh() async {
    final build = _buildFuture;
    _changedDuringRefresh.clear();
    try {
      final loadMore = _loadMoreFuture;
      if (loadMore != null) await loadMore;
      if (state.isLoading) await future;
      if (!_isCurrent(build) || _revoked) return;
      final repository = ref.read(messagesRepositoryProvider);
      final conversation = await repository.getConversation(conversationId);
      final historyChanged = _historyUpdatedAt != conversation.historyUpdatedAt;
      if (!historyChanged) return;
      final pages = <MessagePageSchema>[];
      for (var page = 1; page <= _page; page++) {
        pages.add(
          await repository.getMessagePage(
            conversationId,
            page: page,
            perPage: _perPage,
          ),
        );
      }
      if (!_isCurrent(build) || _revoked) return;
      final result = pages.first;
      final refreshed = pages.expand((page) => page.items).toList();
      final latest = state.value ?? const <MessageSchema>[];
      final merged = _mergeMessages(
        refreshed,
        latest,
        preferCurrentKeys: _changedDuringRefresh,
      );
      _historyUpdatedAt = conversation.historyUpdatedAt;
      for (final message in refreshed) {
        if (_isOwn(message)) _pendingMessages.remove(message.clientMessageId);
      }
      _loadedCount = merged.length;
      _hasMore = _loadedCount < result.count && refreshed.isNotEmpty;
      state = AsyncData(merged);
    } catch (error) {
      if (_isCurrent(build) && _isRevocation(error)) _revoke();
      rethrow;
    } finally {
      if (_isCurrent(build)) {
        _refreshFuture = null;
        _changedDuringRefresh.clear();
      }
    }
  }

  Future<bool> acknowledgeRead() async {
    if (_revoked || !ref.mounted) return false;
    final build = _buildFuture;
    try {
      await ref.read(messagesRepositoryProvider).markAsRead(conversationId);
      return true;
    } catch (error) {
      if (ref.mounted && _isCurrent(build) && _isRevocation(error)) {
        _revoke();
      }
      rethrow;
    }
  }

  void clear() => _revoke();

  Future<void> send(String text, {String? sessionSlug}) async {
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
    await _send(clientMessageId);
  }

  Future<void> retry([String? clientMessageId]) async {
    final ids = clientMessageId == null
        ? _pendingMessages.keys.toList()
        : [clientMessageId];
    for (final id in ids) {
      await _send(id);
    }
  }

  Future<void> _send(String clientMessageId) async {
    final request = _pendingMessages[clientMessageId];
    if (_revoked || request == null || !ref.mounted) return;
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
      _upsertMessage(message);
      _preserveLocalMessage(message);
    } catch (error) {
      if (_isCurrent(build)) {
        if (_isRevocation(error)) {
          _revoke();
        } else {
          _markFailed(clientMessageId);
        }
      }
      rethrow;
    }
  }

  void _markFailed(String clientMessageId) {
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
        _pendingMessages[clientMessageId] = pending.markFailed();
      }
    }
    state = AsyncData([...messages]);
  }

  List<PendingMessage> get pendingMessages => _pendingMessages.values.toList();

  void _upsertMessage(MessageSchema message) {
    final messages = state.value ?? const <MessageSchema>[];
    final index = messages.indexWhere(
      (item) =>
          item.id == message.id ||
          (_isOwn(item) &&
              _isOwn(message) &&
              item.clientMessageId == message.clientMessageId),
    );
    if (index != -1) {
      return;
    }
    state = AsyncData([message, ...messages]);
  }

  List<MessageSchema> _mergeMessages(
    List<MessageSchema> refreshed,
    List<MessageSchema> current, {
    Set<String> preferCurrentKeys = const {},
    bool preserveUnrefreshed = false,
  }) {
    final merged = <MessageSchema>[];
    final ids = <String>{};
    final clientIds = <String>{};

    bool matches(MessageSchema first, MessageSchema second) =>
        first.id == second.id ||
        (_isOwn(first) &&
            _isOwn(second) &&
            first.clientMessageId == second.clientMessageId);

    void add(MessageSchema candidate) {
      if (_isOwn(candidate) && !clientIds.add(candidate.clientMessageId)) {
        return;
      }
      if (ids.add(candidate.id)) merged.add(candidate);
    }

    for (final message in refreshed) {
      MessageSchema? preserved;
      for (final item in current) {
        if (matches(item, message)) {
          preserved = item;
          break;
        }
      }
      final preferCurrent =
          preserved != null &&
          (preferCurrentKeys.contains(preserved.id) ||
              preferCurrentKeys.contains(preserved.clientMessageId));
      add(preferCurrent ? preserved : message);
    }
    for (final message in current) {
      if (preserveUnrefreshed ||
          preferCurrentKeys.contains(message.id) ||
          preferCurrentKeys.contains(message.clientMessageId)) {
        if (!merged.any((existing) => matches(existing, message))) add(message);
      }
    }
    return merged;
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

  Future<void> edit(String messageId, String text) {
    final build = _buildFuture;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(build) || _revoked) return;
      try {
        final MessageSchema updated = await ref
            .read(messagesRepositoryProvider)
            .editMessage(conversationId, messageId, text);
        if (!_isCurrent(build) || _revoked) return;
        _preserveLocalMessage(updated);
        state = AsyncData<List<MessageSchema>>([
          for (final message in state.value ?? <MessageSchema>[])
            if (message.id == updated.id) updated else message,
        ]);
      } on AppDataException catch (error) {
        if (_isCurrent(build) && error.code == 'HTTP_ERROR_404') {
          _revoke();
        }
        rethrow;
      } on ApiError<dynamic, dynamic> catch (error) {
        if (ref.mounted && _isCurrent(build) && error.statusCode == 404) {
          _revoke();
        }
        rethrow;
      } on AppAuthException {
        if (ref.mounted && _isCurrent(build)) _revoke();
        rethrow;
      }
    });
  }

  Future<void> delete(String messageId) {
    final build = _buildFuture;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(build) || _revoked) return;
      try {
        final MessageSchema deleted = await ref
            .read(messagesRepositoryProvider)
            .deleteMessage(conversationId, messageId);
        if (!_isCurrent(build) || _revoked) return;
        _preserveLocalMessage(deleted);
        state = AsyncData<List<MessageSchema>>([
          for (final message in state.value ?? <MessageSchema>[])
            if (message.id == deleted.id) deleted else message,
        ]);
      } on AppDataException catch (error) {
        if (_isCurrent(build) && error.code == 'HTTP_ERROR_404') {
          _revoke();
        }
        rethrow;
      } on ApiError<dynamic, dynamic> catch (error) {
        if (ref.mounted && _isCurrent(build) && error.statusCode == 404) {
          _revoke();
        }
        rethrow;
      } on AppAuthException {
        if (ref.mounted && _isCurrent(build)) _revoke();
        rethrow;
      }
    });
  }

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

  bool _isRevocation(Object error) =>
      error is AppAuthException ||
      error is AppDataException && error.code == 'HTTP_ERROR_404' ||
      error is ApiError<dynamic, dynamic> && error.statusCode == 404;

  void _revoke() {
    _revoked = true;
    _pendingMessages.clear();
    state = const AsyncData([]);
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
    Future<void> refresh,
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
  ) async {
    await refresh;
    final current = state.value;
    if (!_isCurrent(build) ||
        _revoked ||
        !_hasMore ||
        current == null ||
        current.isEmpty) {
      return;
    }
    await _loadMore(build, current);
  }

  Future<void> _loadMore(
    Future<(MessagePageSchema, ConversationSummarySchema)> build,
    List<MessageSchema> current,
  ) async {
    try {
      final nextPage = _page + 1;
      final result = await ref
          .read(messagesRepositoryProvider)
          .getMessagePage(conversationId, page: nextPage, perPage: _perPage);
      final older = result.items;
      if (!ref.mounted || _revoked || !_isCurrent(build) || older.isEmpty) {
        if (_isCurrent(build) && older.isEmpty) {
          _page = nextPage;
          _hasMore = false;
        }
        return;
      }
      _page = nextPage;
      final latest = state.value ?? current;
      state = AsyncData(_mergeMessages([...latest, ...older], const []));
      _loadedCount = (state.value ?? latest).length;
      _hasMore = _loadedCount < result.count;
    } catch (error) {
      if (ref.mounted && _isCurrent(build) && _isRevocation(error)) {
        _revoke();
      }
      rethrow;
    }
  }
}
