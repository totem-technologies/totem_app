// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc;
import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/media/livekit_local_media.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';

import '../../../setup.dart';
import '../livekit_mocks.dart';

class _MockRoom extends Mock implements Room {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late VoidCallback restoreWebRtcChannels;

  tearDownAll(() => restoreWebRtcChannels());

  setUpAll(() {
    setupAppConfig();
    restoreWebRtcChannels = stubFlutterWebRtcChannels();
    registerFallbackValue(const AudioCaptureOptions());
    registerFallbackValue(MockLocalVideoTrack());
    registerFallbackValue(const CameraCaptureOptions());
  });

  group('LiveKitLocalMedia', () {
    late EventsEmitter<RoomEvent> roomEvents;
    late MockLocalParticipant participant;
    late _MockRoom room;
    late LiveKitLocalMedia media;
    late int changes;

    setUp(() {
      roomEvents = EventsEmitter<RoomEvent>();
      participant = MockLocalParticipant();
      room = _MockRoom();
      when(() => room.localParticipant).thenReturn(participant);
      when(() => room.roomOptions).thenReturn(const RoomOptions());
      when(room.createListener).thenAnswer((_) => EventsListener(roomEvents));
      when(
        () => participant.setMicrophoneEnabled(
          any(),
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).thenAnswer((_) async => null);

      media = LiveKitLocalMedia(
        cameraCaptureOptions: SessionController.defaultCameraCaptureOptions,
      );
      changes = 0;
      media.changes.listen((_) => changes++);
      media.attach(room);
    });

    tearDown(() {
      media.attach(null);
    });

    for (final error in <LiveKitException>[
      TrackPublishException(),
      UnexpectedConnectionState('cannot publish track when not connected'),
      UnexpectedStateException('Participant disposed'),
      NegotiationError('negotiation failed'),
    ]) {
      test('X14: ${error.runtimeType} is the room, not capture', () async {
        when(
          () => participant.setMicrophoneEnabled(
            any(),
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenThrow(error);

        await check(
          media.setMicrophoneEnabled(true),
        ).throws<MediaPublishException>();
      });
    }

    for (final error in <Object>[
      TrackCreateException('NotAllowedError: Permission denied'),
      Exception('NotReadableError: Could not start audio source'),
    ]) {
      test('a capture error passes through: ${error.runtimeType}', () async {
        when(
          () => participant.setMicrophoneEnabled(
            any(),
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenThrow(error);

        Object? thrown;
        try {
          await media.setMicrophoneEnabled(true);
        } on Object catch (caught) {
          thrown = caught;
        }
        check(thrown).identicalTo(error);
      });
    }

    test(
      'reconnect pause rejects media commands rather than reporting success',
      () async {
        media.pauseForReconnect(room);

        await check(
          media.setMicrophoneEnabled(false),
        ).throws<MediaOperationInvalidated>();
        await check(
          media.setCameraEnabled(false),
        ).throws<MediaOperationInvalidated>();
        verifyNever(
          () => participant.setMicrophoneEnabled(
            false,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        );
        verifyNever(() => participant.setCameraEnabled(false));
      },
    );

    test(
      'a disable after room detachment reports terminal invalidation',
      () async {
        media.attach(null);

        await check(
          media.setMicrophoneEnabled(false),
        ).throws<MediaOperationInvalidated>((error) {
          error
              .has((value) => value.reason, 'reason')
              .equals(MediaOperationInvalidation.terminal);
        });
      },
    );

    test('stale room reconnect cannot resume the replacement room', () async {
      media.pauseForReconnect(room);
      final replacement = _MockRoom();
      final replacementEvents = EventsEmitter<RoomEvent>();
      final replacementParticipant = MockLocalParticipant();
      when(
        () => replacement.localParticipant,
      ).thenReturn(replacementParticipant);
      when(() => replacement.roomOptions).thenReturn(const RoomOptions());
      when(
        replacement.createListener,
      ).thenAnswer((_) => EventsListener(replacementEvents));
      when(
        () => replacementParticipant.setMicrophoneEnabled(
          false,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).thenAnswer((_) async => null);
      media
        ..attach(replacement)
        ..pauseForReconnect(replacement);

      await media.resumeAfterReconnect(room);
      await check(
        media.setMicrophoneEnabled(false),
      ).throws<MediaOperationInvalidated>();
      await media.resumeAfterReconnect(replacement);
      await media.setMicrophoneEnabled(false);
      verify(
        () => replacementParticipant.setMicrophoneEnabled(
          false,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).called(1);
      media.attach(room);
      await replacementEvents.dispose();
    });

    test(
      'reconnect invalidation survives resume before queued disable drains',
      () async {
        final firstCommand = Completer<LocalTrackPublication?>();
        when(
          () => participant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) => firstCommand.future);
        final inFlight = media.setMicrophoneEnabled(true);
        await pumpEventQueue();
        final historical = media.setMicrophoneEnabled(false);

        media.pauseForReconnect(room);
        await media.resumeAfterReconnect(room);
        firstCommand.complete(null);
        await inFlight;
        await check(historical).throws<MediaOperationInvalidated>((error) {
          error
              .has((value) => value.reason, 'reason')
              .equals(MediaOperationInvalidation.reconnecting);
        });

        verifyNever(
          () => participant.setMicrophoneEnabled(
            false,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        );
        verify(
          () => participant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).called(1);
      },
    );

    test(
      'a queued disable reports terminal release before it drains',
      () async {
        final firstCommand = Completer<LocalTrackPublication?>();
        when(
          () => participant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) => firstCommand.future);
        when(participant.unpublishAllTracks).thenAnswer((_) async {});
        final inFlight = media.setMicrophoneEnabled(true);
        await pumpEventQueue();
        final disabling = media.setMicrophoneEnabled(false);
        final release = media.release();

        firstCommand.complete(null);
        await inFlight;
        await check(disabling).throws<MediaOperationInvalidated>((error) {
          error
              .has((value) => value.reason, 'reason')
              .equals(MediaOperationInvalidation.terminal);
        });
        await release;
        verifyNever(
          () => participant.setMicrophoneEnabled(
            false,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        );
      },
    );

    test(
      'an in-flight disable reports reconnect invalidation after await',
      () async {
        final disable = Completer<LocalTrackPublication?>();
        when(
          () => participant.setMicrophoneEnabled(
            false,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) => disable.future);
        final disabling = media.setMicrophoneEnabled(false);
        await pumpEventQueue();

        media.pauseForReconnect(room);
        await media.resumeAfterReconnect(room);
        disable.complete(null);

        await check(disabling).throws<MediaOperationInvalidated>((error) {
          error
              .has((value) => value.reason, 'reason')
              .equals(MediaOperationInvalidation.reconnecting);
        });
      },
    );

    for (final enabled in [true, false]) {
      test('toggling the microphone to $enabled keeps capture open', () async {
        await media.setMicrophoneEnabled(enabled);

        final options =
            verify(
                  () => participant.setMicrophoneEnabled(
                    enabled,
                    audioCaptureOptions: captureAny(
                      named: 'audioCaptureOptions',
                    ),
                  ),
                ).captured.single
                as AudioCaptureOptions?;
        check(options)
            .isNotNull()
            .has((o) => o.stopAudioCaptureOnMute, 'stopAudioCaptureOnMute')
            .isFalse();
      });
    }

    test('rooms default to the same soft mute for server-side mutes', () {
      final options = LiveKitLocalMedia.applyCapturePolicy(
        const RoomOptions(adaptiveStream: true),
      );

      check(
        options.defaultAudioCaptureOptions.stopAudioCaptureOnMute,
      ).isFalse();
      check(options.adaptiveStream).isTrue();
    });

    test('unmuting restarts a microphone whose capture was stopped', () async {
      final publication = MockLocalAudioTrackPublication();
      final track = MockLocalAudioTrack(muted: true, isActive: false);
      when(() => publication.track).thenReturn(track);
      when(
        () => participant.getTrackPublicationBySource(TrackSource.microphone),
      ).thenReturn(publication);
      when(track.restartTrack).thenAnswer((_) async {});

      await media.setMicrophoneEnabled(true);

      verifyInOrder([
        track.restartTrack,
        () => participant.setMicrophoneEnabled(
          true,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ]);
    });

    test('unmuting a live microphone does not restart capture', () async {
      final publication = MockLocalAudioTrackPublication();
      final track = MockLocalAudioTrack(muted: true);
      when(() => publication.track).thenReturn(track);
      when(
        () => participant.getTrackPublicationBySource(TrackSource.microphone),
      ).thenReturn(publication);

      await media.setMicrophoneEnabled(true);

      verifyNever(track.restartTrack);
    });

    test('the microphone reads on once its track unmutes', () {
      // LiveKit updates the publication's mute flag from an async event, so
      // right after an unmute it still says muted.
      final publication = MockLocalAudioTrackPublication();
      final unmuted = MockLocalAudioTrack();
      final muted = MockLocalAudioTrack(muted: true);
      when(() => publication.muted).thenReturn(true);
      when(
        () => participant.getTrackPublicationBySource(TrackSource.microphone),
      ).thenReturn(publication);

      when(() => publication.track).thenReturn(unmuted);
      check(media.isMicrophoneEnabled).isTrue();

      when(() => publication.track).thenReturn(muted);
      check(media.isMicrophoneEnabled).isFalse();
    });

    test('joining muted mutes the microphone before publishing it', () async {
      final track = MockLocalAudioTrack();
      when(
        () => participant.publishAudioTrack(track),
      ).thenAnswer((_) async => MockLocalAudioTrackPublication());

      await media.publishJoinMicrophone(track, muted: true);

      verifyInOrder([
        () => track.mute(stopOnMute: false),
        () => participant.publishAudioTrack(track),
      ]);
    });

    test(
      'a muted join skips publish if room generation changes during mute',
      () async {
        final track = MockLocalAudioTrack();
        final muteStarted = Completer<void>();
        final finishMute = Completer<bool>();
        when(() => track.mute(stopOnMute: false)).thenAnswer((_) {
          muteStarted.complete();
          return finishMute.future;
        });
        when(participant.unpublishAllTracks).thenAnswer((_) async {});

        final joining = media.publishJoinMicrophone(track, muted: true);
        await muteStarted.future;
        final releasing = media.release();
        finishMute.complete(true);

        check(await joining).isFalse();
        await releasing;
        verifyNever(() => participant.publishAudioTrack(track));
      },
    );

    test(
      'a completed join publish transfers ownership across room change',
      () async {
        final track = MockLocalAudioTrack();
        final publishing = Completer<void>();
        final reply = Completer<MockLocalAudioTrackPublication>();
        when(() => participant.publishAudioTrack(track)).thenAnswer((_) {
          publishing.complete();
          return reply.future;
        });
        when(
          () => participant.removePublishedTrack(any()),
        ).thenAnswer((_) async {});
        final nextRoom = _MockRoom();
        final nextParticipant = MockLocalParticipant();
        when(() => nextRoom.localParticipant).thenReturn(nextParticipant);
        when(() => nextRoom.roomOptions).thenReturn(const RoomOptions());
        when(
          nextRoom.createListener,
        ).thenAnswer((_) => EventsListener(EventsEmitter<RoomEvent>()));

        final join = media.publishJoinMicrophone(track, muted: false);
        await publishing.future;
        media.attach(nextRoom);
        reply.complete(MockLocalAudioTrackPublication());

        check(await join).isTrue();
        verifyNever(() => participant.removePublishedTrack(any()));
      },
    );

    test('a join publish after release reports it did not publish', () async {
      when(participant.unpublishAllTracks).thenAnswer((_) async {});
      final track = MockLocalAudioTrack();

      await media.release();
      final published = await media.publishJoinMicrophone(track, muted: false);

      // The caller keeps ownership, so the unpublished track still gets
      // stopped rather than being left capturing.
      check(published).isFalse();
      verifyNever(() => participant.publishAudioTrack(track));
    });

    test('capture stays released for the room after release', () async {
      when(participant.unpublishAllTracks).thenAnswer((_) async {});

      final release = media.release();
      // A late automatic unmute during shutdown.
      final unmute = media.setMicrophoneEnabled(true);
      await Future.wait([release, unmute]);

      verifyNever(
        () => participant.setMicrophoneEnabled(
          any(),
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      );
    });

    test('reports local mutes but not remote ones', () async {
      final afterAttach = changes;

      roomEvents
        ..emit(
          TrackMutedEvent(
            participant: MockRemoteParticipant('remote', 'Remote'),
            publication: MockRemoteTrackPublication(),
          ),
        )
        ..emit(
          TrackMutedEvent(
            participant: participant,
            publication: MockLocalTrackPublication(),
          ),
        );
      await pumpEventQueue();

      check(changes).equals(afterAttach + 1);
    });

    test('stops reporting after the room is detached', () async {
      media.attach(null);
      final afterDetach = changes;

      roomEvents.emit(
        TrackMutedEvent(
          participant: participant,
          publication: MockLocalTrackPublication(),
        ),
      );
      await pumpEventQueue();

      check(changes).equals(afterDetach);
      check(media.isAvailable).isFalse();
    });

    group('switching camera facing while the camera is off', () {
      late MockLocalVideoTrack camera;
      late bool cameraMuted;

      setUp(() {
        cameraMuted = true;
        camera = MockLocalVideoTrack();
        when(() => camera.muted).thenAnswer((_) => cameraMuted);
        final publication = MockLocalTrackPublication(videoTrack: camera);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(publication);
        when(
          () => participant.setCameraEnabled(
            any(),
            cameraCaptureOptions: any(named: 'cameraCaptureOptions'),
          ),
        ).thenAnswer((_) async {
          cameraMuted = false;
          return null;
        });
        when(() => camera.restartTrack(any())).thenAnswer((_) async {});
        when(() => camera.simulcastCodecs).thenReturn({});
      });

      test('keeps the camera off and reports the new facing', () async {
        final before = changes;

        await media.switchCameraFacing();

        verifyNever(() => participant.publishVideoTrack(any()));
        verifyNever(
          () => participant.setCameraEnabled(
            any(),
            cameraCaptureOptions: any(named: 'cameraCaptureOptions'),
          ),
        );
        check(media.cameraFacing).equals(CameraFacing.back);
        check(changes).isGreaterThan(before);
      });

      test('turns the camera on facing the chosen way', () async {
        await media.switchCameraFacing();

        await media.setCameraEnabled(true);

        final restarted =
            verify(() => camera.restartTrack(captureAny())).captured.single
                as CameraCaptureOptions;
        check(restarted.cameraPosition).equals(CameraPosition.back);
      });
    });

    group('a new camera', () {
      late MockLocalVideoTrack captured;
      late LiveKitLocalMedia cameraMedia;

      setUp(() {
        captured = MockLocalVideoTrack();
        when(captured.stop).thenAnswer((_) async => true);
        when(captured.dispose).thenAnswer((_) async => true);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(null);
        cameraMedia = LiveKitLocalMedia(
          cameraCaptureOptions: SessionController.defaultCameraCaptureOptions,
          createCameraTrack: (_) async => captured,
        )..attach(room);
      });

      tearDown(() => cameraMedia.attach(null));

      test('disposes capture that completes after room replacement', () async {
        final capture = Completer<LocalVideoTrack>();
        final deferredMedia = LiveKitLocalMedia(
          cameraCaptureOptions: SessionController.defaultCameraCaptureOptions,
          createCameraTrack: (_) => capture.future,
        )..attach(room);
        addTearDown(() => deferredMedia.attach(null));
        final replacement = _MockRoom();
        final replacementParticipant = MockLocalParticipant();
        when(
          () => replacement.localParticipant,
        ).thenReturn(replacementParticipant);
        when(() => replacement.roomOptions).thenReturn(const RoomOptions());
        when(
          replacement.createListener,
        ).thenAnswer((_) => EventsListener(EventsEmitter<RoomEvent>()));

        when(captured.stop).thenThrow(StateError('stop failed'));
        final enabling = deferredMedia.setCameraEnabled(true);
        await pumpEventQueue();
        deferredMedia.attach(replacement);
        capture.complete(captured);
        await enabling;

        verifyNever(() => participant.publishVideoTrack(captured));
        verify(captured.stop).called(1);
        verify(captured.dispose).called(1);
      });

      test('leaves successful publication ownership to the old room', () async {
        final publicationStarted = Completer<void>();
        final publishReply = Completer<MockLocalTrackPublication>();
        final publication = MockLocalTrackPublication(videoTrack: captured);
        when(() => publication.sid).thenReturn('camera-publication');
        when(() => participant.publishVideoTrack(captured)).thenAnswer((_) {
          publicationStarted.complete();
          return publishReply.future;
        });

        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(null);
        final replacement = _MockRoom();
        final replacementParticipant = MockLocalParticipant();
        when(
          () => replacement.localParticipant,
        ).thenReturn(replacementParticipant);
        when(() => replacement.roomOptions).thenReturn(const RoomOptions());
        when(
          replacement.createListener,
        ).thenAnswer((_) => EventsListener(EventsEmitter<RoomEvent>()));

        final enabling = cameraMedia.setCameraEnabled(true);
        await publicationStarted.future;
        cameraMedia.attach(replacement);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(publication);
        publishReply.complete(publication);
        await enabling;

        verifyNever(
          () => participant.removePublishedTrack('camera-publication'),
        );
        verifyNever(captured.stop);
        verifyNever(captured.dispose);
      });

      test('is captured, then published', () async {
        when(() => participant.publishVideoTrack(captured)).thenAnswer(
          (_) async => MockLocalTrackPublication(videoTrack: captured),
        );

        await cameraMedia.setCameraEnabled(true);

        verify(() => participant.publishVideoTrack(captured)).called(1);
        verifyNever(captured.stop);
        verifyNever(captured.dispose);
      });

      test(
        "X14: is stopped and disposed when the room can't take it",
        () async {
          when(
            () => participant.publishVideoTrack(captured),
          ).thenThrow(TrackPublishException());

          await check(
            cameraMedia.setCameraEnabled(true),
          ).throws<MediaPublishException>();
          verify(captured.stop).called(1);
          verify(captured.dispose).called(1);
        },
      );

      test('is disposed even when stopping it fails', () async {
        when(
          () => participant.publishVideoTrack(captured),
        ).thenThrow(TrackPublishException());
        when(captured.stop).thenThrow(StateError('stop failed'));

        await check(
          cameraMedia.setCameraEnabled(true),
        ).throws<MediaPublishException>();
        verify(captured.dispose).called(1);
      });

      test('a capture failure is not a publish failure', () async {
        final refusal = TrackCreateException('NotAllowedError');
        final failing = LiveKitLocalMedia(
          cameraCaptureOptions: SessionController.defaultCameraCaptureOptions,
          createCameraTrack: (_) async => throw refusal,
        )..attach(room);
        addTearDown(() => failing.attach(null));

        Object? thrown;
        try {
          await failing.setCameraEnabled(true);
        } on Object catch (caught) {
          thrown = caught;
        }
        check(thrown).identicalTo(refusal);
        verifyNever(() => participant.publishVideoTrack(any()));
      });
    });

    group('capture lost', () {
      late List<CaptureLost> lost;
      late _CaptureTrack microphone;
      late _CaptureTrack camera;
      late MockLocalAudioTrackPublication microphonePublication;
      late MockLocalAudioTrackPublication cameraPublication;

      setUp(() {
        lost = [];
        media.captureLost.listen(lost.add);
        microphone = _CaptureTrack(TrackSource.microphone);
        camera = _CaptureTrack(TrackSource.camera);
        microphonePublication = _publicationOf(microphone);
        cameraPublication = _publicationOf(camera);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.microphone),
        ).thenReturn(microphonePublication);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(cameraPublication);
        when(
          () => participant.setCameraEnabled(
            any(),
            cameraCaptureOptions: any(named: 'cameraCaptureOptions'),
          ),
        ).thenAnswer((_) async => null);
        when(() => participant.unpublishAllTracks()).thenAnswer((_) async {});
      });

      test('X13: a live microphone that stops on its own is lost', () async {
        await media.setMicrophoneEnabled(true);

        microphone.endCapture();
        await pumpEventQueue();

        check(
          lost.map((l) => (l.kind, l.wasOn)),
        ).deepEquals([(MediaKind.microphone, true)]);
        // Stopped and muted, so the controls show it off and turning it on
        // restarts capture.
        verify(() => microphonePublication.mute(stopOnMute: true)).called(1);
      });

      test('X13: a muted microphone that stops is lost, but was off', () async {
        await media.setMicrophoneEnabled(false);
        microphone
          ..isMuted = true
          ..endCapture();
        await pumpEventQueue();

        check(
          lost.map((l) => (l.kind, l.wasOn)),
        ).deepEquals([(MediaKind.microphone, false)]);
      });

      test('X13: a camera that stops while on is lost', () async {
        await media.setCameraEnabled(true);

        camera.endCapture();
        await pumpEventQueue();

        check(
          lost.map((l) => (l.kind, l.wasOn)),
        ).deepEquals([(MediaKind.camera, true)]);
      });

      test(
        'camera loss is still detected while reconnect commands are paused',
        () async {
          await media.setCameraEnabled(true);
          media.pauseForReconnect(room);

          camera.endCapture();
          await pumpEventQueue();

          check(
            lost.map((l) => (l.kind, l.wasOn)),
          ).deepEquals([(MediaKind.camera, true)]);
        },
      );

      test('turning the camera off is not a loss', () async {
        await media.setCameraEnabled(true);
        await media.setCameraEnabled(false);

        camera.endCapture();
        await pumpEventQueue();

        check(lost).isEmpty();
      });

      test('a camera that failed to turn on is not lost later', () async {
        await media.setMicrophoneEnabled(true);
        when(
          () => participant.setCameraEnabled(
            true,
            cameraCaptureOptions: any(named: 'cameraCaptureOptions'),
          ),
        ).thenThrow(Exception('NotAllowedError'));
        await check(media.setCameraEnabled(true)).throws<Exception>();

        camera.endCapture();
        await pumpEventQueue();

        check(lost).isEmpty();
      });

      test('a lost camera is reported once, even after LiveKit unpublished '
          'it', () async {
        await media.setCameraEnabled(true);
        // LiveKit's own end handler removes the publication first.
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(null);
        camera.endCapture();
        await pumpEventQueue();

        final republished = _CaptureTrack(TrackSource.camera);
        final publication = _publicationOf(republished);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.camera),
        ).thenReturn(publication);
        await media.setMicrophoneEnabled(true);
        republished.endCapture();
        await pumpEventQueue();

        check(lost.map((l) => l.kind)).deepEquals([MediaKind.camera]);
      });

      test(
        'a republished capture uses its current publication observer',
        () async {
          var sdkEndCallbacks = 0;
          microphone.mediaStreamTrack.onEnded = () => sdkEndCallbacks++;
          await media.setMicrophoneEnabled(true);
          final republished = _publicationOf(microphone);
          when(
            () =>
                participant.getTrackPublicationBySource(TrackSource.microphone),
          ).thenReturn(republished);
          await media.setMicrophoneEnabled(true);

          microphone.endCapture();
          await pumpEventQueue();

          check(
            lost.map((loss) => loss.kind),
          ).deepEquals([MediaKind.microphone]);
          check(sdkEndCallbacks).equals(1);
          verify(() => republished.mute(stopOnMute: true)).called(1);
          verifyNever(() => microphonePublication.mute(stopOnMute: true));
        },
      );

      test(
        'capture loss is muted after a full reconnect generation change',
        () async {
          await media.setMicrophoneEnabled(true);
          media.pauseForReconnect(room);
          await media.resumeAfterReconnect(room);

          microphone.endCapture();
          await pumpEventQueue();

          check(
            lost.map((loss) => loss.kind),
          ).deepEquals([MediaKind.microphone]);
          verify(() => microphonePublication.mute(stopOnMute: true)).called(1);
        },
      );

      test(
        'an ended capture is ignored after its publication is replaced',
        () async {
          await media.setMicrophoneEnabled(true);
          final oldEnded = microphone.mediaStreamTrack.onEnded!;
          final replacement = _CaptureTrack(TrackSource.microphone);
          final replacementPublication = _publicationOf(replacement);
          when(
            () =>
                participant.getTrackPublicationBySource(TrackSource.microphone),
          ).thenReturn(replacementPublication);

          oldEnded();
          await pumpEventQueue();

          check(lost).isEmpty();
          verifyNever(() => microphonePublication.mute(stopOnMute: true));
        },
      );

      test(
        'X13: any media operation hooks the capture it leaves behind',
        () async {
          await media.setCameraEnabled(true);
          // A camera switch replaces the capture inside a media operation.
          camera.mediaStreamTrack = MockMediaStreamTrack();
          await media.setMicrophoneEnabled(true);

          camera.endCapture();
          await pumpEventQueue();

          check(lost.map((l) => l.kind)).deepEquals([MediaKind.camera]);
        },
      );

      test('queued loss mute skips a replaced publication', () async {
        await media.setMicrophoneEnabled(true);
        final operationComplete = Completer<LocalTrackPublication?>();
        when(
          () => participant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) => operationComplete.future);
        final operation = media.setMicrophoneEnabled(true);
        await pumpEventQueue();

        microphone.endCapture();
        final replacement = _CaptureTrack(TrackSource.microphone);
        final replacementPublication = _publicationOf(replacement);
        when(
          () => participant.getTrackPublicationBySource(TrackSource.microphone),
        ).thenReturn(replacementPublication);
        operationComplete.complete(null);
        await operation;
        await pumpEventQueue();

        verifyNever(() => microphonePublication.mute(stopOnMute: true));
      });

      test('release is not a loss, including while unpublishing', () async {
        await media.setMicrophoneEnabled(true);
        final unpublishing = Completer<void>();
        final release = Completer<void>();
        when(() => participant.unpublishAllTracks()).thenAnswer((_) {
          unpublishing.complete();
          return release.future;
        });

        final releasing = media.release();
        await unpublishing.future;
        microphone.endCapture();
        await pumpEventQueue();
        release.complete();
        await releasing;

        check(lost).isEmpty();
      });

      test(
        'releaseRoom drains detached room without blocking current room',
        () async {
          final operationStarted = Completer<void>();
          final finishOperation = Completer<LocalTrackPublication?>();
          when(
            () => participant.setMicrophoneEnabled(
              true,
              audioCaptureOptions: any(named: 'audioCaptureOptions'),
            ),
          ).thenAnswer((_) {
            operationStarted.complete();
            return finishOperation.future;
          });
          final oldOperation = media.setMicrophoneEnabled(true);
          await operationStarted.future;

          final nextRoom = _MockRoom();
          final nextParticipant = MockLocalParticipant();
          when(() => nextRoom.localParticipant).thenReturn(nextParticipant);
          when(() => nextRoom.roomOptions).thenReturn(const RoomOptions());
          when(
            nextRoom.createListener,
          ).thenAnswer((_) => EventsListener(EventsEmitter<RoomEvent>()));
          when(
            () => nextParticipant.setMicrophoneEnabled(
              true,
              audioCaptureOptions: any(named: 'audioCaptureOptions'),
            ),
          ).thenAnswer((_) async => null);
          media.attach(nextRoom);

          final releasingOldRoom = media.releaseRoom(room);
          await media.setMicrophoneEnabled(true);
          verify(
            () => nextParticipant.setMicrophoneEnabled(
              true,
              audioCaptureOptions: any(named: 'audioCaptureOptions'),
            ),
          ).called(1);
          verifyNever(() => participant.unpublishAllTracks());

          finishOperation.complete(null);
          await oldOperation;
          await releasingOldRoom;
          verify(() => participant.unpublishAllTracks()).called(1);
          verifyNever(nextParticipant.unpublishAllTracks);

          media.detachRoom(room);
          check(media.isAvailable).isTrue();
        },
      );

      test('room B work proceeds while room A release is pending', () async {
        final unpublishing = Completer<void>();
        final finishRelease = Completer<void>();
        when(() => participant.unpublishAllTracks()).thenAnswer((_) {
          unpublishing.complete();
          return finishRelease.future;
        });
        final releasing = media.release();
        await unpublishing.future;

        final nextRoom = _MockRoom();
        final nextParticipant = MockLocalParticipant();
        final nextEvents = EventsEmitter<RoomEvent>();
        when(() => nextRoom.localParticipant).thenReturn(nextParticipant);
        when(() => nextRoom.roomOptions).thenReturn(const RoomOptions());
        when(
          nextRoom.createListener,
        ).thenAnswer((_) => EventsListener(nextEvents));
        when(
          () => nextParticipant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).thenAnswer((_) async => null);
        media.attach(nextRoom);

        await media.setMicrophoneEnabled(true);

        verify(
          () => nextParticipant.setMicrophoneEnabled(
            true,
            audioCaptureOptions: any(named: 'audioCaptureOptions'),
          ),
        ).called(1);
        finishRelease.complete();
        await releasing;
      });

      test(
        'capture end from a detached room is ignored after reattach',
        () async {
          await media.setMicrophoneEnabled(true);
          final oldEnded = microphone.mediaStreamTrack.onEnded!;
          final nextRoom = _MockRoom();
          final nextParticipant = MockLocalParticipant();
          when(() => nextRoom.localParticipant).thenReturn(nextParticipant);
          when(() => nextRoom.roomOptions).thenReturn(const RoomOptions());
          when(
            nextRoom.createListener,
          ).thenAnswer((_) => EventsListener(EventsEmitter<RoomEvent>()));
          media.attach(nextRoom);
          clearInteractions(participant);

          oldEnded();
          await pumpEventQueue();

          check(lost).isEmpty();
          verifyNever(
            () =>
                participant.getTrackPublicationBySource(TrackSource.microphone),
          );
        },
      );

      test("keeps LiveKit's own end handler", () async {
        var liveKitHandled = false;
        microphone.mediaStreamTrack.onEnded = () => liveKitHandled = true;
        await media.setMicrophoneEnabled(true);

        microphone.endCapture();
        await pumpEventQueue();

        check(liveKitHandled).isTrue();
        check(lost).length.equals(1);
      });

      test('X13: a capture restarted by unmuting is still watched', () async {
        microphone.isCapturing = false;
        when(() => microphone.restartTrack()).thenAnswer((_) async {
          microphone
            ..mediaStreamTrack = MockMediaStreamTrack()
            ..isCapturing = true;
        });

        await media.setMicrophoneEnabled(true);
        microphone.endCapture();
        await pumpEventQueue();

        check(lost).length.equals(1);
      });
    });
  });
}

MockLocalAudioTrackPublication _publicationOf(_CaptureTrack track) {
  final publication = MockLocalAudioTrackPublication();
  when(() => publication.track).thenReturn(track);
  when(
    () => publication.mute(stopOnMute: any(named: 'stopOnMute')),
  ).thenAnswer((_) async {});
  return publication;
}

/// A local track whose capture can end, like the SDK reports when a
/// permission is revoked or a device is unplugged.
class _CaptureTrack extends MockLocalAudioTrack {
  _CaptureTrack(this._source) {
    when(() => muted).thenAnswer((_) => isMuted);
    when(() => isActive).thenAnswer((_) => isCapturing);
  }

  final TrackSource _source;
  bool isMuted = false;
  bool isCapturing = true;

  @override
  TrackSource get source => _source;

  @override
  webrtc.MediaStreamTrack mediaStreamTrack = MockMediaStreamTrack();

  void endCapture() => mediaStreamTrack.onEnded?.call();
}
