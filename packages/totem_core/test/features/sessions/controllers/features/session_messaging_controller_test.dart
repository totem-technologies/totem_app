// ignore_for_file: cascade_invocations

import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:riverpod/riverpod.dart';
import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';
import 'package:totem_core/features/sessions/providers/emoji_reactions_provider.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../../media/test_participants.dart';
import '../../transport/fake_session_transport.dart';
import '../core/session_controller_mock.dart';

void main() {
  group('SessionMessagingController', () {
    test('publishes the stable topic names used by session peers', () {
      final topicNames = <SessionCommunicationTopics, String>{
        SessionCommunicationTopics.emoji: 'lk-emoji-topic',
        SessionCommunicationTopics.chat: 'lk-chat-topic',
        SessionCommunicationTopics.participantRemoved:
            'lk-participant-removed-topic',
      };

      check(SessionCommunicationTopics.values).length.equals(topicNames.length);
      check(
        SessionCommunicationTopics.values.every(
          (topic) => topic.topic == topicNames[topic],
        ),
      ).isTrue();
      check(topicNames.values.toSet()).length.equals(topicNames.length);
    });

    test('receives an emoji only when its sender is known', () {
      final mockSession = FakeSessionController();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller = container.read(
        sessionMessagingControllerProvider(mockSession).notifier,
      );

      controller.handleDataReceived(
        SessionTransportPacket(
          bytes: utf8.encode('👍'),
          sender: testParticipant('participant-1', name: 'Participant'),
          topic: SessionCommunicationTopics.emoji.topic,
        ),
      );

      final reactions = mockSession.receivedReactions;
      check(reactions).length.equals(1);
      check(reactions.single.$1).equals('participant-1');
      check(reactions.single.$2).equals('👍');

      controller.handleDataReceived(
        SessionTransportPacket(
          bytes: utf8.encode('👎'),
          topic: SessionCommunicationTopics.emoji.topic,
        ),
      );

      check(mockSession.receivedReactions).length.equals(1);
    });

    group('Data Reception - Chat Events', () {
      test('handleDataReceived adds chat message for chat topic', () async {
        final mockSession = FakeSessionController();
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final controller = container.read(
          sessionMessagingControllerProvider(mockSession).notifier,
        );

        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final messageData = {
          'message': 'Hello',
          'timestamp': timestamp,
          'id': 'msg-1',
        };

        controller.handleDataReceived(
          SessionTransportPacket(
            bytes: utf8.encode(jsonEncode(messageData)),
            sender: testParticipant('keeper-1', name: 'Keeper'),
            topic: SessionCommunicationTopics.chat.topic,
          ),
        );

        check(mockSession.addedChatMessages).isNotEmpty();
        check(mockSession.addedChatMessages.first.message).equals('Hello');
      });
    });

    group('Data Reception - Participant Removed Events', () {
      test(
        'handleDataReceived processes participant removed when keeper',
        () async {
          final mockSession = FakeSessionController();
          mockSession.isCurrentUserKeeperValue = true;
          mockSession.mockTransport = FakeSessionTransport()
            ..localIdentity = 'user-1';

          final container = ProviderContainer();
          addTearDown(container.dispose);
          final controller = container.read(
            sessionMessagingControllerProvider(mockSession).notifier,
          );

          final removedData = {'identity': 'user-1', 'reason': 'remove'};

          controller.handleDataReceived(
            SessionTransportPacket(
              bytes: utf8.encode(jsonEncode(removedData)),
              topic: SessionCommunicationTopics.participantRemoved.topic,
            ),
          );

          check(mockSession.disconnectFromRoomCalled).equals(true);
        },
      );

      test(
        'handleDataReceived ignores participant removed from non-keeper',
        () async {
          final mockSession = FakeSessionController();

          final container = ProviderContainer();
          addTearDown(container.dispose);
          final controller = container.read(
            sessionMessagingControllerProvider(mockSession).notifier,
          );

          final removedData2 = {'identity': 'user-2', 'reason': 'remove'};

          controller.handleDataReceived(
            SessionTransportPacket(
              bytes: utf8.encode(jsonEncode(removedData2)),
              topic: SessionCommunicationTopics.participantRemoved.topic,
            ),
          );

          check(mockSession.disconnectFromRoomCalled).equals(false);
        },
      );
    });

    group('Send Reaction', () {
      test(
        'sendReaction updates emojiReactionsProvider when keeper exists',
        () async {
          final mockSession = FakeSessionController();
          final container = ProviderContainer();
          addTearDown(container.dispose);

          final controller = container.read(
            sessionMessagingControllerProvider(mockSession).notifier,
          );

          mockSession.mockTransport = FakeSessionTransport()
            ..connectionState = SessionTransportConnectionState.connected;
          final before = mockSession.receivedReactions.toList();
          check(before).isEmpty();

          await controller.sendReaction('👍');

          final after = mockSession.receivedReactions;
          check(after).length.equals(1);
          check(after.first.$2).equals('👍');
        },
      );
    });

    group('Admission receipt', () {
      AdmissionRequest request({String sender = 'user-1'}) => AdmissionRequest(
        id: 'attempt-1',
        senderIdentity: sender,
        recipientIdentity: 'keeper-1',
        expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        displayName: 'Guest',
      );

      test(
        'publishes to the keeper and retries on hello until teardown',
        () async {
          final transport = FakeSessionTransport()
            ..localIdentity = 'user-1'
            ..connectionState = SessionTransportConnectionState.connected;
          final session = FakeSessionController()..mockTransport = transport;
          final container = ProviderContainer();
          addTearDown(container.dispose);
          final subscription = container.listen(
            sessionMessagingControllerProvider(session),
            (_, _) {},
          );
          addTearDown(subscription.close);
          final controller = container.read(
            sessionMessagingControllerProvider(session).notifier,
          );
          _attachAdmission(container, session);
          final attempt = request();

          await controller.sendAdmissionJoined(attempt);

          check(transport.publications).length.equals(1);
          final receipt = AdmissionProtocol.decode(
            transport.publications.single.bytes,
            senderIdentity: 'user-1',
            now: DateTime.now(),
          );
          check(receipt).isA<AdmissionJoined>();
          check(receipt?.id).equals(attempt.id);
          check(receipt?.recipientIdentity).equals('keeper-1');
          controller.handleDataReceived(
            SessionTransportPacket(
              bytes: transport.publications.single.bytes,
              sender: testParticipant('user-1', name: 'Guest'),
              topic: AdmissionProtocol.topic,
            ),
          );
          check(session.addedChatMessages).isEmpty();
          check(container.read(emojiReactionsProvider)).isEmpty();

          transport.emit(
            TransportPacketReceived(
              SessionTransportPacket(
                bytes: AdmissionProtocol.encode(
                  AdmissionHello(
                    id: 'hello',
                    senderIdentity: 'keeper-1',
                    recipientIdentity: 'user-1',
                    expiresAt: attempt.expiresAt,
                  ),
                ),
                sender: testParticipant('keeper-1', name: 'Keeper'),
                topic: AdmissionProtocol.topic,
              ),
            ),
          );
          await Future<void>.value();
          check(transport.publications).length.equals(2);
          transport.emit(
            const TransportConnectionChanged(
              SessionTransportConnectionState.connected,
              reconnected: true,
            ),
          );
          await Future<void>.value();
          check(transport.publications).length.equals(3);
          await check(
            controller.sendAdmissionJoined(attempt),
          ).throws<StateError>();
          await session.admission.disconnect();
          await session.admission.disconnect();
          check(transport.underlyingDisposals).equals(0);
          transport.emit(
            const TransportConnectionChanged(
              SessionTransportConnectionState.connected,
              reconnected: true,
            ),
          );
          check(transport.publications).length.equals(3);
        },
      );

      test('rejects an unjoined room or a different local identity', () async {
        final transport = FakeSessionTransport()
          ..localIdentity = 'user-1'
          ..connectionState = SessionTransportConnectionState.connected;
        final session = FakeSessionController()..mockTransport = transport;
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final controller = container.read(
          sessionMessagingControllerProvider(session).notifier,
        );
        _attachAdmission(container, session);
        session.mockState = SessionRoomState(
          connection: session.state.connection.copyWith(
            state: RoomConnectionState.disconnected,
          ),
          participants: session.state.participants,

          turn: session.state.turn,
        );

        await check(
          controller.sendAdmissionJoined(request()),
        ).throws<StateError>();
        check(transport.publications).isEmpty();
        session.mockState = SessionRoomState(
          connection: session.state.connection.copyWith(
            state: RoomConnectionState.connected,
          ),
          participants: session.state.participants,

          turn: session.state.turn,
        );
        await check(
          controller.sendAdmissionJoined(request(sender: 'other')),
        ).throws<StateError>();
        check(transport.publications).isEmpty();
      });

      test(
        'sends failure from a connected adopted transport before session state connects, and skips a disconnected transport',
        () async {
          final transport = FakeSessionTransport()
            ..localIdentity = 'user-1'
            ..connectionState = SessionTransportConnectionState.connected;
          final session = FakeSessionController()..mockTransport = transport;
          session.mockState = SessionRoomState(
            connection: session.state.connection.copyWith(
              state: RoomConnectionState.connecting,
            ),
            participants: session.state.participants,

            turn: session.state.turn,
          );
          final container = ProviderContainer();
          addTearDown(container.dispose);
          final controller = container.read(
            sessionMessagingControllerProvider(session).notifier,
          );
          _attachAdmission(container, session);
          final attempt = request();
          await controller.sendAdmissionJoinFailed(attempt);
          final receipt = AdmissionProtocol.decode(
            transport.publications.single.bytes,
            senderIdentity: 'user-1',
            now: DateTime.now(),
          );
          check(receipt).isA<AdmissionJoinFailed>();
          check(receipt?.id).equals(attempt.id);
          check(receipt?.recipientIdentity).equals('keeper-1');
          await session.admission.disconnect();
          transport.connectionState =
              SessionTransportConnectionState.disconnected;
          await check(
            controller.sendAdmissionJoinFailed(attempt),
          ).throws<StateError>();
          check(transport.publications).length.equals(1);
        },
      );

      test(
        'does not dispose the runtime-owned transport on provider disposal',
        () async {
          final transport = FakeSessionTransport()
            ..localIdentity = 'user-1'
            ..connectionState = SessionTransportConnectionState.connected;
          final session = FakeSessionController()..mockTransport = transport;
          final container = ProviderContainer();
          addTearDown(container.dispose);
          final controller = container.read(
            sessionMessagingControllerProvider(session).notifier,
          );

          _attachAdmission(container, session);
          await controller.sendAdmissionJoined(request());
          container.dispose();
          await session.admission.close();
          check(transport.underlyingDisposals).equals(0);
          await check(
            controller.sendAdmissionJoined(request()),
          ).throws<StateError>();
        },
      );
    });

    group('Send Message', () {
      test('adds a message after reliable publication succeeds', () async {
        final transport = FakeSessionTransport()
          ..localIdentity = 'keeper-1'
          ..connectionState = SessionTransportConnectionState.connected
          ..participants = [
            testParticipant('keeper-1', isLocal: true),
            testParticipant('lucas'),
          ];
        final mockSession = FakeSessionController()
          ..isCurrentUserKeeperValue = true
          ..mockTransport = transport;

        final container = ProviderContainer();
        addTearDown(container.dispose);
        final controller = container.read(
          sessionMessagingControllerProvider(mockSession).notifier,
        );

        final sentToEveryone = await controller.sendMessage('Hello everyone!');
        final sentPrivately = await controller.sendMessage(
          'Hi Lucas',
          recipientIdentity: 'lucas',
        );

        check(sentToEveryone).isTrue();
        check(sentPrivately).isTrue();
        check(
          mockSession.addedChatMessages.map((message) => message.message),
        ).deepEquals(['Hello everyone!', 'Hi Lucas']);
        check(
          mockSession.addedChatMessages.map(
            (message) => message.recipientIdentity,
          ),
        ).deepEquals([null, 'lucas']);
        check(transport.publications).length.equals(2);
        check(
          transport.publications.every((packet) => packet.reliable),
        ).isTrue();
        check(transport.publications.first.recipients).isEmpty();
        check(transport.publications.last.recipients).deepEquals(['lucas']);
      });

      test('does not add a message when publication fails', () async {
        final transport = FakeSessionTransport()
          ..localIdentity = 'keeper-1'
          ..connectionState = SessionTransportConnectionState.connected
          ..publishFailure = Exception('publication failed');
        final mockSession = FakeSessionController()
          ..isCurrentUserKeeperValue = true
          ..mockTransport = transport;
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final controller = container.read(
          sessionMessagingControllerProvider(mockSession).notifier,
        );

        final accepted = await controller.sendMessage('Hello everyone!');

        check(accepted).isFalse();
        check(mockSession.addedChatMessages).isEmpty();
      });
    });

    group('Thread filtering', () {
      test('belongsToThread keeps Everyone and private messages apart', () {
        const everyone = SessionChatMessage(
          id: 'g1',
          sender: true,
          message: 'hi all',
          timestamp: 1,
        );
        final private = SessionChatMessage(
          id: 'd1',
          sender: true,
          message: 'hi lucas',
          timestamp: 2,
          recipientIdentity: 'lucas',
          participant: testParticipant('keeper-1', isLocal: true),
        );

        check(
          everyone.belongsToThread(
            localIdentity: 'keeper-1',
            threadTarget: null,
          ),
        ).isTrue();
        check(
          private.belongsToThread(
            localIdentity: 'keeper-1',
            threadTarget: null,
          ),
        ).isFalse();
        check(
          private.belongsToThread(
            localIdentity: 'keeper-1',
            threadTarget: 'lucas',
          ),
        ).isTrue();
        check(
          everyone.belongsToThread(
            localIdentity: 'keeper-1',
            threadTarget: 'lucas',
          ),
        ).isFalse();
      });

      test('threadTargetFor opens the other party, not Everyone', () {
        const everyone = SessionChatMessage(
          id: 'g1',
          sender: false,
          message: 'hi all',
          timestamp: 1,
        );
        final incoming = SessionChatMessage(
          id: 'd1',
          sender: false,
          message: 'need help',
          timestamp: 2,
          recipientIdentity: 'keeper-1',
          participant: testParticipant('lucas', name: 'Lucas'),
        );
        final echo = SessionChatMessage(
          id: 'd2',
          sender: false,
          message: 'hang tight',
          timestamp: 3,
          recipientIdentity: 'lucas',
          participant: testParticipant('keeper-1', name: 'Heather'),
        );
        final sent = SessionChatMessage(
          id: 'd3',
          sender: true,
          message: 'hang tight',
          timestamp: 4,
          recipientIdentity: 'lucas',
          participant: testParticipant('keeper-1', isLocal: true),
        );

        check(everyone.threadTargetFor('keeper-1')).isNull();
        check(incoming.threadTargetFor('keeper-1')).equals('lucas');
        check(incoming.threadTargetFor('lucas')).equals('keeper-1');
        check(echo.threadTargetFor('keeper-1')).equals('lucas');
        check(sent.threadTargetFor('keeper-1')).equals('lucas');
      });
    });
  });
}

void _attachAdmission(
  ProviderContainer container,
  FakeSessionController session,
) {
  final provider = Provider<SessionAdmissionService>((ref) {
    final service = SessionAdmissionService(ref, session);
    final subscription = session.transport!.events.listen(
      service.handleTransportEvent,
    );
    ref.onDispose(() {
      unawaited(subscription.cancel());
      unawaited(service.close());
    });
    return service;
  });
  session.admission = container.read(provider);
}
