import 'package:flutter/foundation.dart';
import 'package:totem_core/features/permissions/model.dart';

/// App-owned boundary between session code and the media SDK.
///
/// Controllers and widgets use these types instead of SDK classes so the media
/// backend can differ per platform (for example, the LiveKit JS SDK on web)
/// without changing session logic, and so tests can use plain fakes.

enum MediaDeviceKind { audioInput, audioOutput, videoInput }

@immutable
class MediaDeviceInfo {
  const MediaDeviceInfo({
    required this.id,
    required this.label,
    required this.kind,
    this.groupId,
  });

  final String id;

  /// The label reported by the platform. Browsers report an empty label until
  /// the user grants media permission.
  final String label;
  final MediaDeviceKind kind;
  final String? groupId;

  String get displayLabel {
    if (label.isNotEmpty) return label;
    return switch (kind) {
      MediaDeviceKind.audioInput => 'Microphone',
      MediaDeviceKind.audioOutput => 'Speaker',
      MediaDeviceKind.videoInput => 'Camera',
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MediaDeviceInfo &&
        other.id == id &&
        other.label == label &&
        other.kind == kind &&
        other.groupId == groupId;
  }

  @override
  int get hashCode => Object.hash(id, label, kind, groupId);

  @override
  String toString() => 'MediaDeviceInfo($kind, $id, $label)';
}

enum CameraFacing {
  front,
  back;

  CameraFacing get switched => switch (this) {
    CameraFacing.front => CameraFacing.back,
    CameraFacing.back => CameraFacing.front,
  };
}

/// Lists the capture and playback devices. Usable before joining a room.
abstract interface class MediaDeviceCatalog {
  Future<List<MediaDeviceInfo>> devices();

  /// Emits the full device list whenever a device is added or removed.
  Stream<List<MediaDeviceInfo>> get changes;
}

/// A published microphone or camera track that stopped capturing on its
/// own, such as when its permission was revoked or the device was unplugged.
@immutable
class CaptureLost {
  const CaptureLost(this.kind, {required this.wasOn});

  final MediaKind kind;

  /// Whether the device was on (for the microphone, unmuted) when capture
  /// stopped, so the user was relying on it.
  final bool wasOn;
}

enum MediaOperationInvalidation { obsoleteRoom, reconnecting, terminal }

class MediaOperationInvalidated implements Exception {
  const MediaOperationInvalidated(this.reason);

  final MediaOperationInvalidation reason;

  @override
  String toString() => 'Media operation invalidated: ${reason.name}';
}

/// Turning a device on captured it, but the room couldn't take its track,
/// such as while its connection is down. The device and its permission are
/// fine, so this isn't a capture failure.
class MediaPublishException implements Exception {
  const MediaPublishException(this.cause);

  final Object cause;

  @override
  String toString() => 'MediaPublishException: $cause';
}

/// The local participant's microphone, camera and audio output in a room.
abstract interface class LocalMedia {
  /// Emits whenever any getter below may have changed, including changes made
  /// outside this interface, such as a keeper muting the participant.
  Stream<void> get changes;

  /// Emits when a published track stops capturing without this interface
  /// stopping it. Turning the camera off and [release] never emit.
  Stream<CaptureLost> get captureLost;

  /// Whether a room is attached that local media can be published to.
  bool get isAvailable;

  /// Whether a microphone or camera track is published, muted or not. Before
  /// that, callers fall back to the user's join preferences.
  bool get hasMicrophoneTrack;
  bool get hasCameraTrack;

  bool get isMicrophoneEnabled;
  bool get isCameraEnabled;

  String? get cameraDeviceId;
  String? get audioOutputDeviceId;

  /// Whether this platform can apply an explicit output-device selection.
  bool get supportsAudioOutputSelection;

  /// Whether the browser can open its native output-device chooser.
  bool get supportsAudioOutputChooser;

  /// The facing of the active camera. While the camera is off, the facing
  /// chosen for when it turns on, or null if none was chosen.
  CameraFacing? get cameraFacing;

  /// Mobile only: whether audio should play through the loudspeaker rather
  /// than the earpiece when no external output is connected.
  bool get isSpeakerOutputPreferred;

  /// Muting keeps the microphone captured and only stops sending audio.
  /// Unmuting always resumes live capture, however the microphone was muted.
  ///
  /// Turning a device on throws [MediaPublishException] when the room can't
  /// take its track, and the capture error otherwise.
  Future<void> setMicrophoneEnabled(bool enabled);

  Future<void> setCameraEnabled(bool enabled);

  /// Sets the active camera facing. While the camera is off, chooses the
  /// facing it turns on with instead.
  Future<void> setCameraFacing(CameraFacing facing);

  /// Flips the active camera. While the camera is off, changes the facing it
  /// turns on with instead.
  Future<void> switchCameraFacing();

  Future<void> selectCamera(MediaDeviceInfo device);
  Future<void> selectAudioOutput(MediaDeviceInfo device);

  /// Opens the browser's native output-device chooser when supported.
  Future<void> requestAudioOutput();

  Future<void> setSpeakerOutputPreferred(bool preferred);

  /// Stops capture and unpublishes the camera and microphone, for leaving or
  /// ending a session. Mutes never stop capture; this is the only call that
  /// does.
  Future<void> release();
}
