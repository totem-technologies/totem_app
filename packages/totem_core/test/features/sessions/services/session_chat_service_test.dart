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

  test(
    'unverified LiveKit packets are not accepted as Everyone history',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.chat.topic,
          sender: _keeper,
          bytes: utf8.encode(
            jsonEncode({
              'action': 'send',
              'message_id': 'spoofed',
              'message': 'Unverified',
            }),
          ),
        ),
      );
      h.service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.chat.topic,
          bytes: utf8.encode(
            jsonEncode({
              'action': 'send',
              'message_id': 'ambiguous-origin',
              'message': 'Could be server or hidden participant',
            }),
          ),
        ),
      );

      check(h.service.messages).isEmpty();
    },
  );
}
