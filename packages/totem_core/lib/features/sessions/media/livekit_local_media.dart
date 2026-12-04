import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:livekit_client/livekit_client.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/media/livekit_support.dart';
import 'package:totem_core/features/sessions/media/local_media.dart';
import 'package:totem_core/features/sessions/media/web_audio_output_router.dart';

/// [LocalMedia] backed by the LiveKit Flutter SDK.
///
/// The session controller owns one instance for its lifetime and attaches
/// each new [Room] to it. Every capture operation on the local participant
/// goes through this class, so the microphone's mute policy is decided here
/// and nowhere else.
///
/// The policy: muting disables the microphone track instead of stopping
/// capture. Stopping and reacquiring the microphone makes Android Chrome
/// switch audio modes, which leaves playback and capture quiet until the
/// page reloads. Capture stops only in [release].
///
/// LiveKit reads the policy from more than one place. `setSourceEnabled`
/// only reads the options passed to it, while server-side mutes, such as a
/// keeper muting a participant, only read the room defaults set by
/// [applyCapturePolicy]. Both must agree: a soft unmute does not restart a
/// track that a hard mute stopped.
class LiveKitLocalMedia implements LocalMedia {
  LiveKitLocalMedia({
    required this.cameraCaptureOptions,
    this.createCameraTrack = LocalVideoTrack.createCameraTrack,
    WebAudioOutputRouter? webAudioOutputRouter,
  }) : _webAudioOutputRouter = webAudioOutputRouter ?? WebAudioOutputRouter();

  /// Capture options used when this class creates a camera track.
  final CameraCaptureOptions cameraCaptureOptions;
  final WebAudioOutputRouter _webAudioOutputRouter;

  /// Captures a new camera; replaceable in tests.
  final Future<LocalVideoTrack> Function(CameraCaptureOptions options)
  createCameraTrack;

  static const _microphoneCaptureOptions = AudioCaptureOptions(
    stopAudioCaptureOnMute: false,
  );

  /// Sets the room defaults that server-side mutes read. Every room the
  /// session creates must pass through this.
  static RoomOptions applyCapturePolicy(RoomOptions options) =>
      options.copyWith(defaultAudioCaptureOptions: _microphoneCaptureOptions);

  late final _binding = LiveKitRoomBinding(
    (listener, notify) => listener
      ..on<RoomConnectedEvent>((_) => notify())
      ..on<RoomDisconnectedEvent>((_) => notify())
      ..on<LocalTrackPublishedEvent>((_) {
        _hookCaptureEnds();
        notify();
      })
      ..on<LocalTrackUnpublishedEvent>((_) => notify())
      ..on<TrackMutedEvent>((event) {
        if (event.participant is LocalParticipant) notify();
      })
      ..on<TrackUnmutedEvent>((event) {
        if (event.participant is LocalParticipant) notify();
      }),
  );

  void attach(Room? room) {
    if (!identical(room, _room)) {
      _generation++;
      _operationGeneration++;
      _cameraOn = false;
    }

    _binding.attach(room);
    if (room == null) {
      unawaited(_webAudioOutputRouter.stop());
    } else if (supportsAudioOutputSelection) {
      unawaited(_webAudioOutputRouter.start(_binding.notify));
    }
  }

  Room? get _room => _binding.room;

  /// Capture operations run one at a time, in call order, so [release] waits
  /// for a publication still in flight. LiveKit queues its own publishes but
  /// not unpublishing.
  final _roomQueues = Expando<Future<void>>();
  int _generation = 0;
  int _operationGeneration = 0;

  /// The room [release] ran for. Later capture operations on it do nothing,
  /// so a late toggle during shutdown cannot reopen capture.
  final _releasedRooms = Expando<bool>();
  final _roomReleases = Expando<Future<void>>();

  /// Rooms released before their queued unpublish completes.
  final _releasingRooms = Expando<bool>();
  final _reconnectingRooms = Expando<bool>();
  final _reconnectGenerations = Expando<int>();

  /// Audio route resets and applies must not overlap: a late reset from an
  /// earlier hardware event could otherwise undo the current route.
  Future<void> _speakerOutputQueue = Future.value();

  Future<void> _serialize(
    Future<void> Function(
      Room room,
      LocalParticipant participant,
      bool Function() isCurrent,
    )
    operation, {
    bool failIfInvalidated = false,
  }) {
    final room = _room;
    if (room == null) {
      return failIfInvalidated
          ? Future.error(
              const MediaOperationInvalidated(
                MediaOperationInvalidation.terminal,
              ),
            )
          : Future.value();
    }
    return _serializeRoom(
      room,
      operation,
      generation: _operationGeneration,
      reconnectGeneration: _reconnectGenerations[room] ?? 0,
      failIfInvalidated: failIfInvalidated,
    );
  }

  Future<void> _serializeRoom(
    Room room,
    Future<void> Function(
      Room room,
      LocalParticipant participant,
      bool Function() isCurrent,
    )
    operation, {
    required int generation,
    int? reconnectGeneration,
    bool allowReleasing = false,
    bool failIfInvalidated = false,
  }) {
    final participant = room.localParticipant;
    final queue = _roomQueues[room] ?? Future<void>.value();
    final result = queue.then((_) async {
      MediaOperationInvalidation? invalidation() {
        if (_releasedRooms[room] ?? false) {
          return MediaOperationInvalidation.terminal;
        }
        if (!identical(room, _room)) {
          return MediaOperationInvalidation.obsoleteRoom;
        }
        if ((_reconnectingRooms[room] ?? false) ||
            (reconnectGeneration != null &&
                reconnectGeneration != (_reconnectGenerations[room] ?? 0))) {
          return MediaOperationInvalidation.reconnecting;
        }
        if ((_releasingRooms[room] ?? false) || participant == null) {
          return MediaOperationInvalidation.terminal;
        }
        if (generation != _operationGeneration) {
          return MediaOperationInvalidation.obsoleteRoom;
        }
        return null;
      }

      bool isCurrent() => allowReleasing || invalidation() == null;
      if (participant == null || !isCurrent()) {
        final reason = invalidation();
        if (failIfInvalidated && reason != null) {
          throw MediaOperationInvalidated(reason);
        }
        return;
      }
      await operation(room, participant, isCurrent);
      final reason = invalidation();
      if (failIfInvalidated && reason != null) {
        throw MediaOperationInvalidated(reason);
      }
      if (reason == null) _hookCaptureEnds();
    });
    _roomQueues[room] = result.catchError((Object _) {});
    return result;
  }

  LocalParticipant? get _participant => _room?.localParticipant;

  final _captureLost = StreamController<CaptureLost>.broadcast();

  /// Media stream tracks whose end is already observed. LiveKit only watches
  /// the first one a track captures: a restart (switching cameras, or
  /// restarting a stopped microphone) swaps in a new one without a handler,
  /// so every new one is hooked here.
  final _captureEndCallbacks = Expando<void Function()>();

  /// Whether the camera is on and capturing. Set only once turning it on
  /// succeeds, and cleared when it's turned off or its capture ends, since
  /// turning it off stops capture on purpose, which isn't a loss.
  bool _cameraOn = false;

  @override
  Stream<CaptureLost> get captureLost => _captureLost.stream;

  static TrackSource _sourceOf(MediaKind kind) => switch (kind) {
    MediaKind.camera => TrackSource.camera,
    MediaKind.microphone => TrackSource.microphone,
  };

  /// Observes the end of each published microphone and camera capture,
  /// keeping any handler already set, such as LiveKit's own.
  void _hookCaptureEnds() {
    final participant = _participant;
    if (participant == null) return;
    for (final kind in MediaKind.values) {
      final publication = participant.getTrackPublicationBySource(
        _sourceOf(kind),
      );
      final track = publication?.track;
      if (publication == null || track is! LocalTrack) continue;
      final mediaStreamTrack = track.mediaStreamTrack;
      final room = _room;
      if (room == null) continue;
      final generation = _generation;
      void onCaptureEnded() =>
          _onCaptureEnded(room, generation, kind, track, mediaStreamTrack);
      final previousCallback = _captureEndCallbacks[mediaStreamTrack];
      if (previousCallback != null) {
        _captureEndCallbacks[mediaStreamTrack] = onCaptureEnded;
        continue;
      }
      final previous = mediaStreamTrack.onEnded;
      _captureEndCallbacks[mediaStreamTrack] = onCaptureEnded;
      mediaStreamTrack.onEnded = () {
        previous?.call();
        _captureEndCallbacks[mediaStreamTrack]?.call();
      };
    }
  }

  /// A capture ended without this class stopping it: its permission was
  /// revoked or its device went away (X13 in specs/permissions.md).
  void _onCaptureEnded(
    Room room,
    int generation,
    MediaKind kind,
    LocalTrack track,
    Object mediaStreamTrack,
  ) {
    if (!identical(room, _room) ||
        generation != _generation ||
        (_releasedRooms[room] ?? false) ||
        (_releasingRooms[room] ?? false) ||
        !identical(
          room.localParticipant
              ?.getTrackPublicationBySource(_sourceOf(kind))
              ?.track,
          track,
        ) ||
        !identical(track.mediaStreamTrack, mediaStreamTrack)) {
      return;
    }
    if (kind == MediaKind.camera) {
      if (!_cameraOn) return;
      // Cleared here, not in the operation below: LiveKit may already have
      // unpublished the track, which skips that operation.
      _cameraOn = false;
    }
    _captureLost.add(
      CaptureLost(kind, wasOn: kind == MediaKind.camera || !track.muted),
    );
    // Mutes and stops the dead track, so the controls show the device off
    // and turning it on again restarts capture, which reports why it can't.
    final operationGeneration = _operationGeneration;
    unawaited(
      _serializeRoom(room, (_, participant, isCurrent) async {
        final publication = participant.getTrackPublicationBySource(
          _sourceOf(kind),
        );
        if (!isCurrent() ||
            !identical(publication?.track, track) ||
            !identical(track.mediaStreamTrack, mediaStreamTrack)) {
          return;
        }
        await publication!.mute(stopOnMute: true);
      }, generation: operationGeneration).catchError((Object _) {}),
    );
    _binding.notify();
  }

  @override
  Stream<void> get changes => _binding.changes;

  @override
  bool get isAvailable => _participant != null;

  @override
  bool get hasMicrophoneTrack =>
      _participant?.getTrackPublicationBySource(TrackSource.microphone) != null;

  @override
  bool get hasCameraTrack =>
      _participant?.getTrackPublicationBySource(TrackSource.camera) != null;

  @override
  bool get isMicrophoneEnabled {
    // Not the participant's isMicrophoneEnabled(): it reads the
    // publication's mute flag, which LiveKit updates from an async event, so
    // just after an unmute it still says muted.
    final publication = _participant?.getTrackPublicationBySource(
      TrackSource.microphone,
    );
    return publication != null && isTrackLive(publication);
  }

  @override
  bool get isCameraEnabled {
    final publication = _participant?.getTrackPublicationBySource(
      TrackSource.camera,
    );
    return publication != null && isTrackLive(publication);
  }

  LocalVideoTrack? get _activeCameraTrack {
    final publication = _participant?.getTrackPublicationBySource(
      TrackSource.camera,
    );
    if (publication == null || !isTrackLive(publication)) return null;
    final track = publication.track;
    return track is LocalVideoTrack ? track : null;
  }

  @override
  String? get cameraDeviceId {
    final options = _participant
        ?.getTrackPublicationBySource(TrackSource.camera)
        ?.track
        ?.currentOptions;
    if (options is CameraCaptureOptions && options.deviceId != null) {
      return options.deviceId;
    }
    return _room?.roomOptions.defaultCameraCaptureOptions.deviceId;
  }

  @override
  String? get audioOutputDeviceId => kIsWeb
      ? _webAudioOutputRouter.selectedDeviceId
      : _room?.roomOptions.defaultAudioOutputOptions.deviceId;

  @override
  bool get supportsAudioOutputSelection =>
      !kIsWeb || _webAudioOutputRouter.supportsSelection;

  @override
  bool get supportsAudioOutputChooser =>
      kIsWeb && _webAudioOutputRouter.supportsOutputChooser;

  /// The facing chosen while the camera was off, applied when it turns on.
  CameraPosition? _nextCameraPosition;

  CameraPosition? get _cameraPosition {
    final options = _participant
        ?.getTrackPublicationBySource(TrackSource.camera)
        ?.track
        ?.currentOptions;
    return options is CameraCaptureOptions ? options.cameraPosition : null;
  }

  @override
  CameraFacing? get cameraFacing {
    if (_activeCameraTrack == null) return _nextCameraPosition?.toFacing();
    return _cameraPosition?.toFacing();
  }

  @override
  bool get isSpeakerOutputPreferred =>
      AudioManager.instance.isSpeakerOutputPreferred;

  @override
  Future<void> setMicrophoneEnabled(bool enabled) {
    final room = _room;
    if (room != null && (_reconnectingRooms[room] ?? false)) {
      return Future.error(
        const MediaOperationInvalidated(
          MediaOperationInvalidation.reconnecting,
        ),
      );
    }
    return _serialize(
      (_, participant, isCurrent) =>
          _setMicrophoneEnabled(participant, enabled, isCurrent),
      failIfInvalidated: !enabled,
    );
  }

  Future<void> _setMicrophoneEnabled(
    LocalParticipant participant,
    bool enabled,
    bool Function() isCurrent,
  ) async {
    if (enabled) {
      // Something outside this class, such as the OS reclaiming the
      // microphone, may have stopped capture. A soft unmute alone would
      // leave the microphone silent.
      final track = participant
          .getTrackPublicationBySource(TrackSource.microphone)
          ?.track;
      if (track is LocalAudioTrack && !track.isActive) {
        await track.restartTrack();
        if (!isCurrent()) return;
      }
    }
    if (!isCurrent()) return;
    await _publishing(
      () => participant.setMicrophoneEnabled(
        enabled,
        audioCaptureOptions: _microphoneCaptureOptions,
      ),
    );
  }

  /// Runs a LiveKit call that may publish a track, telling the room's
  /// failures apart from capture's. LiveKit reports capture failures as
  /// [TrackCreateException] and [AudioSessionException], or passes the
  /// platform's error through; every other [LiveKitException] comes from the
  /// room, such as publishing while the connection is down.
  static Future<T> _publishing<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on LiveKitException catch (error) {
      if (error is TrackCreateException || error is AudioSessionException) {
        rethrow;
      }
      throw MediaPublishException(error);
    }
  }

  /// Publishes the camera when joining: the [track] handed over from
  /// pre-join, or a new one from the room's default capture options, which
  /// hold the pre-join preferences.
  ///
  /// Returns false if the room was gone or already released, so nothing was
  /// published and the caller still owns [track].
  Future<bool> publishJoinCamera(
    LocalVideoTrack? track, {
    required VideoPublishOptions publishOptions,
  }) async {
    var published = false;
    await _serialize((_, participant, isCurrent) async {
      if (track != null) {
        await participant.publishVideoTrack(
          track,
          publishOptions: publishOptions,
        );
      } else {
        await participant.setCameraEnabled(true);
      }
      if (isCurrent()) _cameraOn = true;
      published = true;
    });
    return published;
  }

  /// Publishes the microphone when joining: the [track] handed over from
  /// pre-join, or a new one. A [muted] track is muted before publishing so
  /// it is never heard; without a pre-join track, a muted microphone is not
  /// opened at all.
  ///
  /// Returns false if the room was gone or already released, so nothing was
  /// published and the caller still owns [track].
  Future<bool> publishJoinMicrophone(
    LocalAudioTrack? track, {
    required bool muted,
  }) async {
    var published = false;
    await _serialize((_, participant, isCurrent) async {
      if (track == null) {
        if (!muted) await _setMicrophoneEnabled(participant, true, isCurrent);
      } else {
        if (muted) {
          await track.mute(
            stopOnMute: _microphoneCaptureOptions.stopAudioCaptureOnMute,
          );
          if (!isCurrent()) return;
        }
        if (!isCurrent()) return;
        await participant.publishAudioTrack(track);
      }
      published = true;
    });
    return published;
  }

  @override
  Future<void> release() {
    final room = _room;
    return room == null ? Future.value() : releaseRoom(room);
  }

  /// Invalidates queued media work while LiveKit is rebuilding a connection.
  /// Initial join publishing is unaffected because this is only called after
  /// LiveKit reports an established connection is reconnecting.
  void pauseForReconnect(Room room) {
    if (!(_reconnectingRooms[room] ?? false) && identical(room, _room)) {
      _operationGeneration++;
      _reconnectGenerations[room] = (_reconnectGenerations[room] ?? 0) + 1;
    }
    _reconnectingRooms[room] = true;
  }

  /// Prevents any further local-media SDK work after LiveKit has started
  /// terminal network cleanup, which already unpublishes the local tracks.
  void markRoomDisconnected(Room room) {
    _reconnectingRooms[room] = false;
    _releasingRooms[room] = true;
    _releasedRooms[room] = true;
    _roomReleases[room] = Future<void>.value();
    if (identical(room, _room)) {
      _generation++;
      _operationGeneration++;
    }
  }

  Future<void> resumeAfterReconnect(Room room) async {
    if (!identical(room, _room) ||
        (_releasedRooms[room] ?? false) ||
        (_releasingRooms[room] ?? false)) {
      return;
    }
    _operationGeneration++;
    _reconnectingRooms[room] = false;
    _hookCaptureEnds();
  }

  Future<void> releaseRoom(Room room) {
    if (_releasedRooms[room] ?? false) {
      return _roomReleases[room] ?? Future.value();
    }
    final pendingRelease = _roomReleases[room];
    if (pendingRelease != null) return pendingRelease;

    _releasingRooms[room] = true;
    final generation = identical(room, _room)
        ? ++_operationGeneration
        : _operationGeneration;
    if (identical(room, _room)) {
      _generation++;
      _cameraOn = false;
    }

    final release = _serializeRoom(
      room,
      (room, participant, _) async {
        _releasedRooms[room] = true;
        // Unpublishing stops each track, including a soft-muted microphone that
        // a mute would leave captured.
        await participant.unpublishAllTracks();
      },
      generation: generation,
      allowReleasing: true,
    );
    _roomReleases[room] = release;
    return release;
  }

  void detachRoom(Room room) {
    if (identical(room, _room)) attach(null);
  }

  @override
  Future<void> setCameraEnabled(bool enabled) {
    final currentRoom = _room;
    if (currentRoom != null && (_reconnectingRooms[currentRoom] ?? false)) {
      return Future.error(
        const MediaOperationInvalidated(
          MediaOperationInvalidation.reconnecting,
        ),
      );
    }
    return _serialize((room, participant, isCurrent) async {
      if (enabled) {
        final position = _nextCameraPosition;
        _nextCameraPosition = null;
        final options = cameraCaptureOptions.copyWith(
          deviceId: room.selectedVideoInputDeviceId,
          cameraPosition: position,
        );
        if (participant.getTrackPublicationBySource(TrackSource.camera) ==
            null) {
          await _publishNewCamera(participant, options, isCurrent);
          if (!isCurrent()) return;
        } else {
          await _publishing(
            () => participant.setCameraEnabled(
              true,
              cameraCaptureOptions: options,
            ),
          );
          if (!isCurrent()) return;
        }
        // Unmuting an existing camera keeps the facing it was captured
        // with, ignoring the options above.
        final track = _activeCameraTrack;
        if (position != null && track != null && _cameraPosition != position) {
          await track.setCameraPosition(position);
          if (!isCurrent()) return;
        }
        _cameraOn = true;
      } else {
        _cameraOn = false;
        await participant.setCameraEnabled(false);
      }
    }, failIfInvalidated: !enabled);
  }

  Future<void> _stopAndDispose(LocalVideoTrack track) async {
    for (final (step, cleanUp) in [
      ('stop', track.stop),
      ('dispose', track.dispose),
    ]) {
      try {
        await cleanUp();
      } catch (error, stackTrace) {
        ErrorHandler.logError(
          error,
          stackTrace: stackTrace,
          message: 'Failed to $step a stale camera capture',
        );
      }
    }
  }

  /// Captures a camera, then publishes it. LiveKit's own `setCameraEnabled`
  /// leaves the capture running when publishing fails, so the camera stays
  /// on with nothing sent; here a failed publish stops and disposes it, since
  /// nothing else owns an unpublished track.
  Future<void> _publishNewCamera(
    LocalParticipant participant,
    CameraCaptureOptions options,
    bool Function() isCurrent,
  ) async {
    final track = await createCameraTrack(options);
    if (!isCurrent()) {
      await _stopAndDispose(track);
      return;
    }
    try {
      await _publishing(() => participant.publishVideoTrack(track));
    } catch (_) {
      // Stopped first on its own, so a failed stop still lets dispose free
      // the track's events.
      for (final (step, cleanUp) in [
        ('stop', track.stop),
        ('dispose', track.dispose),
      ]) {
        try {
          await cleanUp();
        } catch (error, stackTrace) {
          ErrorHandler.logError(
            error,
            stackTrace: stackTrace,
            message: 'Failed to $step a camera that could not be published',
          );
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> setCameraFacing(CameraFacing facing) =>
      _serialize((_, _, isCurrent) async {
        final position = facing.toLiveKit();
        final track = _activeCameraTrack;
        if (track != null) {
          final options = track.currentOptions as CameraCaptureOptions;
          if (options.cameraPosition != position) {
            await track.setCameraPosition(position);
          }
          return;
        }
        if (_nextCameraPosition == position) return;
        _nextCameraPosition = position;
        _binding.notify();
      });

  @override
  Future<void> switchCameraFacing() => _serialize((_, _, isCurrent) async {
    final track = _activeCameraTrack;
    if (track != null) {
      final options = track.currentOptions as CameraCaptureOptions;
      await track.setCameraPosition(options.cameraPosition.switched());
      return;
    }
    final current =
        _nextCameraPosition ??
        _cameraPosition ??
        cameraCaptureOptions.cameraPosition;
    _nextCameraPosition = current.switched();
    _binding.notify();
  });

  @override
  Future<void> selectCamera(MediaDeviceInfo device) =>
      _serialize((room, _, isCurrent) async {
        await room.setVideoInputDevice(device.toLiveKit());
        if (!isCurrent()) return;
      });

  @override
  Future<void> selectAudioOutput(MediaDeviceInfo device) async {
    if (kIsWeb) {
      if (!supportsAudioOutputSelection) {
        throw UnsupportedError(
          'Browser audio-output selection is unavailable.',
        );
      }
      await _webAudioOutputRouter.select(device);
      return;
    }
    // See https://github.com/livekit/client-sdk-flutter/issues/858
    await _room?.setAudioOutputDevice(device.toLiveKit());
  }

  @override
  Future<void> requestAudioOutput() async {
    if (!kIsWeb || !supportsAudioOutputChooser) {
      throw UnsupportedError('Browser audio-output selection is unavailable.');
    }
    await _webAudioOutputRouter.requestAudioOutput();
  }

  @override
  Future<void> setSpeakerOutputPreferred(bool preferred) {
    if (kIsWeb) return Future.value();
    final result = _speakerOutputQueue.then((_) async {
      // LiveKit does not reliably turn the speakerphone on when it is already
      // marked preferred, so reset it first.
      await AudioManager.instance
          .setSpeakerOutputPreferred(false)
          .timeout(const Duration(seconds: 5));
      if (preferred) {
        await AudioManager.instance
            .setSpeakerOutputPreferred(true)
            .timeout(const Duration(seconds: 5));
      }
    });
    _speakerOutputQueue = result.catchError((Object _) {});
    return result;
  }
}

/// [MediaDeviceCatalog] backed by LiveKit's [Hardware] singleton.
class LiveKitDeviceCatalog implements MediaDeviceCatalog {
  const LiveKitDeviceCatalog();

  @override
  Future<List<MediaDeviceInfo>> devices() async {
    final devices = await Hardware.instance.enumerateDevices();
    return devices.map(mediaDeviceInfoFromLiveKit).nonNulls.toList();
  }

  @override
  Stream<List<MediaDeviceInfo>> get changes =>
      Hardware.instance.onDeviceChange.stream.map(
        (devices) => devices.map(mediaDeviceInfoFromLiveKit).nonNulls.toList(),
      );
}

/// Returns null for device kinds the app does not use.
MediaDeviceInfo? mediaDeviceInfoFromLiveKit(MediaDevice device) {
  final kind = switch (device.kind) {
    'audioinput' => MediaDeviceKind.audioInput,
    'audiooutput' => MediaDeviceKind.audioOutput,
    'videoinput' => MediaDeviceKind.videoInput,
    _ => null,
  };
  if (kind == null) return null;
  return MediaDeviceInfo(
    id: device.deviceId,
    label: device.label,
    kind: kind,
    groupId: device.groupId,
  );
}

extension MediaDeviceInfoLiveKit on MediaDeviceInfo {
  MediaDevice toLiveKit() => MediaDevice(id, label, switch (kind) {
    MediaDeviceKind.audioInput => 'audioinput',
    MediaDeviceKind.audioOutput => 'audiooutput',
    MediaDeviceKind.videoInput => 'videoinput',
  }, groupId);
}

extension CameraFacingLiveKit on CameraFacing {
  CameraPosition toLiveKit() => switch (this) {
    CameraFacing.front => CameraPosition.front,
    CameraFacing.back => CameraPosition.back,
  };
}

extension CameraPositionFacing on CameraPosition {
  CameraFacing toFacing() => switch (this) {
    CameraPosition.front => CameraFacing.front,
    CameraPosition.back => CameraFacing.back,
  };
}
