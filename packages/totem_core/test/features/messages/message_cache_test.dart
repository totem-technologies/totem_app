import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';

class _MemorySecureStorage extends SecureStorage {
  final values = <String, String>{};
  Completer<void>? readGate;
  Completer<void>? readStarted;
  Completer<void>? writeGate;
  Completer<void>? writeStarted;
  int readCount = 0;

  @override
  Future<String?> read({required String key}) async {
    readCount++;
    readStarted?.complete();
    await readGate?.future;
    return values[key];
  }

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

  test('reuses a loaded account snapshot across cache scopes', () async {
    storage
      ..readGate = Completer<void>()
      ..readStarted = Completer<void>();
    const page = ConversationPageSchema(
      count: 0,
      items: [],
      totalUnreadCount: 0,
    );
    const messages = MessagePageSchema(count: 0, items: []);
    storage.values['message-cache:v1:${base64Url.encode(utf8.encode('account'))}'] =
        jsonEncode({
          'inbox': page.toJson(),
          'messages:conversation:1': messages.toJson(),
        });

    final inbox = cache.readInbox('account');
    await storage.readStarted!.future;
    final history = cache.readMessages('account', 'conversation', 1);
    storage.readGate!.complete();
    check(await inbox).equals(page);
    check(await history).equals(messages);

    check(await cache.readInbox('account')).equals(page);
    check(
      await cache.readMessages('account', 'conversation', 1),
    ).equals(messages);
    check(storage.readCount).equals(1);
  });

  test('snapshot reads are not held behind an in-flight write', () async {
    const initial = ConversationPageSchema(
      count: 0,
      items: [],
      totalUnreadCount: 0,
    );
    const updated = ConversationPageSchema(
      count: 1,
      items: [],
      totalUnreadCount: 1,
    );
    await cache.writeInbox('account', initial);
    storage
      ..writeGate = Completer<void>()
      ..writeStarted = Completer<void>();

    final write = cache.writeInbox('account', updated);
    await storage.writeStarted!.future;
    check(await cache.readInbox('account')).equals(initial);
    storage.writeGate!.complete();
    await write;
    check(await cache.readInbox('account')).equals(updated);
  });

  test(
    'clear immediately blocks snapshot reads during an in-flight write',
    () async {
      const initial = ConversationPageSchema(
        count: 0,
        items: [],
        totalUnreadCount: 0,
      );
      const updated = ConversationPageSchema(
        count: 1,
        items: [],
        totalUnreadCount: 1,
      );
      await cache.writeInbox('account', initial);
      storage
        ..writeGate = Completer<void>()
        ..writeStarted = Completer<void>();

      final write = cache.writeInbox('account', updated);
      await storage.writeStarted!.future;
      final clear = cache.clearAccount('account');
      check(await cache.readInbox('account')).isNull();
      storage.writeGate!.complete();
      await Future.wait([write, clear]);
      check(storage.values).isEmpty();
    },
  );

  test(
    'missing storage reads are retried instead of cached as empty',
    () async {
      check(await cache.readInbox('account')).isNull();
      const page = ConversationPageSchema(
        count: 0,
        items: [],
        totalUnreadCount: 0,
      );
      await storage.write(
        key: 'message-cache:v1:${base64Url.encode(utf8.encode('account'))}',
        value: jsonEncode({'inbox': page.toJson()}),
      );

      check(await cache.readInbox('account')).equals(page);
      check(storage.readCount).equals(2);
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
