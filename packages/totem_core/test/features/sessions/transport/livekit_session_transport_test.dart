import 'dart:async';
import 'dart:collection';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as sdk;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/sessions/media/livekit_session_transport.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import '../livekit_mocks.dart';

class _Remote extends MockRemoteParticipant {
  _Remote(super.id, super.name, this.publications);
  final List<sdk.RemoteTrackPublication<sdk.RemoteTrack>> publications;
  @override
  List<sdk.RemoteTrackPublication<sdk.RemoteTrack>> getTrackPublications() =>
      publications;
}

class _Room extends FakeRoom {
  _Room(super.participant);
  final transportEvents = sdk.EventsEmitter<sdk.RoomEvent>();
  int connections = 0;
  int disposals = 0;
  sdk.ConnectOptions? connectedOptions;
  sdk.LiveKitException? failure;
  final remote = <String, sdk.RemoteParticipant>{};
  @override
  UnmodifiableMapView<String, sdk.RemoteParticipant> get remoteParticipants =>
      UnmodifiableMapView(remote);
  @override
  sdk.ConnectionState connectionState = sdk.ConnectionState.disconnected;
  @override
  sdk.EventsListener<sdk.RoomEvent> createListener({
    bool synchronized = false,
  }) => sdk.EventsListener(transportEvents, synchronized: synchronized);
  @override
  Future<void> prepareConnection(String url, String? token) async {}
  @override
  Future<void> connect(
    String url,
    String token, {
    sdk.ConnectOptions? connectOptions,
    sdk.FastConnectOptions? fastConnectOptions,
    sdk.RoomOptions? roomOptions,
  }) async {
    connections++;
    connectedOptions = connectOptions;
    if (failure case final sdk.LiveKitException error) throw error;
    connectionState = sdk.ConnectionState.connected;
    transportEvents.emit(sdk.RoomConnectedEvent(room: this, metadata: null));
  }

  @override
  Future<void> disconnect() async {
    connectionState = sdk.ConnectionState.disconnected;
    transportEvents.emit(
      sdk.RoomDisconnectedEvent(reason: sdk.DisconnectReason.clientInitiated),
    );
  }

  @override
  Future<bool> dispose() async {
    disposals++;
    return true;
  }
}

void main() {
  test(
    'reports reconnecting once LiveKit retries a resume, not on its first try',
    () async {
      final participant = MockLocalParticipant('local');
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
      when(() => participant.permissions).thenReturn(
        const sdk.ParticipantPermissions(
          canPublish: true,
          canSubscribe: true,
          canPublishData: true,
        ),
      );
      final room = _Room(participant);
      final transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );
      final events = <SessionTransportEvent>[];
      final subscription = transport.events.listen(events.add);
      try {
        await transport.connect('url', 'token');
        events.clear();

        room.transportEvents.emit(
          const sdk.RoomAttemptReconnectEvent(
            attempt: 1,
            maxAttemptsRetry: 10,
            nextRetryDelaysInMs: 0,
          ),
        );
        await Future<void>.value();
        check(events.whereType<TransportConnectionChanged>()).isEmpty();

        room.transportEvents.emit(
          const sdk.RoomAttemptReconnectEvent(
            attempt: 2,
            maxAttemptsRetry: 10,
            nextRetryDelaysInMs: 300,
          ),
        );
        await Future<void>.value();
        check(
          events.whereType<TransportConnectionChanged>().single.state,
        ).equals(SessionTransportConnectionState.reconnecting);
      } finally {
        await subscription.cancel();
        await transport.dispose();
      }
    },
  );

  test(
    'LiveKit adapter delivers translated packets and disconnects without leaking SDK events',
    () async {
      final participant = MockLocalParticipant('local');
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
      when(() => participant.permissions).thenReturn(
        const sdk.ParticipantPermissions(
          canPublish: true,
          canSubscribe: true,
          canPublishData: true,
        ),
      );
      when(
        () => participant.publishData(
          any(),
          reliable: any(named: 'reliable'),
          topic: any(named: 'topic'),
          destinationIdentities: any(named: 'destinationIdentities'),
        ),
      ).thenAnswer((_) async {});
      final room = _Room(participant);
      final transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );
      final events = <SessionTransportEvent>[];
      final subscription = transport.events.listen(events.add);
      try {
        await transport.connect('url', 'token', autoSubscribe: false);
        check(room.connectedOptions!.autoSubscribe).isFalse();
        check(transport.localIdentity).equals('local');
        room.connectionState = sdk.ConnectionState.reconnecting;
        room.transportEvents.emit(const sdk.RoomReconnectingEvent());
        await Future<void>.value();
        check(
          events.whereType<TransportConnectionChanged>().last.state,
        ).equals(SessionTransportConnectionState.reconnecting);
        room.connectionState = sdk.ConnectionState.connected;
        room.transportEvents.emit(const sdk.RoomReconnectedEvent());
        final receivedMetadata = transport.events.firstWhere(
          (event) => event is TransportMetadataChanged,
        );
        final participantLeft = transport.events.firstWhere(
          (event) => event is TransportParticipantChanged && !event.present,
        );
        room.transportEvents.emit(
          const sdk.RoomMetadataChangedEvent(metadata: 'versioned state'),
        );
        final remote = MockRemoteParticipant('keeper', 'Keeper');
        when(() => remote.permissions).thenReturn(
          const sdk.ParticipantPermissions(
            canPublish: true,
            canSubscribe: true,
          ),
        );
        room.transportEvents.emit(
          sdk.ParticipantConnectedEvent(participant: remote),
        );
        room.transportEvents.emit(
          sdk.ParticipantDisconnectedEvent(participant: remote),
        );
        await receivedMetadata;
        await participantLeft;
        check(
          events.whereType<TransportMetadataChanged>().single.metadata,
        ).equals('versioned state');
        check(
          events
              .whereType<TransportParticipantChanged>()
              .map((e) => e.present)
              .toList(),
        ).deepEquals([true, false]);
        transport.setSubscriptionPermissions(
          allowEveryone: false,
          recipients: {'keeper'},
        );

        await transport.publish(
          SessionTransportPacket(
            bytes: [1],
            topic: 'chat',
            reliable: true,
            recipients: ['keeper'],
          ),
        );
        verify(
          () => participant.publishData(
            [1],
            reliable: true,
            topic: 'chat',
            destinationIdentities: ['keeper'],
          ),
        ).called(1);
        final originalPacket = sdk.DataReceivedEvent(
          participant: remote,
          data: [2],
          topic: 'chat',
        );
        room.transportEvents.emit(originalPacket);
        await Future<void>.value();
        check(
          events.whereType<TransportPacketReceived>().single.packet.bytes,
        ).deepEquals([2]);
        // Sender identity survives presence removal without retaining SDK events.
        final received = events
            .whereType<TransportPacketReceived>()
            .single
            .packet;
        check(received.sender?.identity).equals('keeper');
        await transport.disconnect();
        await Future<void>.value();
        check(
          events.whereType<TransportConnectionChanged>().last.reason,
        ).equals(SessionTransportDisconnectReason.clientInitiated);
        await transport.dispose();
        await transport.dispose();
        final count = events.length;
        room.transportEvents.emit(
          const sdk.DataReceivedEvent(
            participant: null,
            data: [3],
            topic: 'chat',
          ),
        );
        await Future<void>.value();
        check(events).length.equals(count);
        check(room.disposals).equals(1);
        verify(participant.unpublishAllTracks).called(1);
      } finally {
        await subscription.cancel();
        await transport.dispose();
        await room.transportEvents.dispose();
      }
    },
  );

  test(
    'manual subscriptions deduplicate in-flight and retry after permission grant',
    () async {
      final local = MockLocalParticipant('local');
      when(local.unpublishAllTracks).thenAnswer((_) async {});
      when(() => local.permissions).thenReturn(
        const sdk.ParticipantPermissions(canPublish: true, canSubscribe: true),
      );
      final room = _Room(local);
      final publication = MockRemoteTrackPublication<sdk.RemoteTrack>();
      final remote = _Remote('remote', 'Remote', [publication]);
      when(() => remote.permissions).thenReturn(
        const sdk.ParticipantPermissions(canPublish: true, canSubscribe: true),
      );
      final completion = Completer<void>();
      var attempts = 0;
      when(() => publication.sid).thenReturn('track-sid');
      when(() => publication.subscribed).thenReturn(false);
      when(() => publication.subscriptionAllowed).thenReturn(true);
      when(publication.subscribe).thenAnswer((_) {
        attempts++;
        return completion.future;
      });
      room.remote['remote'] = remote;
      final transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );
      try {
        await transport.connect('url', 'token', autoSubscribe: false);
        final first = transport.subscribeToExistingMedia();
        final second = transport.subscribeToExistingMedia();
        check(attempts).equals(1);
        completion.complete();
        await first;
        await second;

        when(() => publication.subscriptionAllowed).thenReturn(false);
        room.transportEvents.emit(
          sdk.TrackSubscriptionPermissionChangedEvent(
            participant: remote,
            publication: publication,
            state: sdk.TrackSubscriptionState.notAllowed,
          ),
        );
        when(() => publication.subscriptionAllowed).thenReturn(true);
        room.transportEvents.emit(
          sdk.TrackSubscriptionPermissionChangedEvent(
            participant: remote,
            publication: publication,
            state: sdk.TrackSubscriptionState.unsubscribed,
          ),
        );
        await pumpEventQueue();
        check(attempts).equals(2);

        room.transportEvents.emit(const sdk.RoomReconnectedEvent());
        await pumpEventQueue();
        check(attempts).equals(3);

        room.transportEvents.emit(
          sdk.TrackSubscriptionExceptionEvent(
            sid: 'track-sid',
            reason: sdk.TrackSubscribeFailReason.values.first,
          ),
        );
        await pumpEventQueue();
        check(attempts).equals(4);
        room.transportEvents.emit(
          sdk.TrackSubscriptionExceptionEvent(
            sid: 'track-sid',
            reason: sdk.TrackSubscribeFailReason.values.first,
          ),
        );
        await pumpEventQueue();
        check(attempts).equals(4);
      } finally {
        await transport.dispose();
        await room.transportEvents.dispose();
      }
    },
  );

  test(
    'SDK failures preserve cause and stack in an application-owned failure',
    () {
      final error = sdk.ConnectException(
        'denied',
        reason: sdk.ConnectionErrorReason.NotAllowed,
      );
      final stack = StackTrace.current;
      final failure = LiveKitSessionTransport.failure(error, stack);
      check(failure.kind).equals(SessionTransportFailureKind.connection);
      check(
        failure.connectionFailure,
      ).equals(SessionTransportConnectionFailure.notAllowed);
      check(identical(failure.cause, error)).isTrue();
      check(identical(failure.stackTrace, stack)).isTrue();
    },
  );
}
