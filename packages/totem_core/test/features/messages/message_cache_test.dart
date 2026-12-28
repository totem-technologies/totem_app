import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';

class _MemorySecureStorage extends SecureStorage {
  final values = <String, String>{};
  Completer<void>? writeGate;
  Completer<void>? writeStarted;

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    writeStarted?.complete();
    await writeGate?.future;
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

void main() {
  late _MemorySecureStorage storage;
  late MessageCache cache;

  setUp(() {
    storage = _MemorySecureStorage();
    cache = MessageCache(storage);
  });

  test(
    'inbox entries are isolated by account and round-trip through JSON',
    () async {
      const page = ConversationPageSchema(
        count: 0,
        items: [],
        totalUnreadCount: 0,
      );

      await cache.writeInbox('account-a', page);

      check(await cache.readInbox('account-a')).equals(page);
      check(await cache.readInbox('account-b')).isNull();
      check(storage.values.keys.single).contains('message-cache:v1:');
    },
  );

  test('disabled cache does not persist or read storage', () async {
    final disabledCache = MessageCache(storage, enabled: false);
    const page = ConversationPageSchema(
      count: 0,
      items: [],
      totalUnreadCount: 0,
    );

    await disabledCache.writeInbox('account', page);
    await disabledCache.clearAccount('account');

    check(await disabledCache.readInbox('account')).isNull();
    check(storage.values).isEmpty();
  });

  test('returns null for malformed cached JSON', () async {
    await storage.write(
      key: 'message-cache:v1:${base64Url.encode(utf8.encode('account'))}',
      value: '{',
    );

    check(await cache.readInbox('account')).isNull();
  });

  test(
    'evicts old pages when the account entry reaches its item bound',
    () async {
      const page = MessagePageSchema(count: 0, items: []);

      for (var number = 1; number <= 101; number++) {
        await cache.writeMessages('account', 'conversation', number, page);
      }

      check(await cache.readMessages('account', 'conversation', 1)).isNull();
      check(
        await cache.readMessages('account', 'conversation', 101),
      ).equals(page);
      check(
        (jsonDecode(storage.values.values.single) as Map).length,
      ).equals(100);
    },
  );

  test(
    'clear waits for in-flight writes and drops writes during logout',
    () async {
      storage
        ..writeGate = Completer<void>()
        ..writeStarted = Completer<void>();
      const page = ConversationPageSchema(
        count: 0,
        items: [],
        totalUnreadCount: 0,
      );

      final inFlightWrite = cache.writeInbox('account', page);
      await storage.writeStarted!.future;
      final clear = cache.clearAccount('account');
      final concurrentWrite = cache.writeInbox('account', page);
      storage.writeGate!.complete();
      await Future.wait([inFlightWrite, clear, concurrentWrite]);

      check(storage.values).isEmpty();
      check(await cache.readInbox('account')).isNull();
    },
  );
}
