import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class _MessagesRepository implements MessagesRepository {
  List<Message> messages = [_message('original')];
  final pages = <int, List<Message>>{};
  Message? editResult;
  Message? deleteResult;
  Future<Message> Function(String text)? onEdit;
  Future<Message> Function()? onDelete;
  StateError? sendError;
  Completer<Message>? sendResult;
  final sent =
      <({String text, String? clientMessageId, String? sessionSlug})>[];
  int reads = 0;
  int totalCount = 1000;
  final requestedPages = <int>[];
  Future<void> Function(int page, int read)? beforeRead;

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    reads++;
    requestedPages.add(page);
    await beforeRead?.call(page, reads);
    return pages[page] ?? messages;
  }

  @override
  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final count = totalCount;
    final messages = await getMessages(
      conversationId,
      page: page,
      perPage: perPage,
    );
    return (messages: messages, count: count);
  }

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    sent.add((
      text: text,
      clientMessageId: clientMessageId,
      sessionSlug: sessionSlug,
    ));
    if (sendError case final error?) throw error;
    if (sendResult case final result?) return await result.future;
    return _message(
      text,
      id: 'sent-$clientMessageId',
    ).copyWith(clientMessageId: clientMessageId, isOwn: true);
  }

  @override
  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) => onEdit?.call(text) ?? Future.syncValue(editResult!);

  @override
  Future<Message> deleteMessage(String conversationId, String messageId) =>
      onDelete?.call() ?? Future.syncValue(deleteResult!);

  @override
  Future<void> markAsRead(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Message _message(
  String? text, {
  String id = 'message',
  String? clientMessageId,
  bool isOwn = false,
  String senderId = 'sender',
}) => Message(
  id: id,
  conversationId: 'conversation',
  senderId: senderId,
  text: text,
  clientMessageId: clientMessageId,
  sentAt: DateTime(2024),
  isOwn: isOwn,
);

void main() {
  test('refresh and edit replace messages with the same id', () async {
    final repository = _MessagesRepository();
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);

    repository.messages = [_message('refreshed')];
    await container.read(provider.notifier).refresh();
    check(
      container.read(provider).requireValue.single.text,
    ).equals('refreshed');

    repository.editResult = _message('edited');
    await container.read(provider.notifier).edit('message', 'edited');
    check(container.read(provider).requireValue.single.text).equals('edited');
  });

  test(
    'delete updates the matching message while retaining other messages',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message('first', id: 'first'),
          _message('second', id: 'second'),
        ];
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      repository.deleteResult = _message(
        null,
        id: 'first',
      ).copyWith(deletedAt: () => DateTime(2025));

      await container.read(provider.notifier).delete('first');

      final messages = container.read(provider).requireValue;
      check(
        messages.map((message) => message.id).toList(),
      ).deepEquals(['first', 'second']);
      check(messages.first.deletedAt).equals(DateTime(2025));
    },
  );

  test(
    'refresh reconciles all loaded pages after page boundaries shift',
    () async {
      final repository = _MessagesRepository()
        ..pages.addAll({
          1: [_message('newest', id: 'newest'), _message('one', id: 'one')],
          2: [_message('two', id: 'two'), _message('three', id: 'three')],
          3: [_message('three', id: 'three')],
          4: [_message('four', id: 'four')],
        });
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();

      repository.pages
        ..[1] = [_message('newest', id: 'newest'), _message('one', id: 'one')]
        ..[2] = [_message('one', id: 'one'), _message('two', id: 'two')]
        ..[3] = [_message('three', id: 'three')]
        ..[4] = [_message('four', id: 'four')];
      await container.read(provider.notifier).refresh();

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newest', 'one', 'two', 'three']);
      check(repository.reads).equals(5);
      await container.read(provider.notifier).loadMore();
      check(repository.requestedPages.last).equals(4);
      check(container.read(provider).requireValue.last.id).equals('four');
    },
  );

  test('refresh follows shifted history beyond one inserted page', () async {
    List<Message> range(String prefix, int start) => [
      for (var index = start; index < start + 50; index++)
        _message('$prefix-$index', id: '$prefix-$index'),
    ];
    final repository = _MessagesRepository()
      ..pages.addAll({1: range('old', 0), 2: range('old', 50)});
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    await container.read(provider.notifier).loadMore();

    repository.totalCount = 1100;
    repository.pages.addAll({
      1: range('new', 0),
      2: range('new', 50),
      3: range('old', 0),
      4: range('old', 50),
    });
    await container.read(provider.notifier).refresh();

    final messages = container.read(provider).requireValue;
    check(messages).length.equals(200);
    check(messages.last.id).equals('old-99');
    check(repository.requestedPages.sublist(2)).deepEquals([1, 2, 3, 4]);
  });

  test('edit completed during refresh wins over stale history', () async {
    final repository = _MessagesRepository();
    final refreshGate = Completer<void>();
    repository.beforeRead = (_, read) async {
      if (read == 2) await refreshGate.future;
    };
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final refresh = notifier.refresh();
    repository.editResult = _message('edited');
    await notifier.edit('message', 'edited');
    refreshGate.complete();
    await refresh;

    check(container.read(provider).requireValue.single.text).equals('edited');

    repository.messages = [_message('new remote edit')];
    await notifier.refresh();
    check(
      container.read(provider).requireValue.single.text,
    ).equals('new remote edit');
  });

  test(
    'delete completed during refresh is not undone by stale history',
    () async {
      final repository = _MessagesRepository();
      final refreshGate = Completer<void>();
      repository.beforeRead = (_, read) async {
        if (read == 2) await refreshGate.future;
      };
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final refresh = notifier.refresh();
      repository.deleteResult = _message(
        null,
      ).copyWith(deletedAt: () => DateTime(2025));
      await notifier.delete('message');
      refreshGate.complete();
      await refresh;

      final deleted = container.read(provider).requireValue.single;
      check(deleted.text).isNull();
      check(deleted.deletedAt).equals(DateTime(2025));

      repository.messages = [_message('later remote version')];
      await notifier.refresh();
      check(
        container.read(provider).requireValue.single.text,
      ).equals('later remote version');
    },
  );

  test(
    'message mutations serialize so stale edits cannot undo deletion',
    () async {
      final repository = _MessagesRepository();
      final firstEdit = Completer<Message>();
      final firstEditStarted = Completer<void>();
      final mutationOrder = <String>[];
      repository
        ..onEdit = (text) {
          mutationOrder.add('edit:$text');
          if (text == 'first') firstEditStarted.complete();
          if (text == 'first') return firstEdit.future;
          return Future.syncValue(_message(text));
        }
        ..onDelete = () {
          mutationOrder.add('delete');
          return Future.syncValue(
            _message(null).copyWith(deletedAt: () => DateTime(2025)),
          );
        };
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final first = notifier.edit('message', 'first');
      final second = notifier.edit('message', 'second');
      final deletion = notifier.delete('message');
      await firstEditStarted.future;
      check(mutationOrder).deepEquals(['edit:first']);

      firstEdit.complete(_message('first'));
      await first;
      await second;
      await deletion;

      check(mutationOrder).deepEquals(['edit:first', 'edit:second', 'delete']);
      final message = container.read(provider).requireValue.single;
      check(message.text).isNull();
      check(message.deletedAt).equals(DateTime(2025));
    },
  );

  test('pending send added during refresh survives reconciliation', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final refreshGate = Completer<void>();
    repository.beforeRead = (_, read) async {
      if (read == 2) await refreshGate.future;
    };
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    final refresh = notifier.refresh();
    await check(notifier.send('queued')).throws<StateError>();
    refreshGate.complete();
    await refresh;

    final messages = container.read(provider).requireValue;
    check(messages.first.text).equals('queued');
    check(messages.first.status).equals(MessageDeliveryStatus.failed);
  });

  test(
    'rebuild releases a refresh lock held by the previous account',
    () async {
      final repository = _MessagesRepository();
      final refreshGate = Completer<void>();
      repository.beforeRead = (_, read) async {
        if (read == 2) await refreshGate.future;
      };
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      final oldRefresh = container.read(provider.notifier).refresh();
      container.invalidate(provider);
      await container.read(provider.future);
      await container.read(provider.notifier).refresh();
      refreshGate.complete();
      await oldRefresh;

      check(repository.reads).equals(4);
    },
  );

  test(
    'stale initial page cannot overwrite active generation counters',
    () async {
      final repository = _MessagesRepository()..totalCount = 1;
      final initialGate = Completer<void>();
      repository.beforeRead = (_, read) async {
        if (read == 1) await initialGate.future;
      };
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      final staleInitial = container.read(provider.future);
      repository.totalCount = 1000;
      container.invalidate(provider);
      await container.read(provider.future);

      initialGate.complete();
      await staleInitial;
      await container.read(provider.notifier).loadMore();

      check(repository.requestedPages.last).equals(2);
    },
  );

  test(
    'late send response does not overwrite canonical refreshed message',
    () async {
      final repository = _MessagesRepository()
        ..sendResult = Completer<Message>();
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      final sending = notifier.send('original outgoing text');
      final pending = container.read(provider).requireValue.first;
      final canonical = _message(
        null,
        id: 'server-message',
        clientMessageId: pending.clientMessageId,
        isOwn: true,
        senderId: 'me',
      ).copyWith(deletedAt: () => DateTime(2025));
      repository.messages = [canonical, _message('original')];
      await notifier.refresh();
      repository.sendResult!.complete(
        _message(
          'original outgoing text',
          id: 'server-message',
          clientMessageId: pending.clientMessageId,
          isOwn: true,
          senderId: 'me',
        ),
      );
      await sending;

      final message = container.read(provider).requireValue.first;
      check(message.id).equals('server-message');
      check(message.text).isNull();
      check(message.deletedAt).equals(DateTime(2025));
    },
  );

  test(
    'does not deduplicate another sender with a matching client id',
    () async {
      final repository = _MessagesRepository()
        ..messages = [
          _message(
            'own',
            id: 'own',
            clientMessageId: 'same-client-id',
            isOwn: true,
            senderId: 'me',
          ),
          _message(
            'remote',
            id: 'remote',
            clientMessageId: 'same-client-id',
            senderId: 'someone-else',
          ),
        ];
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);

      await container.read(provider.notifier).refresh();

      check(container.read(provider).requireValue).length.equals(2);
    },
  );

  test(
    'refresh removes deleted content instead of restoring stale tail',
    () async {
      final repository = _MessagesRepository()
        ..pages.addAll({
          1: [
            _message('newest', id: 'newest'),
            _message('middle', id: 'middle'),
          ],
          2: [_message('deleted', id: 'deleted')],
        });
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();
      repository.pages
        ..[1] = [
          _message('newest', id: 'newest'),
          _message('middle', id: 'middle'),
        ]
        ..[2] = [];

      await container.read(provider.notifier).refresh();

      check(
        container
            .read(provider)
            .requireValue
            .map((message) => message.id)
            .toList(),
      ).deepEquals(['newest', 'middle']);
    },
  );

  test('retry reuses the failed send client id', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);

    await check(
      container.read(provider.notifier).send('reply'),
    ).throws<StateError>();
    final firstClientId = repository.sent.single.clientMessageId;
    repository.sendError = null;
    await container.read(provider.notifier).retry();

    check(
      repository.sent.map((call) => call.clientMessageId).toList(),
    ).deepEquals([firstClientId, firstClientId]);
    check(container.read(provider).requireValue.first.text).equals('reply');
    check(container.read(provider).requireValue).length.equals(2);
    check(
      container.read(provider).requireValue.first.status,
    ).equals(MessageDeliveryStatus.sent);
  });

  test('sends optimistically and keeps independent retry ids', () async {
    final repository = _MessagesRepository()..sendError = StateError('offline');
    final container = ProviderContainer(
      overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = threadProvider('conversation');
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);

    await check(
      notifier.send('first', sessionSlug: 'room'),
    ).throws<StateError>();
    await check(notifier.send('second')).throws<StateError>();
    final failed = container.read(provider).requireValue;
    check(
      failed.where((message) => message.status == MessageDeliveryStatus.failed),
    ).length.equals(2);

    repository.sendError = null;
    final firstId = repository.sent.first.clientMessageId!;
    await notifier.retry(firstId);
    final retried = repository.sent.last;
    check(retried.clientMessageId).equals(firstId);
    check(retried.sessionSlug).equals('room');
    check(
      container
          .read(provider)
          .requireValue
          .where((message) => message.text == 'first'),
    ).length.equals(1);
  });

  test(
    'revoked thread clears messages and ignores subsequent operations',
    () async {
      final repository = _MessagesRepository();
      final container = ProviderContainer(
        overrides: [messagesRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final provider = threadProvider('conversation');
      await container.read(provider.future);
      container.read(provider.notifier).clear();
      check(container.read(provider.notifier).isRevoked).isTrue();

      await container.read(provider.notifier).refresh();
      await container.read(provider.notifier).retry();
      await container.read(provider.notifier).edit('message', 'ignored');
      await container.read(provider.notifier).delete('message');
      await container.read(provider.notifier).acknowledgeRead();
      await check(
        container.read(provider.notifier).send('blocked'),
      ).throws<StateError>();

      check(container.read(provider).requireValue).isEmpty();
      check(repository.reads).equals(1);
      check(repository.sent).isEmpty();
    },
  );
}
