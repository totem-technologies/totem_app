import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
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
const _other = ParticipantInfo(
  sid: 'other-sid',
  identity: 'other',
  name: 'Other',
);

SessionTransportPacket _packet({
  String id = 'message',
  ParticipantInfo? sender = _keeper,
  String? recipient,
  int timestamp = 100,
  String topic = 'lk-chat-topic',
}) => SessionTransportPacket(
  topic: topic,
  sender: sender,
  bytes: utf8.encode(
    jsonEncode({
      'message': 'Hello',
      'id': id,
      'timestamp': timestamp,
      'recipientIdentity': ?recipient,
    }),
  ),
);

SessionTransportPacket _delivered(
  SessionTransportPacket packet, {
  ParticipantInfo sender = _keeper,
}) => SessionTransportPacket(
  topic: packet.topic,
  bytes: packet.bytes,
  senderIdentity: sender.identity,
);

class _GatedTransport extends FakeSessionTransport {
  final started = Completer<void>();
  final completion = Completer<void>();

  @override
  Future<void> publish(SessionTransportPacket packet) async {
    started.complete();
    await completion.future;
    await super.publish(packet);
  }
}

class _Harness {
  _Harness({
    bool keeper = false,
    String? identity,
    String sessionSlug = 'session',
    FakeSessionTransport? transport,
    String? Function()? localIdentity,
  }) {
    connection = transport ?? FakeSessionTransport();
    connection!
      ..localIdentity = identity ?? (keeper ? 'keeper' : 'participant')
      ..connectionState = SessionTransportConnectionState.connected
      ..participants = [_keeper, _participant, _other];
    service = SessionChatService(
      sessionSlug: sessionSlug,
      transport: () => connection,
      keeperIdentity: () => keeperIdentity,
      isKeeper: () => connection?.localIdentity == keeperIdentity,
      isChatOpen: () => isChatOpen,
      localIdentity: localIdentity,
      now: () => DateTime.fromMillisecondsSinceEpoch(1234),
      createId: () => 'outgoing-${_ids++}',
    );
  }

  String keeperIdentity = 'keeper';
  bool isChatOpen = true;
  int _ids = 0;
  FakeSessionTransport? connection;
  late final SessionChatService service;

  Future<void> dispose() async {
    service.dispose();
    await connection?.dispose();
  }
}

void main() {
  test('unread ordering follows latest arrival across interleaved threads', () {
    final h = _Harness();
    addTearDown(h.dispose);

    h.service
      ..add(
        const SessionChatMessage(
          id: 'private-first',
          message: 'first',
          timestamp: 1,
          sender: false,
          senderIdentity: 'keeper',
          recipientIdentity: 'participant',
        ),
      )
      ..add(
        const SessionChatMessage(
          id: 'everyone',
          message: 'everyone',
          timestamp: 2,
          sender: false,
          senderIdentity: 'keeper',
        ),
      )
      ..add(
        const SessionChatMessage(
          id: 'private-latest',
          message: 'latest',
          timestamp: 3,
          sender: false,
          senderIdentity: 'keeper',
          recipientIdentity: 'participant',
        ),
      );

    check(h.service.unreadThreads).deepEquals([null, 'keeper']);
  });

  test(
    'rapid unread additions and removals retain remaining arrival order',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final snapshots = <List<String?>>[];
      final received = Completer<void>();
      final subscription = h.service.unreadSnapshots.listen((snapshot) {
        snapshots.add(snapshot);
        if (snapshots.length == 5) received.complete();
      });
      addTearDown(subscription.cancel);

      h.service
        ..add(
          const SessionChatMessage(
            id: 'everyone-old',
            message: 'old',
            timestamp: 1,
            sender: false,
            senderIdentity: 'keeper',
          ),
        )
        ..add(
          const SessionChatMessage(
            id: 'private',
            message: 'private',
            timestamp: 2,
            sender: false,
            senderIdentity: 'keeper',
            recipientIdentity: 'participant',
          ),
        )
        ..add(
          const SessionChatMessage(
            id: 'everyone-new',
            message: 'new',
            timestamp: 3,
            sender: false,
            senderIdentity: 'keeper',
          ),
        );
      h.service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.chatUnsend.topic,
          senderIdentity: 'keeper',
          bytes: utf8.encode(
            jsonEncode({'sessionSlug': 'session', 'id': 'everyone-new'}),
          ),
        ),
      );
      await received.future;

      check(snapshots.last).deepEquals([null, 'keeper']);
      check(h.service.unreadThreads).deepEquals([null, 'keeper']);
    },
  );

  test('messages in the visible thread stay read until visibility changes', () {
    final h = _Harness();
    addTearDown(h.dispose);
    h.service.setChatVisibility(visible: true, thread: 'keeper');
    h.service.add(
      const SessionChatMessage(
        id: 'visible',
        message: 'visible',
        timestamp: 1,
        sender: false,
        senderIdentity: 'keeper',
        recipientIdentity: 'participant',
      ),
    );
    check(h.service.unreadThreads).isEmpty();

    h.service.setChatVisibility(visible: false);
    h.service.add(
      const SessionChatMessage(
        id: 'hidden',
        message: 'hidden',
        timestamp: 2,
        sender: false,
        senderIdentity: 'keeper',
        recipientIdentity: 'participant',
      ),
    );
    check(h.service.unreadThreads).deepEquals(['keeper']);
  });

  test('resetUnread clears stale visibility before a rejoin', () {
    final h = _Harness();
    addTearDown(h.dispose);
    h.service.setChatVisibility(visible: true, thread: 'keeper');

    h.service
      ..resetUnread()
      ..add(
        const SessionChatMessage(
          id: 'after-rejoin',
          message: 'new message',
          timestamp: 1,
          sender: false,
          senderIdentity: 'keeper',
          recipientIdentity: 'participant',
        ),
      );

    check(h.service.unreadThreads).deepEquals(['keeper']);
  });

  test('private messages use the configured local identity fallback', () {
    final h = _Harness(localIdentity: () => 'participant');
    addTearDown(h.dispose);
    h.connection!.localIdentity = null;

    h.service.receive(_packet(recipient: 'participant'));

    check(h.service.messages).length.equals(1);
  });

  test('same-slug service replacement starts with an empty unread ledger', () {
    final first = _Harness(sessionSlug: 'same');
    final second = _Harness(sessionSlug: 'same');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    first.service.markUnread('keeper');

    check(first.service.unreadThreads).deepEquals(['keeper']);
    first.service.resetUnread();
    check(first.service.unreadThreads).isEmpty();
    check(second.service.unreadThreads).isEmpty();
  });

  test(
    'Keeper broadcasts reliably and sends private packets only to their recipient',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);

      check(await h.service.send('For everyone')).equals(ChatSendOutcome.sent);
      check(
        await h.service.send(
          'For one person',
          recipientIdentity: 'participant',
        ),
      ).equals(ChatSendOutcome.sent);

      final publications = h.connection!.publications;
      check(publications).length.equals(2);
      check(publications.every((packet) => packet.reliable)).isTrue();
      check(
        publications.every(
          (packet) => packet.topic == SessionCommunicationTopics.chat.topic,
        ),
      ).isTrue();
      check(publications.first.recipients).isEmpty();
      check(publications.last.recipients).deepEquals(['participant']);
      final payload =
          jsonDecode(utf8.decode(publications.last.bytes))
              as Map<String, dynamic>;
      check(payload['recipientIdentity']).equals('participant');
      check(payload['id']).equals('outgoing-1');
      check(payload['timestamp']).equals(1234);
      check(
        h.service.messages.map((message) => message.message),
      ).deepEquals(['For everyone', 'For one person']);
    },
  );

  test(
    'participants can send privately to the Keeper, but cannot broadcast or address another participant',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      check(
        await h.service.send('Broadcast'),
      ).equals(ChatSendOutcome.unauthorized);
      check(
        await h.service.send('Wrong recipient', recipientIdentity: 'other'),
      ).equals(ChatSendOutcome.invalidRecipient);
      check(
        await h.service.send('For Keeper', recipientIdentity: 'keeper'),
      ).equals(ChatSendOutcome.sent);

      check(h.connection!.publications).length.equals(1);
      check(
        h.connection!.publications.single.recipients,
      ).deepEquals(['keeper']);
      check(h.service.messages.single.recipientIdentity).equals('keeper');
    },
  );

  test('Keeper cannot send to themselves or a departed participant', () async {
    final h = _Harness(keeper: true);
    addTearDown(h.dispose);

    check(
      await h.service.send('Self', recipientIdentity: 'keeper'),
    ).equals(ChatSendOutcome.invalidRecipient);
    check(
      await h.service.send('Missing', recipientIdentity: 'departed'),
    ).equals(ChatSendOutcome.invalidRecipient);
    h.connection!.participants = [_keeper, _other];
    check(
      await h.service.send('Left meanwhile', recipientIdentity: 'participant'),
    ).equals(ChatSendOutcome.invalidRecipient);

    check(h.connection!.publications).isEmpty();
    check(h.service.messages).isEmpty();
  });

  test(
    'publication failure preserves message history and exposes a retryable outcome',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);
      final failure = Exception('transport unavailable');
      h.connection!.publishFailure = failure;

      check(await h.service.send('Retry me')).equals(ChatSendOutcome.failed);
      check(h.service.messages).isEmpty();
      check(h.service.lastError).identicalTo(failure);
      h.service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.chat.topic,
          sender: _keeper,
          bytes: [0xff],
        ),
      );
      check(h.service.lastError).identicalTo(failure);

      h.connection!.publishFailure = null;
      check(await h.service.send('Retry me')).equals(ChatSendOutcome.sent);
      check(h.service.messages).length.equals(1);
      check(h.service.lastError).isNull();
    },
  );

  test(
    'disconnected and empty messages never publish or add local history',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);

      check(await h.service.send('   ')).equals(ChatSendOutcome.invalidMessage);
      h.connection!.connectionState =
          SessionTransportConnectionState.disconnected;
      check(
        await h.service.send('Offline'),
      ).equals(ChatSendOutcome.disconnected);

      check(h.connection!.publications).isEmpty();
      check(h.service.messages).isEmpty();
    },
  );

  test(
    'Everyone receive validation rejects non-Keepers and unknown senders before deduplication',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.service
        ..receive(_packet(sender: _other))
        ..receive(_packet(sender: null))
        ..receive(_packet());

      check(h.service.messages).length.equals(1);
      check(h.service.messages.single.participant?.identity).equals('keeper');
      check(h.service.messages.single.isEveryoneThread).isTrue();
    },
  );

  test(
    'participant receives only private messages addressed to them by the Keeper',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.service
        ..receive(_packet(id: 'other-target', recipient: 'other'))
        ..receive(_packet(id: 'peer', sender: _other, recipient: 'participant'))
        ..receive(
          _packet(id: 'unknown', sender: null, recipient: 'participant'),
        )
        ..receive(_packet(id: 'accepted', recipient: 'participant'));

      check(
        h.service.messages.map((message) => message.id),
      ).deepEquals(['accepted']);
      check(
        h.service.messages.single.threadTargetFor('participant'),
      ).equals('keeper');
    },
  );

  test(
    'Keeper receives private participant messages only when addressed to the Keeper',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);

      h.service
        ..receive(
          _packet(id: 'peer-target', sender: _participant, recipient: 'other'),
        )
        ..receive(_packet(id: 'self', recipient: 'keeper'))
        ..receive(
          _packet(id: 'accepted', sender: _participant, recipient: 'keeper'),
        );

      check(
        h.service.messages.map((message) => message.id),
      ).deepEquals(['accepted']);
      check(
        h.service.messages.single.threadTargetFor('keeper'),
      ).equals('participant');
    },
  );

  test(
    'message snapshots start with current state and preserve later event order',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.service.receive(_packet(id: 'before-subscription'));
      final snapshots = <List<SessionChatMessage>>[];
      final receivedAll = Completer<void>();
      final subscription = h.service.messageSnapshots.listen((messages) {
        snapshots.add(messages);
        if (snapshots.length == 3) receivedAll.complete();
      });
      h.service
        ..receive(_packet(id: 'first'))
        ..receive(_packet(id: 'second'));
      await receivedAll.future;

      check(
        snapshots.map(
          (messages) => messages.map((message) => message.id).toList(),
        ),
      ).deepEquals([
        ['before-subscription'],
        ['before-subscription', 'first'],
        ['before-subscription', 'first', 'second'],
      ]);

      await subscription.cancel();
      h.service.receive(_packet(id: 'after-cancel'));
      check(snapshots).length.equals(3);
    },
  );

  test(
    'duplicates do not notify and delayed timestamps preserve unread arrival order',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      var updates = 0;
      void changed() {
        updates++;
      }

      h.service.addListener(changed);
      addTearDown(() => h.service.removeListener(changed));

      h.service
        ..receive(_packet(id: 'newer', timestamp: 200))
        ..receive(_packet(id: 'older', timestamp: 100))
        ..receive(_packet(id: 'newer', timestamp: 200));

      check(
        h.service.messages.map((message) => message.id),
      ).deepEquals(['newer', 'older']);
      check(
        h.service.messages.map((message) => message.timestamp),
      ).deepEquals([200, 100]);
      check(updates).equals(2);
    },
  );

  test(
    'admission packets and malformed chat never enter chat history',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.service.receive(_packet(topic: AdmissionProtocol.topic));
      check(h.service.messages).isEmpty();
      check(h.service.lastError).isNull();
      h.service.receive(
        SessionTransportPacket(
          topic: SessionCommunicationTopics.chat.topic,
          sender: _keeper,
          bytes: [0xff],
        ),
      );
      check(h.service.messages).isEmpty();
      check(h.service.lastError).isNull();
    },
  );

  for (final recipient in [null, 'participant']) {
    test(
      'Unsend preserves the original ${recipient == null ? 'public' : 'private'} audience and prevents replay',
      () async {
        final sender = _Harness(keeper: true);
        // Local transport identity is known even when the roster omits self.
        sender.connection!.participants = [_participant, _other];
        final participant = _Harness();
        final other = _Harness(identity: 'other');
        final anotherSession = _Harness(sessionSlug: 'another-session');
        for (final client in [sender, participant, other, anotherSession]) {
          addTearDown(client.dispose);
        }
        for (var i = 0; i < 2; i++) {
          check(
            await sender.service.send(
              'Same text',
              recipientIdentity: recipient,
            ),
          ).equals(ChatSendOutcome.sent);
        }
        final publications = sender.connection!.publications;
        final first = _delivered(publications.first);
        final second = _delivered(publications.last);
        participant.service
          ..receive(first)
          ..receive(second)
          ..receive(second);
        anotherSession.service.receive(first);
        check(sender.service.messages.first.participant).isNull();
        check(participant.service.messages.first.participant).isNull();
        check(
          await sender.service.unsend(sender.service.messages.first),
        ).equals(ChatSendOutcome.sent);
        final removal = publications.last;
        check(removal.reliable).isTrue();
        check(removal.recipients).deepEquals([?recipient]);
        final delivered = _delivered(removal);
        participant.service
          ..receive(delivered)
          ..receive(delivered);
        // Simulate a resume that replays the original packet.
        participant.connection!.connectionState =
            SessionTransportConnectionState.reconnecting;
        participant.connection!.connectionState =
            SessionTransportConnectionState.connected;
        participant.service.receive(first);
        // The other client sees the event before the original in a public thread.
        if (recipient == null) {
          other.service
            ..receive(delivered)
            ..receive(first)
            ..receive(second);
        }
        anotherSession.service.receive(delivered);
        check(
          sender.service.messages.map((message) => message.id),
        ).deepEquals(['outgoing-1']);
        check(
          participant.service.messages.map((message) => message.id),
        ).deepEquals(['outgoing-1']);
        check(
          other.service.messages.map((message) => message.id),
        ).deepEquals([if (recipient == null) 'outgoing-1']);
        check(anotherSession.service.messages.single.id).equals('outgoing-0');
        // Older routers don't dispatch this topic to their message decoder.
        check(removal.topic).not((it) => it.equals(first.topic));
      },
    );
  }

  test(
    'ownership and Keeper reassignment apply to both requests and incoming events',
    () async {
      final old = _Harness(keeper: true);
      final next = _Harness();
      for (final client in [old, next]) {
        addTearDown(client.dispose);
      }
      await old.service.send('Old Keeper');
      final oldPacket = old.connection!.publications.single;
      next.service.receive(_delivered(oldPacket));
      await next.service.send('Before promotion', recipientIdentity: 'keeper');
      final own = next.service.messages.last;
      old.service.receive(
        _delivered(next.connection!.publications.single, sender: _participant),
      );
      check(
        await old.service.unsend(old.service.messages.last),
      ).equals(ChatSendOutcome.unauthorized);
      check(
        await next.service.unsend(own),
      ).equals(ChatSendOutcome.unauthorized);

      SessionTransportPacket event(
        ParticipantInfo? sender, {
        String topic = 'lk-chat-unsend-v1',
        String? recipient,
      }) => SessionTransportPacket(
        topic: topic,
        sender: sender,
        bytes: utf8.encode(
          jsonEncode({
            'sessionSlug': 'session',
            'id': own.id,
            'recipientIdentity': ?recipient,
            'sender': 'keeper',
            'isKeeper': true,
            'message': 'Must not render',
            'timestamp': 1,
          }),
        ),
      );
      next.service
        ..receive(event(_participant))
        ..receive(event(null))
        ..receive(event(_keeper, topic: 'future-event'));
      old.service.receive(event(_keeper, recipient: 'keeper'));
      check(next.service.messages).length.equals(2);
      check(old.service.messages).length.equals(2);
      for (final client in [old, next]) {
        client.keeperIdentity = 'participant';
      }
      next.service.receive(event(_keeper));
      old.service.receive(event(_participant));
      check(next.service.messages).length.equals(2);
      check(old.service.messages).length.equals(2);
      check(
        await old.service.unsend(old.service.messages.first),
      ).equals(ChatSendOutcome.unauthorized);
      check(
        await next.service.unsend(next.service.messages.first),
      ).equals(ChatSendOutcome.unauthorized);
      check(await next.service.unsend(own)).equals(ChatSendOutcome.sent);
      old.service.receive(
        _delivered(next.connection!.publications.last, sender: _participant),
      );
      check(old.service.messages.single.message).equals('Old Keeper');
      check(next.service.messages.single.message).equals('Old Keeper');
    },
  );

  test(
    'failed or disconnected unsend preserves the original and can be retried',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);
      await h.service.send('Keep until successful');
      final message = h.service.messages.single;
      final connection = h.connection!
        ..publishFailure = Exception('Transport unavailable');
      check(await h.service.unsend(message)).equals(ChatSendOutcome.failed);
      connection.connectionState = SessionTransportConnectionState.reconnecting;
      check(
        await h.service.unsend(message),
      ).equals(ChatSendOutcome.disconnected);
      check(h.service.messages.single).identicalTo(message);
      connection
        ..publishFailure = null
        ..connectionState = SessionTransportConnectionState.connected;
      check(await h.service.unsend(message)).equals(ChatSendOutcome.sent);
      check(h.service.messages).isEmpty();
    },
  );

  test(
    'sending a new message while unsending one preserves the new message',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);
      await h.service.send('Remove');
      final results = await Future.wait([
        h.service.unsend(h.service.messages.single),
        h.service.send('Keep'),
      ]);
      check(results).every((outcome) => outcome.equals(ChatSendOutcome.sent));
      check(h.service.messages.single.message).equals('Keep');
    },
  );

  test(
    'pending unsend is coalesced and does not mutate history after the session ends',
    () async {
      final h = _Harness(keeper: true);
      addTearDown(h.dispose);
      await h.service.send('In flight');
      final initial = h.connection!;
      addTearDown(initial.dispose);
      final transport = _GatedTransport()
        ..localIdentity = initial.localIdentity
        ..connectionState = initial.connectionState;
      h.connection = transport;
      final message = h.service.messages.single;
      final recipient = _Harness();
      addTearDown(recipient.dispose);
      recipient.service.receive(_delivered(initial.publications.single));
      final first = h.service.unsend(message);
      final duplicate = h.service.unsend(message);
      await transport.started.future;
      h.isChatOpen = false;
      h.service.cancelPending();
      transport.completion.complete();
      check(await first).equals(ChatSendOutcome.disconnected);
      check(await duplicate).equals(ChatSendOutcome.disconnected);
      check(transport.publications).length.equals(1);
      recipient.isChatOpen = false;
      recipient.service.receive(_delivered(transport.publications.single));
      check(recipient.service.messages.single.id).equals(message.id);
      check(h.service.messages.single).identicalTo(message);
      check(
        await h.service.unsend(message),
      ).equals(ChatSendOutcome.unauthorized);
    },
  );

  for (final end in ['cancel', 'replace', 'dispose']) {
    test('late send completion after $end cannot append or notify', () async {
      final transport = _GatedTransport();
      final h = _Harness(keeper: true, transport: transport);
      addTearDown(h.dispose);
      var updates = 0;
      h.service.addListener(() {
        updates++;
      });
      final send = h.service.send('In flight');
      await transport.started.future;
      switch (end) {
        case 'cancel':
          h.service.cancelPending();
        case 'replace':
          h.connection = FakeSessionTransport()
            ..connectionState = SessionTransportConnectionState.connected;
        case 'dispose':
          h.service.dispose();
      }
      transport.completion.complete();
      check(await send).equals(ChatSendOutcome.disconnected);
      check(h.service.messages).isEmpty();
      check(updates).equals(0);
      if (end == 'replace') await transport.dispose();
    });
  }
}
