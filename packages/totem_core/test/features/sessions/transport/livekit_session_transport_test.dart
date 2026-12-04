import 'dart:async';
import 'dart:collection';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as sdk;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/sessions/media/livekit_local_media.dart';
import 'package:totem_core/features/sessions/media/livekit_room_media.dart';
import 'package:totem_core/features/sessions/media/livekit_session_transport.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import '../../../setup.dart';
import '../livekit_mocks.dart';

class _Room extends FakeRoom {
  _Room(super.participant);
  final transportEvents = sdk.EventsEmitter<sdk.RoomEvent>();
  int connections = 0;
  int disposals = 0;
  int disconnections = 0;
  Map<String, sdk.RemoteParticipant> remoteParticipantMap = {};
  sdk.ConnectOptions? connectedOptions;
  sdk.LiveKitException? failure;
  Object? disconnectFailure;
  StackTrace? disconnectFailureStack;
  @override
  UnmodifiableMapView<String, sdk.RemoteParticipant> get remoteParticipants =>
      UnmodifiableMapView(remoteParticipantMap);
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
    disconnections++;
    if (disconnectFailure case final error?) {
      Error.throwWithStackTrace(
        error,
        disconnectFailureStack ?? StackTrace.current,
      );
    }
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

class _FailingResumeMedia extends LiveKitLocalMedia {
  _FailingResumeMedia(this.failure)
    : super(cameraCaptureOptions: const sdk.CameraCaptureOptions());

  final Object failure;

  @override
  Future<void> resumeAfterReconnect(sdk.Room room) async =>
      Error.throwWithStackTrace(failure, StackTrace.current);
}

class _RemoteWithPublications extends MockRemoteParticipant {
  _RemoteWithPublications(super.id, super.name, this.publications);
  final List<sdk.RemoteTrackPublication<sdk.RemoteTrack>> publications;
  @override
  List<sdk.RemoteTrackPublication<sdk.RemoteTrack>> getTrackPublications() =>
      publications;
}

void main() {
  setUpAll(setupAppConfig);

  group('remote publication subscription lifecycle', () {
    late MockLocalParticipant participant;
    late _Room room;
    late LiveKitSessionTransport transport;

    setUp(() {
      participant = MockLocalParticipant('local');
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
      room = _Room(participant);
      transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );
    });

    tearDown(() async {
      await transport.dispose();
      await room.transportEvents.dispose();
    });

    sdk.RemoteTrackPublication<sdk.RemoteTrack> publication() {
      final value = MockRemoteTrackPublication<sdk.RemoteTrack>();
      when(() => value.sid).thenReturn('track-sid');
      when(
        () => value.participant,
      ).thenReturn(MockRemoteParticipant('remote', 'Remote'));
      when(value.subscribe).thenAnswer((_) async {});
      return value;
    }

    void setCurrent(
      _RemoteWithPublications remote,
      List<sdk.RemoteTrackPublication<sdk.RemoteTrack>> publications,
    ) {
      remote.publications
        ..clear()
        ..addAll(publications);
      room.remoteParticipantMap = {remote.identity: remote};
    }

    Future<void> publish(
      _RemoteWithPublications remote,
      sdk.RemoteTrackPublication<sdk.RemoteTrack> value,
    ) async {
      if (!remote.publications.any((current) => identical(current, value))) {
        remote.publications.add(value);
      }
      room.remoteParticipantMap = {remote.identity: remote};
      room.transportEvents.emit(
        sdk.TrackPublishedEvent(participant: remote, publication: value),
      );
      await pumpEventQueue();
    }

    test('duplicate publication events subscribe only once', () async {
      final value = publication();
      final remote = _RemoteWithPublications('remote', 'Remote', []);
      setCurrent(remote, [value]);
      await transport.subscribeToExistingMedia();
      await publish(remote, value);
      await publish(remote, value);
      verify(value.subscribe).called(1);
    });

    test(
      'unpublishing removes a pending subscription so republish retries',
      () async {
        final pending = Completer<void>();
        final value = publication();
        when(value.subscribe).thenAnswer((_) => pending.future);
        final remote = _RemoteWithPublications('remote', 'Remote', []);
        setCurrent(remote, [value]);
        final initialSubscription = transport.subscribeToExistingMedia();
        await pumpEventQueue();
        remote.publications.clear();
        room.transportEvents.emit(
          sdk.TrackUnpublishedEvent(participant: remote, publication: value),
        );
        await publish(remote, value);
        verify(value.subscribe).called(2);
        pending.complete();
        await initialSubscription;
      },
    );

    test(
      'same-SID replacement drops old pending attempt and subscribes new one',
      () async {
        final oldPending = Completer<void>();
        final oldPublication = publication();
        final replacement = publication();
        when(oldPublication.subscribe).thenAnswer((_) => oldPending.future);
        final remote = _RemoteWithPublications('remote', 'Remote', []);
        await transport.subscribeToExistingMedia();
        await publish(remote, oldPublication);
        setCurrent(remote, [replacement]);
        await publish(remote, replacement);
        room.transportEvents.emit(
          sdk.TrackPublishedEvent(
            participant: remote,
            publication: oldPublication,
          ),
        );
        await pumpEventQueue();
        verify(oldPublication.subscribe).called(1);
        verify(replacement.subscribe).called(1);
        oldPending.complete();
        await Future<void>.value();
      },
    );

    test('late publication after participant removal is ignored', () async {
      final value = publication();
      final remote = _RemoteWithPublications('remote', 'Remote', [value]);
      await transport.subscribeToExistingMedia();
      room.remoteParticipantMap = {'remote': remote};
      room.remoteParticipantMap.clear();
      room.transportEvents.emit(
        sdk.ParticipantDisconnectedEvent(participant: remote),
      );
      room.transportEvents.emit(
        sdk.TrackPublishedEvent(participant: remote, publication: value),
      );
      await pumpEventQueue();
      verifyNever(value.subscribe);
    });

    test(
      'resuming and retry attempts pause new subscriptions until reconnected',
      () async {
        final value = publication();
        final remote = _RemoteWithPublications('remote', 'Remote', []);
        final events = <SessionTransportEvent>[];
        final subscription = transport.events.listen(events.add);
        setCurrent(remote, []);
        await transport.subscribeToExistingMedia();

        room.transportEvents.emit(const sdk.RoomResumingEvent());
        await pumpEventQueue();
        check(
          events.whereType<TransportConnectionChanged>().single.state,
        ).equals(SessionTransportConnectionState.reconnecting);
        room.transportEvents.emit(
          const sdk.RoomAttemptReconnectEvent(
            attempt: 1,
            maxAttemptsRetry: 10,
            nextRetryDelaysInMs: 300,
          ),
        );
        remote.publications.add(value);
        room.transportEvents.emit(
          sdk.TrackPublishedEvent(participant: remote, publication: value),
        );
        await pumpEventQueue();
        verifyNever(value.subscribe);

        room.transportEvents.emit(const sdk.RoomReconnectedEvent());
        await pumpEventQueue();
        verify(value.subscribe).called(1);
        await subscription.cancel();
      },
    );

    test(
      'network disconnect during local release suppresses SDK disconnect',
      () async {
        final release = Completer<void>();
        when(participant.unpublishAllTracks).thenAnswer((_) => release.future);
        room.connectionState = sdk.ConnectionState.connected;

        final disconnect = transport.disconnect();
        await pumpEventQueue();
        verify(participant.unpublishAllTracks).called(1);

        room.transportEvents.emit(
          sdk.RoomDisconnectedEvent(reason: sdk.DisconnectReason.disconnected),
        );
        await pumpEventQueue();
        release.complete();
        await disconnect;
        await transport.dispose();

        check(room.disconnections).equals(0);
      },
    );

    test('reconnect does not duplicate a pending subscription', () async {
      final pending = Completer<void>();
      final value = publication();
      when(value.subscribe).thenAnswer((_) => pending.future);
      final remote = _RemoteWithPublications('remote', 'Remote', []);
      setCurrent(remote, [value]);
      final initialSubscription = transport.subscribeToExistingMedia();
      await pumpEventQueue();
      room.transportEvents.emit(const sdk.RoomReconnectedEvent());
      await pumpEventQueue();
      verify(value.subscribe).called(1);
      pending.complete();
      await initialSubscription;
    });

    test(
      'obsolete subscription failures are reported, not forwarded',
      () async {
        final pending = Completer<void>();
        final failure = StateError('obsolete subscribe failure');
        final stackTrace = StackTrace.current;
        final value = publication();
        when(value.subscribe).thenAnswer((_) => pending.future);
        final remote = _RemoteWithPublications('remote', 'Remote', []);
        final errors = <Object>[];
        final subscription = transport.events.listen(
          (_) {},
          onError: errors.add,
        );
        setCurrent(remote, [value]);
        final operation = transport.subscribeToExistingMedia();
        await pumpEventQueue();
        remote.publications.clear();
        room.transportEvents.emit(
          sdk.TrackUnpublishedEvent(participant: remote, publication: value),
        );
        pending.completeError(failure, stackTrace);
        await operation;
        check(ErrorHandler.wasReported(failure)).isTrue();
        check(errors).isEmpty();
        await subscription.cancel();
      },
    );

    test(
      'closing subscription failures are reported without UI errors',
      () async {
        final pending = Completer<void>();
        final failure = StateError('late subscribe failure');
        final stackTrace = StackTrace.current;
        final value = publication();
        when(value.subscribe).thenAnswer((_) => pending.future);
        final remote = _RemoteWithPublications('remote', 'Remote', []);
        final errors = <Object>[];
        final subscription = transport.events.listen(
          (_) {},
          onError: errors.add,
        );
        final operation = transport.subscribeToExistingMedia();
        await publish(remote, value);
        await pumpEventQueue();
        await transport.dispose();
        pending.completeError(failure, stackTrace);
        await operation;
        check(ErrorHandler.wasReported(failure)).isTrue();
        check(errors).isEmpty();
        check(room.disposals).equals(1);
        await subscription.cancel();
      },
    );

    test('active unexpected subscription errors remain observable', () async {
      final failure = StateError('active subscribe failure');
      final stackTrace = StackTrace.current;
      final pending = Completer<void>();
      final value = publication();
      when(value.subscribe).thenAnswer((_) => pending.future);
      final remote = _RemoteWithPublications('remote', 'Remote', [value]);
      setCurrent(remote, [value]);
      final operation = transport.subscribeToExistingMedia();
      await pumpEventQueue();
      pending.completeError(failure, stackTrace);

      SessionTransportFailure? observed;
      try {
        await operation;
      } on SessionTransportFailure catch (error) {
        observed = error;
      }
      check(observed).isNotNull();
      check(observed!.kind).equals(SessionTransportFailureKind.subscription);
      check(observed.cause).identicalTo(failure);
      check(observed.stackTrace).identicalTo(stackTrace);
      check(ErrorHandler.wasReported(failure)).isFalse();
    });
  });

  test('reports resume failure and does not announce recovery', () async {
    final participant = MockLocalParticipant('local');
    when(participant.unpublishAllTracks).thenAnswer((_) async {});
    final room = _Room(participant)
      ..connectionState = sdk.ConnectionState.connected;
    final failure = StateError('resume failed');
    final media = _FailingResumeMedia(failure);
    final transport = LiveKitSessionTransport(
      room: room,
      cameraOptions: const sdk.CameraCaptureOptions(),
      localMedia: media,
    );
    final events = <SessionTransportEvent>[];
    final subscription = transport.events.listen(events.add);
    try {
      room.transportEvents.emit(const sdk.RoomReconnectedEvent());
      await pumpEventQueue();

      check(ErrorHandler.wasReported(failure)).isTrue();
      check(
        events.whereType<TransportConnectionChanged>().where(
          (event) => event.state == SessionTransportConnectionState.connected,
        ),
      ).isEmpty();
    } finally {
      await subscription.cancel();
      await transport.dispose();
      await room.transportEvents.dispose();
    }
  });

  test(
    'reports reconnecting on the first retry signal without duplicates',
    () async {
      final participant = MockLocalParticipant('local');
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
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
        check(
          events.whereType<TransportConnectionChanged>().single.state,
        ).equals(SessionTransportConnectionState.reconnecting);

        room.transportEvents.emit(
          const sdk.RoomAttemptReconnectEvent(
            attempt: 2,
            maxAttemptsRetry: 10,
            nextRetryDelaysInMs: 300,
          ),
        );
        await Future<void>.value();
        check(events.whereType<TransportConnectionChanged>()).length.equals(1);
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

  test('disconnect waits for local media release and is idempotent', () async {
    final participant = MockLocalParticipant('local');
    final release = Completer<void>();
    when(participant.unpublishAllTracks).thenAnswer((_) => release.future);
    final room = _Room(participant)
      ..connectionState = sdk.ConnectionState.connected;
    final transport = LiveKitSessionTransport(
      room: room,
      cameraOptions: const sdk.CameraCaptureOptions(),
    );

    final first = transport.disconnect();
    final second = transport.disconnect();
    await Future<void>.value();
    check(room.disconnections).equals(0);
    release.complete();
    await Future.wait([first, second]);
    check(room.disconnections).equals(1);
    await transport.dispose();
    await room.transportEvents.dispose();
  });

  test('release failure still allows SDK disconnect and disposal', () async {
    final participant = MockLocalParticipant('local');
    final failure = StateError('release failed');
    final stackTrace = StackTrace.current;
    when(
      participant.unpublishAllTracks,
    ).thenAnswer((_) async => Error.throwWithStackTrace(failure, stackTrace));
    final room = _Room(participant)
      ..connectionState = sdk.ConnectionState.connected;
    final transport = LiveKitSessionTransport(
      room: room,
      cameraOptions: const sdk.CameraCaptureOptions(),
    );

    StackTrace? caughtStackTrace;
    try {
      await transport.disconnect();
    } catch (error, stack) {
      check(error).equals(failure);
      caughtStackTrace = stack;
    }
    check(caughtStackTrace).equals(stackTrace);
    check(room.disconnections).equals(1);

    await transport.dispose();
    check(room.disconnections).equals(1);
    check(room.disposals).equals(1);
    verify(participant.unpublishAllTracks).called(1);
    await room.transportEvents.dispose();
  });

  test(
    'release failure still disconnects and disposal is idempotent',
    () async {
      final participant = MockLocalParticipant('local');
      final failure = StateError('release failed');
      final stackTrace = StackTrace.current;
      when(
        participant.unpublishAllTracks,
      ).thenAnswer((_) async => Error.throwWithStackTrace(failure, stackTrace));
      final disconnectFailure = StateError('disconnect failed');
      final disconnectStackTrace = StackTrace.current;
      final room = _Room(participant)
        ..connectionState = sdk.ConnectionState.connected
        ..disconnectFailure = disconnectFailure
        ..disconnectFailureStack = disconnectStackTrace;
      final transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );

      StackTrace? caughtStackTrace;
      try {
        await transport.disconnect();
      } catch (error, stack) {
        check(error).equals(failure);
        caughtStackTrace = stack;
      }
      check(caughtStackTrace).equals(stackTrace);
      check(room.disconnections).equals(1);

      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          await transport.dispose();
        } catch (error, stack) {
          check(error).equals(failure);
          check(stack).equals(stackTrace);
        }
      }
      check(room.disconnections).equals(1);
      check(room.disposals).equals(1);
      verify(participant.unpublishAllTracks).called(1);
      await room.transportEvents.dispose();
    },
  );

  test(
    'disconnecting a never-connected room releases media without SDK disconnect',
    () async {
      final participant = MockLocalParticipant('local');
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
      final room = _Room(participant);
      final transport = LiveKitSessionTransport(
        room: room,
        cameraOptions: const sdk.CameraCaptureOptions(),
      );

      await transport.disconnect();
      await transport.dispose();

      verify(participant.unpublishAllTracks).called(1);
      check(room.disconnections).equals(0);
      check(room.disposals).equals(1);
      await room.transportEvents.dispose();
    },
  );

  test(
    'disposing an older transport releases only its own room when media is shared',
    () async {
      final firstParticipant = MockLocalParticipant('first');
      final secondParticipant = MockLocalParticipant('second');
      when(firstParticipant.unpublishAllTracks).thenAnswer((_) async {});
      when(secondParticipant.unpublishAllTracks).thenAnswer((_) async {});
      when(
        () => secondParticipant.setMicrophoneEnabled(
          true,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).thenAnswer((_) async => null);
      final localMedia = LiveKitLocalMedia(
        cameraCaptureOptions: const sdk.CameraCaptureOptions(),
      );
      final roomMedia = LiveKitRoomMedia();
      final firstRoom = _Room(firstParticipant);
      final secondRoom = _Room(secondParticipant);
      final firstTransport = LiveKitSessionTransport(
        room: firstRoom,
        cameraOptions: const sdk.CameraCaptureOptions(),
        localMedia: localMedia,
        roomMedia: roomMedia,
      );
      final secondTransport = LiveKitSessionTransport(
        room: secondRoom,
        cameraOptions: const sdk.CameraCaptureOptions(),
        localMedia: localMedia,
        roomMedia: roomMedia,
      );

      await firstTransport.dispose();
      verify(firstParticipant.unpublishAllTracks).called(1);
      verifyNever(secondParticipant.unpublishAllTracks);
      await localMedia.setMicrophoneEnabled(true);
      verify(
        () => secondParticipant.setMicrophoneEnabled(
          true,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).called(1);

      await secondTransport.dispose();
      verifyNever(firstParticipant.unpublishAllTracks);
      verify(secondParticipant.unpublishAllTracks).called(1);
      await firstRoom.transportEvents.dispose();
      await secondRoom.transportEvents.dispose();
    },
  );

  test('awaited publish exposes an asynchronous SDK failure', () async {
    final participant = MockLocalParticipant('local');
    when(participant.unpublishAllTracks).thenAnswer((_) async {});
    final failure = StateError('publish failed asynchronously');
    final stackTrace = StackTrace.current;
    when(
      () => participant.publishData(
        any(),
        reliable: any(named: 'reliable'),
        topic: any(named: 'topic'),
        destinationIdentities: any(named: 'destinationIdentities'),
      ),
    ).thenAnswer((_) => Future<void>.error(failure, stackTrace));
    final room = _Room(participant)
      ..connectionState = sdk.ConnectionState.connected;
    final transport = LiveKitSessionTransport(
      room: room,
      cameraOptions: const sdk.CameraCaptureOptions(),
    );
    try {
      SessionTransportFailure? observed;
      try {
        await transport.publish(
          SessionTransportPacket(
            bytes: [1],
            topic: 'test',
            reliable: true,
            recipients: const [],
          ),
        );
      } on SessionTransportFailure catch (error) {
        observed = error;
      }
      check(observed).isNotNull();
      check(observed!.cause).identicalTo(failure);
      check(observed.stackTrace).identicalTo(stackTrace);
      check(ErrorHandler.wasReported(failure)).isFalse();
    } finally {
      await transport.dispose();
      await room.transportEvents.dispose();
    }
  });

  test('fire-and-forget SDK errors reach the caller zone', () async {
    final participant = MockLocalParticipant('local');
    when(participant.unpublishAllTracks).thenAnswer((_) async {});
    final failure = StateError('detached SDK task failed');
    final stackTrace = StackTrace.current;
    when(
      () => participant.publishData(
        any(),
        reliable: any(named: 'reliable'),
        topic: any(named: 'topic'),
        destinationIdentities: any(named: 'destinationIdentities'),
      ),
    ).thenAnswer((_) {
      unawaited(Future<void>.error(failure, stackTrace));
      return Future<void>.value();
    });
    final room = _Room(participant)
      ..connectionState = sdk.ConnectionState.connected;
    final transport = LiveKitSessionTransport(
      room: room,
      cameraOptions: const sdk.CameraCaptureOptions(),
    );
    final awaitedCall = Completer<void>();
    final uncaught = Completer<(Object, StackTrace)>();

    runZonedGuarded(
      () async {
        try {
          await transport.publish(
            SessionTransportPacket(
              bytes: [1],
              topic: 'test',
              reliable: true,
              recipients: const [],
            ),
          );
          awaitedCall.complete();
        } catch (error, stackTrace) {
          awaitedCall.completeError(error, stackTrace);
        }
      },
      (error, stackTrace) {
        if (!uncaught.isCompleted) uncaught.complete((error, stackTrace));
      },
    );

    try {
      await awaitedCall.future;
      final (observed, observedStack) = await uncaught.future;
      check(observed).identicalTo(failure);
      check(observedStack).identicalTo(stackTrace);
      check(ErrorHandler.wasReported(failure)).isFalse();
    } finally {
      await transport.dispose();
      await room.transportEvents.dispose();
    }
  });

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
