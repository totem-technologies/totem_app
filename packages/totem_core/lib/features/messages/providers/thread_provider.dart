import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:uuid/uuid.dart';

part 'thread_provider.g.dart';

class _ThreadBuildScope {
  bool active = true;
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
  final Map<String, ({String text, String? sessionSlug})> _retryMessages = {};
  bool _revoked = false;
  bool _loadingMore = false;
  bool _refreshing = false;
  late _ThreadBuildScope _scope;

  bool get isRevoked => _revoked;

  @override
  Future<List<Message>> build(String conversationId) {
    final scope = _scope = _ThreadBuildScope();
    ref.onDispose(() => scope.active = false);
    _loadingMore = false;
    _refreshing = false;
    _page = 1;
    _loadedCount = 0;
    _totalCount = 0;
    _hasMore = true;
    _changedDuringRefresh.clear();
    _revoked = false;
    _retryMessages.clear();
    final repository = ref.watch(messagesRepositoryProvider);
    return _loadInitial(repository, scope);
  }

  Future<List<Message>> _loadInitial(
    MessagesRepository repository,
    _ThreadBuildScope scope,
  ) async {
    final page = await repository.getMessagePage(conversationId);
    if (!_isCurrent(scope)) return page.messages;
    _loadedCount = page.messages.length;
    _totalCount = page.count;
    _hasMore = page.messages.length < page.count;
    return page.messages;
  }

  bool _isCurrent(_ThreadBuildScope scope) => ref.mounted && scope.active;

  Future<void> refresh() async {
    if (_revoked || _refreshing || !ref.mounted) return;
    _refreshing = true;
    final scope = _scope;
    _changedDuringRefresh.clear();
    try {
      final repository = ref.read(messagesRepositoryProvider);
      final previous = state.value ?? const <Message>[];
      final previousTailId = previous.isEmpty ? null : previous.last.id;
      final loadedCount = _loadedCount;
      final refreshed = <Message>[];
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
        refreshed.addAll(result.messages);
        refreshedIds.addAll(result.messages.map((message) => message.id));
        if (!_isCurrent(scope) || _revoked) return;
        final tailFound =
            previousTailId != null && refreshedIds.contains(previousTailId);
        final growth = (totalCount - _totalCount).clamp(0, totalCount);
        final coverageTarget = (loadedCount + growth).clamp(0, totalCount);
        if (result.messages.isEmpty ||
            tailFound ||
            refreshedIds.length >= coverageTarget ||
            page * _perPage >= totalCount) {
          break;
        }
      }
      final latest = state.value ?? const <Message>[];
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
        _changedDuringRefresh.clear();
      }
    }
  }

  Future<void> acknowledgeRead() async {
    if (_revoked || !ref.mounted) return;
    final scope = _scope;
    try {
      await ref.read(messagesRepositoryProvider).markAsRead(conversationId);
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
    _retryMessages[clientMessageId] = (text: text, sessionSlug: sessionSlug);
    final pending = Message(
      id: 'pending:$clientMessageId',
      clientMessageId: clientMessageId,
      conversationId: conversationId,
      senderId: null,
      text: text,
      sentAt: DateTime.now(),
      isOwn: true,
      status: MessageDeliveryStatus.pending,
    );
    state = AsyncData([pending, ...?state.value]);
    await _send(clientMessageId);
  }

  Future<void> retry([String? clientMessageId]) async {
    if (clientMessageId != null) {
      await _send(clientMessageId);
      return;
    }
    for (final id in _retryMessages.keys.toList()) {
      await _send(id);
    }
  }

  Future<void> _send(String clientMessageId) async {
    final request = _retryMessages[clientMessageId];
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
      _retryMessages.remove(clientMessageId);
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
    final messages = state.value ?? const <Message>[];
    state = AsyncData([
      for (final message in messages)
        if (message.clientMessageId == clientMessageId)
          message.copyWith(status: MessageDeliveryStatus.failed)
        else
          message,
    ]);
  }

  void _upsertMessage(Message message) {
    final messages = state.value ?? const <Message>[];
    final index = messages.indexWhere(
      (item) =>
          item.id == message.id ||
          (item.isOwn &&
              message.isOwn &&
              message.clientMessageId != null &&
              item.clientMessageId == message.clientMessageId),
    );
    if (index != -1 && messages[index].status == MessageDeliveryStatus.sent) {
      return;
    }
    state = AsyncData([
      for (var i = 0; i < messages.length; i++)
        if (i == index) message else messages[i],
      if (index == -1) message,
    ]);
  }

  List<Message> _mergeMessages(
    List<Message> refreshed,
    List<Message> current, {
    Set<String> preferCurrentKeys = const {},
  }) {
    final merged = <Message>[];
    final ids = <String>{};
    final clientIds = <String>{};

    bool matches(Message first, Message second) =>
        first.id == second.id ||
        (first.isOwn &&
            second.isOwn &&
            first.clientMessageId != null &&
            first.clientMessageId == second.clientMessageId);

    void add(Message candidate) {
      if (candidate.isOwn &&
          candidate.clientMessageId != null &&
          !clientIds.add(candidate.clientMessageId!)) {
        return;
      }
      if (ids.add(candidate.id)) merged.add(candidate);
    }

    for (final message in refreshed) {
      Message? preserved;
      for (final item in current) {
        if (matches(item, message)) {
          preserved = item;
          break;
        }
      }
      final preferCurrent =
          preserved != null &&
          (preferCurrentKeys.contains(preserved.id) ||
              (preserved.clientMessageId != null &&
                  preferCurrentKeys.contains(preserved.clientMessageId)));
      add(preferCurrent ? preserved : message);
    }
    for (final message in current) {
      if (preferCurrentKeys.contains(message.id) ||
          (message.clientMessageId != null &&
              preferCurrentKeys.contains(message.clientMessageId))) {
        if (!merged.any((existing) => matches(existing, message))) add(message);
      }
    }
    final pending = current
        .where((message) => message.status != MessageDeliveryStatus.sent)
        .where(
          (message) => !merged.any((existing) => matches(existing, message)),
        )
        .toList();
    return [...pending, ...merged];
  }

  void _preserveLocalMessage(Message message) {
    if (_refreshing) {
      _changedDuringRefresh.add(message.id);
      if (message.clientMessageId case final clientMessageId?) {
        _changedDuringRefresh.add(clientMessageId);
      }
    }
  }

  Future<void> edit(String messageId, String text) {
    final scope = _scope;
    return _serializeMessageMutation(messageId, () async {
      if (!_isCurrent(scope) || _revoked) return;
      try {
        final Message updated = await ref
            .read(messagesRepositoryProvider)
            .editMessage(conversationId, messageId, text);
        if (!_isCurrent(scope) || _revoked) return;
        _preserveLocalMessage(updated);
        state = AsyncData<List<Message>>([
          for (final message in state.value ?? <Message>[])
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
        final Message deleted = await ref
            .read(messagesRepositoryProvider)
            .deleteMessage(conversationId, messageId);
        if (!_isCurrent(scope) || _revoked) return;
        _preserveLocalMessage(deleted);
        state = AsyncData<List<Message>>([
          for (final message in state.value ?? <Message>[])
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
    _retryMessages.clear();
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
      final older = result.messages;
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
      _loadedCount = (state.value ?? latest)
          .where((message) => message.status == MessageDeliveryStatus.sent)
          .length;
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
