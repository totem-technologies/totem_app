import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/errors/app_exceptions.dart';

import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:uuid/uuid.dart';

part 'thread_provider.g.dart';

class _ThreadBuildScope {
  bool active = true;
}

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
  int _totalCount = 0;
  bool _hasMore = true;
  final _changedDuringRefresh = <String>{};
  final Map<String, Future<void>> _messageMutations = {};
  final Map<String, PendingMessage> _pendingMessages = {};
  bool _revoked = false;
  bool _loadingMore = false;
  bool _refreshing = false;
  Future<void>? _refreshFuture;
  late _ThreadBuildScope _scope;

  bool get isRevoked => _revoked;

  @override
  Future<List<MessageSchema>> build(String conversationId) {
    final scope = _scope = _ThreadBuildScope();
    ref.onDispose(() => scope.active = false);
    _loadingMore = false;
    _refreshing = false;
    _refreshFuture = null;
    _page = 1;
    _loadedCount = 0;
    _totalCount = 0;
    _hasMore = true;
    _changedDuringRefresh.clear();
    _revoked = false;
    _pendingMessages.clear();
    final repository = ref.watch(messagesRepositoryProvider);
    return _loadInitial(repository, scope);
  }

  Future<List<MessageSchema>> _loadInitial(
    MessagesRepository repository,
    _ThreadBuildScope scope,
  ) async {
    try {
      final page = await repository.getMessagePage(conversationId);
      if (!_isCurrent(scope)) return page.items;
      _loadedCount = page.items.length;
      _totalCount = page.count;
      _hasMore = page.items.length < page.count;
      return page.items;
    } catch (error) {
      if (_isCurrent(scope) && _isRevocation(error)) {
        _revoked = true;
        _pendingMessages.clear();
      }
      rethrow;
    }
  }

  bool _isCurrent(_ThreadBuildScope scope) => ref.mounted && scope.active;

  Future<void> refresh() {
    if (_revoked || !ref.mounted) return Future<void>.value();
    return _refreshFuture ??= _refresh();
  }

  Future<void> _refresh() async {
    _refreshing = true;
    final scope = _scope;
    _changedDuringRefresh.clear();
    try {
      if (state.isLoading) await future;
      if (!_isCurrent(scope) || _revoked) return;
      final repository = ref.read(messagesRepositoryProvider);
      final previous = state.value ?? const <MessageSchema>[];
      final previousTailId = previous.isEmpty ? null : previous.last.id;
      final loadedCount = _loadedCount;
      final refreshed = <MessageSchema>[];
      final refreshedIds = <String>{};
      var totalCount = _totalCount;
      var fetchedPage = 0;
      for (var page = 1; ; page++) {
        final result = await repository.getMessagePage(
          conversationId,
          page: page,
          perPage: _perPage,
        );
        fetchedPage = page;
        totalCount = result.count;
        refreshed.addAll(result.items);
        refreshedIds.addAll(result.items.map((message) => message.id));
        if (!_isCurrent(scope) || _revoked) return;
        final tailFound =
            previousTailId != null && refreshedIds.contains(previousTailId);
        final growth = (totalCount - _totalCount).clamp(0, totalCount);
        final coverageTarget = (loadedCount + growth).clamp(0, totalCount);
        if (result.items.isEmpty ||
            tailFound ||
            refreshedIds.length >= coverageTarget ||
            page * _perPage >= totalCount) {
          break;
        }
      }
      final latest = state.value ?? const <MessageSchema>[];
      final changedDuringRefresh = _changedDuringRefresh;
      final merged = _mergeMessages(
        refreshed,
        latest,
        preferCurrentKeys: changedDuringRefresh,
      );
      _page = fetchedPage;
      _loadedCount = refreshedIds.length;
      _totalCount = totalCount;
      _hasMore = _loadedCount < totalCount && refreshed.isNotEmpty;
      state = AsyncData(merged);
    } on AppDataException catch (error) {
      if (_isCurrent(scope) && error.code == 'HTTP_ERROR_404') {
        _revoke();
      }
      rethrow;
    } on ApiError<dynamic, dynamic> catch (error) {
      if (ref.mounted && _isCurrent(scope) && error.statusCode == 404) {
        _revoke();
      }
      rethrow;
    } on AppAuthException {
      if (ref.mounted && _isCurrent(scope)) _revoke();
      rethrow;
    } finally {
      if (_isCurrent(scope)) {
        _refreshing = false;
        _refreshFuture = null;
        _changedDuringRefresh.clear();
      }
    }
  }

  Future<bool> acknowledgeRead() async {
    if (_revoked || !ref.mounted) return false;
    final scope = _scope;
    try {
      await ref.read(messagesRepositoryProvider).markAsRead(conversationId);
      return true;
    } catch (error) {
      if (ref.mounted && _isCurrent(scope) && _isRevocation(error)) {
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
    final scope = _scope;
    try {
      final message = await ref
          .read(messagesRepositoryProvider)
          .sendMessage(
            conversationId,
            request.text,
            clientMessageId: clientMessageId,
            sessionSlug: request.sessionSlug,
          );
      if (!_isCurrent(scope) || _revoked) return;
      _pendingMessages.remove(clientMessageId);
      _upsertMessage(message);
      _preserveLocalMessage(message);
    } on AppDataException catch (error) {
      if (_isCurrent(scope)) {
        if (error.code == 'HTTP_ERROR_404') {
          _revoke();
        } else {
          _markFailed(clientMessageId);
        }
      }
      rethrow;
    } on ApiError<dynamic, dynamic> catch (error) {
      if (ref.mounted && _isCurrent(scope)) {
        if (error.statusCode == 404) {
          _revoke();
        } else {
          _markFailed(clientMessageId);
        }
      }
      rethrow;
    } on AppAuthException {
      if (ref.mounted && _isCurrent(scope)) _revoke();
      rethrow;
    } catch (_) {
      if (_isCurrent(scope)) _markFailed(clientMessageId);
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
      if (preferCurrentKeys.contains(message.id) ||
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
    if (_refreshing) {
      _changedDuringRefresh
        ..add(message.id)
        ..add(message.clientMessageId);
    }
  }

  Future<void> edit(String messageId, String text) {
    final scope = _scope;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(scope) || _revoked) return;
      try {
        final MessageSchema updated = await ref
            .read(messagesRepositoryProvider)
            .editMessage(conversationId, messageId, text);
        if (!_isCurrent(scope) || _revoked) return;
        _preserveLocalMessage(updated);
        state = AsyncData<List<MessageSchema>>([
          for (final message in state.value ?? <MessageSchema>[])
            if (message.id == updated.id) updated else message,
        ]);
      } on AppDataException catch (error) {
        if (_isCurrent(scope) && error.code == 'HTTP_ERROR_404') {
          _revoke();
        }
        rethrow;
      } on ApiError<dynamic, dynamic> catch (error) {
        if (ref.mounted && _isCurrent(scope) && error.statusCode == 404) {
          _revoke();
        }
        rethrow;
      } on AppAuthException {
        if (ref.mounted && _isCurrent(scope)) _revoke();
        rethrow;
      }
    });
  }

  Future<void> delete(String messageId) {
    final scope = _scope;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(scope) || _revoked) return;
      try {
        final MessageSchema deleted = await ref
            .read(messagesRepositoryProvider)
            .deleteMessage(conversationId, messageId);
        if (!_isCurrent(scope) || _revoked) return;
        _preserveLocalMessage(deleted);
        state = AsyncData<List<MessageSchema>>([
          for (final message in state.value ?? <MessageSchema>[])
            if (message.id == deleted.id) deleted else message,
        ]);
      } on AppDataException catch (error) {
        if (_isCurrent(scope) && error.code == 'HTTP_ERROR_404') {
          _revoke();
        }
        rethrow;
      } on ApiError<dynamic, dynamic> catch (error) {
        if (ref.mounted && _isCurrent(scope) && error.statusCode == 404) {
          _revoke();
        }
        rethrow;
      } on AppAuthException {
        if (ref.mounted && _isCurrent(scope)) _revoke();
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

  Future<void> loadMore() async {
    final current = state.value;
    if (_revoked ||
        !_hasMore ||
        _loadingMore ||
        current == null ||
        current.isEmpty) {
      return;
    }
    _loadingMore = true;
    final scope = _scope;
    try {
      final nextPage = _page + 1;
      final result = await ref
          .read(messagesRepositoryProvider)
          .getMessagePage(conversationId, page: nextPage, perPage: _perPage);
      final older = result.items;
      if (!ref.mounted || _revoked || !_isCurrent(scope) || older.isEmpty) {
        if (_isCurrent(scope) && older.isEmpty) {
          _page = nextPage;
          _totalCount = result.count;
          _hasMore = false;
        }
        return;
      }
      _page = nextPage;
      _totalCount = result.count;
      final latest = state.value ?? current;
      state = AsyncData(_mergeMessages([...latest, ...older], const []));
      _loadedCount = (state.value ?? latest).length;
      _hasMore = _loadedCount < result.count;
    } catch (error) {
      if (ref.mounted && _isCurrent(scope) && _isRevocation(error)) {
        _revoke();
      }
      rethrow;
    } finally {
      if (_isCurrent(scope)) _loadingMore = false;
    }
  }
}
