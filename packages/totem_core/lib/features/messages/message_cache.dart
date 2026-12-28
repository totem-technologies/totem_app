import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/secure_storage.dart';

final messageCacheProvider = Provider<MessageCache>((ref) {
  return MessageCache(ref.watch(secureStorageProvider), enabled: !kIsWeb);
}, name: 'Message Cache Provider');

/// Small encrypted-at-rest cache for message data on mobile platforms.
///
/// Secure storage uses the platform keystore/keychain; it is not end-to-end
/// encryption. The single account entry is bounded because secure-storage
/// backends are intended for small secrets, not large message histories. Web
/// persistence is disabled because browser secure-storage semantics differ.
/// Desktop support depends on the platform backend. Linux requires libsecret
/// and an available Secret Service/keyring; macOS and Windows use native
/// secure-storage backends.
class MessageCache {
  MessageCache(this._storage, {this.enabled = true});

  final bool enabled;

  static const int _maxPayloadBytes = 1024 * 1024;
  static const int _maxEntries = 100;
  final SecureStorage _storage;
  final Map<String, Future<void>> _operations = {};
  final Map<String, int> _clearRequests = {};

  Future<ConversationPageSchema?> readInbox(String account) =>
      _read(account, 'inbox', ConversationPageSchema.fromJson);

  Future<void> writeInbox(String account, ConversationPageSchema page) =>
      _write(account, 'inbox', page.toJson());

  Future<ConversationSummarySchema?> readConversation(
    String account,
    String id,
  ) => _read(account, 'conversation:$id', ConversationSummarySchema.fromJson);

  Future<void> writeConversation(
    String account,
    ConversationSummarySchema conversation,
  ) =>
      _write(account, 'conversation:${conversation.id}', conversation.toJson());

  Future<MessagePageSchema?> readMessages(
    String account,
    String id,
    int page,
  ) => _read(account, 'messages:$id:$page', MessagePageSchema.fromJson);

  Future<void> writeMessages(
    String account,
    String id,
    int page,
    MessagePageSchema data,
  ) => _write(account, 'messages:$id:$page', data.toJson());

  /// Removes this account's cache and drops writes requested while clearing.
  Future<void> clearAccount(String account) {
    if (!enabled) return Future<void>.value();
    _clearRequests.update(account, (count) => count + 1, ifAbsent: () => 1);
    return _enqueue(account, () async {
      try {
        await _storage.delete(key: _key(account));
      } finally {
        final remaining = _clearRequests[account]! - 1;
        if (remaining == 0) {
          _clearRequests.remove(account);
        } else {
          _clearRequests[account] = remaining;
        }
      }
    });
  }

  String _key(String account) =>
      'message-cache:v1:${base64Url.encode(utf8.encode(account))}';

  Future<T?> _read<T>(
    String account,
    String scope,
    T Function(Map<String, dynamic>) decode,
  ) {
    if (!enabled) return Future<T?>.value();
    return _enqueue(account, () async {
      try {
        final raw = await _storage.read(key: _key(account));
        if (raw == null || utf8.encode(raw).length > _maxPayloadBytes) {
          return null;
        }
        final entries = jsonDecode(raw) as Map<String, dynamic>;
        final value = entries[scope];
        if (value is! Map<String, dynamic>) return null;
        return decode(value);
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> _write(
    String account,
    String scope,
    Map<String, dynamic> data,
  ) async {
    if (!enabled) return;
    await _enqueue(account, () async {
      if ((_clearRequests[account] ?? 0) > 0) return;
      try {
        final raw = await _storage.read(key: _key(account));
        final storedEntries = raw == null
            ? <String, dynamic>{}
            : jsonDecode(raw) as Map<String, dynamic>;
        final entries = Map<String, dynamic>.from(storedEntries)
          ..remove(scope)
          ..[scope] = data;
        while (entries.length > _maxEntries ||
            utf8.encode(jsonEncode(entries)).length > _maxPayloadBytes) {
          entries.remove(entries.keys.first);
        }
        if (entries.isEmpty) {
          await _storage.delete(key: _key(account));
        } else {
          await _storage.write(key: _key(account), value: jsonEncode(entries));
        }
      } catch (_) {
        // Cache writes are best-effort; they must not break message operations.
      }
    });
  }

  Future<T> _enqueue<T>(String account, Future<T> Function() operation) {
    final previous = _operations[account] ?? Future<void>.value();
    final result = previous.then(
      (_) => operation(),
      onError: (_) => operation(),
    );
    final tail = result.then<void>((_) {}, onError: (_) {});
    _operations[account] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_operations[account], tail)) _operations.remove(account);
      }),
    );
    return result;
  }
}
