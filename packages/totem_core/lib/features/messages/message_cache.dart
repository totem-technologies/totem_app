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
  static const int _maxCachedAccounts = 8;
  final SecureStorage _storage;
  final Map<String, Future<void>> _operations = {};
  final Map<String, Map<String, dynamic>> _snapshots = {};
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
    _snapshots.remove(account);
    return _enqueue(account, () async {
      try {
        await _storage.delete(key: _key(account));
      } finally {
        _snapshots.remove(account);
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
    if (!enabled || (_clearRequests[account] ?? 0) > 0) {
      return Future<T?>.value();
    }
    final snapshot = _takeSnapshot(account);
    if (snapshot != null) {
      return Future<T?>.value(_decode(snapshot, scope, decode));
    }
    return _enqueue(account, () async {
      if ((_clearRequests[account] ?? 0) > 0) return null;
      try {
        final entries = await _load(account);
        return _decode(entries, scope, decode);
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
        final storedEntries = await _load(account);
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
        _remember(account, entries);
      } catch (_) {
        // Cache writes are best-effort; they must not break message operations.
      }
    });
  }

  Future<Map<String, dynamic>> _load(String account) async {
    final cached = _takeSnapshot(account);
    if (cached != null) return cached;

    try {
      final raw = await _storage.read(key: _key(account));
      if (raw == null || utf8.encode(raw).length > _maxPayloadBytes) {
        return {};
      }
      final entries = jsonDecode(raw) as Map<String, dynamic>;
      _remember(account, entries);
      return entries;
    } catch (_) {
      // Corrupt or unavailable cache data is treated as an empty cache.
      return {};
    }
  }

  Map<String, dynamic>? _takeSnapshot(String account) {
    final snapshot = _snapshots.remove(account);
    if (snapshot != null) _remember(account, snapshot);
    return snapshot;
  }

  T? _decode<T>(
    Map<String, dynamic> entries,
    String scope,
    T Function(Map<String, dynamic>) decode,
  ) {
    try {
      final value = entries[scope];
      if (value is! Map<String, dynamic>) return null;
      return decode(value);
    } catch (_) {
      return null;
    }
  }

  void _remember(String account, Map<String, dynamic> entries) {
    _snapshots.remove(account);
    _snapshots[account] = entries;
    if (_snapshots.length > _maxCachedAccounts) {
      _snapshots.remove(_snapshots.keys.first);
    }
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
