import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/services/session_chat_service.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../transport/fake_session_transport.dart';

const _keeper = ParticipantInfo(
  sid: 'keeper-sid',
  identity: 'keeper',
  name: 'Keeper',
);
const _participant = ParticipantInfo(
  sid: 'participant-sid',
  identity: 'participant',
  name: 'Participant',
);

class _Harness {
  _Harness({bool keeper = false}) {
    connection = FakeSessionTransport()
      ..localIdentity = keeper ? 'keeper' : 'participant'
      ..connectionState = SessionTransportConnectionState.connected
      ..participants = [_keeper, _participant];
    service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => connection.localIdentity == 'keeper',
      isChatOpen: () => true,
      sendEveryoneMessage: (request) async => requests.add(request),
      now: () => DateTime.fromMillisecondsSinceEpoch(1234),
      createId: () => 'message-${requests.length}',
    );
  }

  late final FakeSessionTransport connection;
  late final SessionChatService service;
  final requests = <EveryoneMessageRequest>[];

  Future<void> dispose() async {
    service.dispose();
    await connection.dispose();
  }
}

void main() {
  test('Keeper sends Everyone through the server API', () async {
    final h = _Harness(keeper: true);
    addTearDown(h.dispose);

    check(await h.service.send('Hello everyone')).equals(ChatSendOutcome.sent);
    check(h.requests).length.equals(1);
    check(h.requests.single.toJson()).deepEquals({
      'action': 'send',
      'message_id': 'message-0',
      'message': 'Hello everyone',
    });
    check(h.connection.publications).isEmpty();
    check(h.service.messages.single.message).equals('Hello everyone');
    h.service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        bytes: utf8.encode(
          jsonEncode({
            'action': 'send',
            'message_id': 'message-0',
            'message': 'Hello everyone',
          }),
        ),
      ),
    );
    check(h.service.messages).length.equals(1);
  });

  test(
    'server echo during API send reconciles to locally owned history',
    () async {
      final connection = FakeSessionTransport()
        ..localIdentity = 'keeper'
        ..connectionState = SessionTransportConnectionState.connected
        ..participants = [_keeper];
      final requestStarted = Completer<void>();
      final response = Completer<void>();
      final service = SessionChatService(
        transport: () => connection,
        keeperIdentity: () => 'keeper',
        isKeeper: () => true,
        isChatOpen: () => true,
        sendEveryoneMessage: (_) {
          requestStarted.complete();
          return response.future;
        },
        createId: () => 'racing-message',
      );
      addTearDown(service.dispose);
      addTearDown(connection.dispose);

      final sending = service.send('Race');
      await requestStarted.future;
      service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.everyoneMessage.topic,
          bytes: utf8.encode(
            jsonEncode({
              'action': 'send',
              'message_id': 'racing-message',
              'message': 'Race',
            }),
          ),
        ),
      );
      check(service.messages.single.sender).isTrue();
      check(service.messages.single.isOwnedBy('keeper')).isTrue();
      service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.everyoneMessage.topic,
          bytes: utf8.encode(
            jsonEncode({'action': 'unsend', 'message_id': 'racing-message'}),
          ),
        ),
      );
      check(service.messages).isEmpty();
      response.complete();

      check(await sending).equals(ChatSendOutcome.sent);
      check(service.messages).isEmpty();
    },
  );

  test('send echo before API failure confirms the send', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected
      ..participants = [_keeper];
    final error = StateError('response timed out');
    late SessionChatService service;
    service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (_) async {
        service.receive(
          SessionTransportPacket(
            topic: SessionCommunicationTopics.everyoneMessage.topic,
            bytes: utf8.encode(
              jsonEncode({
                'action': 'send',
                'message_id': 'echoed-send',
                'message': 'Confirmed',
              }),
            ),
          ),
        );
        throw error;
      },
      createId: () => 'echoed-send',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);

    check(await service.send('Confirmed')).equals(ChatSendOutcome.sent);
    check(service.lastError).isNull();
    check(service.messages).length.equals(1);
    check(service.messages.single.isOwnedBy('keeper')).isTrue();
  });

  test('separate identical successful sends receive different IDs', () async {
    final h = _Harness(keeper: true);
    addTearDown(h.dispose);

    await h.service.send('Again');
    await h.service.send('Again');

    check(
      h.requests.map((request) => request.messageId),
    ).deepEquals(['message-0', 'message-1']);
  });

  test(
    'closing the panel does not cancel a send in an active session',
    () async {
      final connection = FakeSessionTransport()
        ..localIdentity = 'keeper'
        ..connectionState = SessionTransportConnectionState.connected;
      var panelOpen = true;
      const sessionActive = true;
      final response = Completer<void>();
      final service = SessionChatService(
        transport: () => connection,
        keeperIdentity: () => 'keeper',
        isKeeper: () => true,
        isChatOpen: () => sessionActive,
        sendEveryoneMessage: (_) => response.future,
        createId: () => 'panel-closed-message',
      );
      addTearDown(service.dispose);
      addTearDown(connection.dispose);

      final sending = service.send('Still in session');
      panelOpen = false;
      check(panelOpen).isFalse();
      response.complete();

      check(await sending).equals(ChatSendOutcome.sent);
      check(service.messages.single.message).equals('Still in session');
    },
  );

  test('failed Everyone retry reuses its ID and succeeds once', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected;
    final requests = <EveryoneMessageRequest>[];
    var fail = true;
    final service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (request) async {
        requests.add(request);
        if (fail) throw StateError('ambiguous response');
      },
      createId: () => 'stable-message-id',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);

    check(await service.send('Retry me')).equals(ChatSendOutcome.failed);
    fail = false;
    check(await service.send('Retry me')).equals(ChatSendOutcome.sent);
    check(
      requests.map((request) => request.messageId),
    ).deepEquals(['stable-message-id', 'stable-message-id']);
    check(service.messages).length.equals(1);
  });

  test('late send echo confirms a failed request before retry', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected
      ..participants = [_keeper];
    final requests = <EveryoneMessageRequest>[];
    final service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (request) async {
        requests.add(request);
        throw StateError('response timed out');
      },
      createId: () => 'late-echo-message',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);

    check(
      await service.send('Echo arrived late'),
    ).equals(ChatSendOutcome.failed);
    service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        bytes: utf8.encode(
          jsonEncode({
            'action': 'send',
            'message_id': 'late-echo-message',
            'message': 'Echo arrived late',
          }),
        ),
      ),
    );

    check(service.messages).length.equals(1);
    check(service.messages.single.isOwnedBy('keeper')).isTrue();
    check(await service.send('Echo arrived late')).equals(ChatSendOutcome.sent);
    check(requests).length.equals(1);
    check(service.messages).length.equals(1);
  });

  test(
    'multiple ambiguous sends retain their own IDs until late echoes',
    () async {
      final connection = FakeSessionTransport()
        ..localIdentity = 'keeper'
        ..connectionState = SessionTransportConnectionState.connected
        ..participants = [_keeper];
      final requests = <EveryoneMessageRequest>[];
      var nextId = 0;
      final service = SessionChatService(
        transport: () => connection,
        keeperIdentity: () => 'keeper',
        isKeeper: () => true,
        isChatOpen: () => true,
        sendEveryoneMessage: (request) async {
          requests.add(request);
          throw StateError('response timed out');
        },
        createId: () => 'ambiguous-${nextId++}',
      );
      addTearDown(service.dispose);
      addTearDown(connection.dispose);

      check(await service.send('First pending')).equals(ChatSendOutcome.failed);
      check(
        await service.send('Second pending'),
      ).equals(ChatSendOutcome.failed);
      for (final (id, text) in [
        ('ambiguous-0', 'First pending'),
        ('ambiguous-1', 'Second pending'),
      ]) {
        service.receive(
          SessionTransportPacket(
            topic: SessionCommunicationTopics.everyoneMessage.topic,
            bytes: utf8.encode(
              jsonEncode({'action': 'send', 'message_id': id, 'message': text}),
            ),
          ),
        );
      }

      check(service.messages).length.equals(2);
      check(
        service.messages.every((message) => message.isOwnedBy('keeper')),
      ).isTrue();
      check(await service.send('First pending')).equals(ChatSendOutcome.sent);
      check(await service.send('Second pending')).equals(ChatSendOutcome.sent);
      check(requests).length.equals(2);
      check(service.messages).length.equals(2);
    },
  );

  test('Everyone message length uses Unicode code points', () async {
    final h = _Harness(keeper: true);
    addTearDown(h.dispose);

    check(await h.service.send('${'x' * 1999}😀')).equals(ChatSendOutcome.sent);
    check(
      await h.service.send('${'x' * 1999}😀x'),
    ).equals(ChatSendOutcome.invalidMessage);
    check(h.requests).length.equals(1);
  });

  test('non-Keeper cannot send an Everyone message', () async {
    final h = _Harness();
    addTearDown(h.dispose);

    check(
      await h.service.send('Not authorized'),
    ).equals(ChatSendOutcome.unauthorized);
    check(h.requests).isEmpty();
    check(h.service.messages).isEmpty();
  });

  test('failed server send does not add local history', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected
      ..participants = [_keeper];
    final error = StateError('API unavailable');
    final service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (_) => Future<void>.error(error),
      createId: () => 'message-1',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);

    check(await service.send('Retry')).equals(ChatSendOutcome.failed);
    check(service.messages).isEmpty();
    check(service.lastError).identicalTo(error);
  });

  test(
    'unsend uses the server API and removes local history on success',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);
      await h.service.send('Remove this');

      check(
        await h.service.unsend(h.service.messages.single),
      ).equals(ChatSendOutcome.sent);
      check(h.requests.map((request) => request.toJson())).deepEquals([
        {'action': 'send', 'message_id': 'message-0', 'message': 'Remove this'},
        {'action': 'unsend', 'message_id': 'message-0'},
      ]);
      check(h.service.messages).isEmpty();
      check(h.connection.publications).isEmpty();
    },
  );

  test('unsend echo before API failure confirms the unsend', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected;
    late SessionChatService service;
    service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (request) async {
        if (request.action == EveryoneMessageRequestAction.unsend) {
          service.receive(
            SessionTransportPacket(
              topic: SessionCommunicationTopics.everyoneMessage.topic,
              bytes: utf8.encode(
                jsonEncode({
                  'action': 'unsend',
                  'message_id': request.messageId,
                }),
              ),
            ),
          );
          throw StateError('response timed out');
        }
      },
      createId: () => 'echoed-unsend',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);
    await service.send('Remove after echo');

    final message = service.messages.single;
    check(await service.unsend(message)).equals(ChatSendOutcome.sent);
    check(service.messages).isEmpty();
    check(service.lastError).isNull();
  });

  test('concurrent unsends deduplicate and resolve from server echo', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected;
    final response = Completer<void>();
    var unsendRequests = 0;
    late SessionChatService service;
    service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (request) {
        if (request.action == EveryoneMessageRequestAction.unsend) {
          unsendRequests++;
          return response.future;
        }
        return Future<void>.value();
      },
      createId: () => 'deduplicated-unsend',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);
    await service.send('Remove once');
    final message = service.messages.single;

    final first = service.unsend(message);
    final second = service.unsend(message);
    service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        bytes: utf8.encode(
          jsonEncode({'action': 'unsend', 'message_id': message.id}),
        ),
      ),
    );
    response.completeError(StateError('response timed out'));

    check(await first).equals(ChatSendOutcome.sent);
    check(await second).equals(ChatSendOutcome.sent);
    check(unsendRequests).equals(1);
    check(service.messages).isEmpty();
  });

  test('failed unsend keeps history and exposes a failed outcome', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected;
    final service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (request) async {
        if (request.action == EveryoneMessageRequestAction.unsend) {
          throw StateError('API unavailable');
        }
      },
      createId: () => 'message-to-unsend',
    );
    addTearDown(service.dispose);
    addTearDown(connection.dispose);
    await service.send('Keep this visible');

    check(
      await service.unsend(service.messages.single),
    ).equals(ChatSendOutcome.failed);
    check(service.messages.single.message).equals('Keep this visible');
    check(service.lastError).isA<StateError>();
  });

  test('server Everyone events are parsed, deduplicated, and unsent', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    final sent = SessionTransportPacket(
      topic: SessionCommunicationTopics.everyoneMessage.topic,
      bytes: utf8.encode(
        jsonEncode({
          'action': 'send',
          'message_id': 'server-message',
          'message': 'Hello from the keeper',
        }),
      ),
    );

    h.service.receive(sent);
    h.service.receive(sent);
    check(h.service.messages).length.equals(1);
    check(h.service.messages.single.message).equals('Hello from the keeper');
    check(h.service.messages.single.senderIdentity).equals('keeper');

    h.service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        bytes: utf8.encode(
          jsonEncode({'action': 'unsend', 'message_id': 'server-message'}),
        ),
      ),
    );
    h.service.receive(sent);
    check(h.service.messages).isEmpty();
  });

  test('known LiveKit participants cannot publish Everyone history', () async {
    final h = _Harness();
    addTearDown(h.dispose);

    h.service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        sender: _keeper,
        senderIdentity: _keeper.identity,
        bytes: utf8.encode(
          jsonEncode({
            'action': 'send',
            'message_id': 'spoofed',
            'message': 'Unverified',
          }),
        ),
      ),
    );
    check(h.service.messages).isEmpty();
  });

  test('disposal cancels the result of an in-flight Everyone send', () async {
    final connection = FakeSessionTransport()
      ..localIdentity = 'keeper'
      ..connectionState = SessionTransportConnectionState.connected;
    final requestStarted = Completer<void>();
    final response = Completer<void>();
    final service = SessionChatService(
      transport: () => connection,
      keeperIdentity: () => 'keeper',
      isKeeper: () => true,
      isChatOpen: () => true,
      sendEveryoneMessage: (_) {
        requestStarted.complete();
        return response.future;
      },
      createId: () => 'disposed-message',
    );

    final sending = service.send('Dispose race');
    await requestStarted.future;
    service.dispose();
    response.complete();

    check(await sending).equals(ChatSendOutcome.disconnected);
    check(service.messages).isEmpty();
    await connection.dispose();
  });

  test('disposed service ignores later Everyone events', () async {
    final h = _Harness();
    h.service.dispose();
    addTearDown(h.connection.dispose);

    h.service.receive(
      SessionTransportPacket(
        topic: SessionCommunicationTopics.everyoneMessage.topic,
        bytes: utf8.encode(
          jsonEncode({
            'action': 'send',
            'message_id': 'late',
            'message': 'Late event',
          }),
        ),
      ),
    );
    check(h.service.messages).isEmpty();
  });
}
