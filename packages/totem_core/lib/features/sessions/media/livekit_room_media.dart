import 'package:livekit_client/livekit_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/media/livekit_audio_visualizer.dart';
import 'package:totem_core/features/sessions/media/livekit_microphone_level.dart';
import 'package:totem_core/features/sessions/media/livekit_participant_video.dart';
import 'package:totem_core/features/sessions/media/livekit_speaker_level.dart';
import 'package:totem_core/features/sessions/media/livekit_support.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/media/room_media.dart';

/// [RoomMedia] backed by the LiveKit Flutter SDK.
///
/// The session controller owns one instance for its lifetime and attaches
/// each new [Room] to it.
class LiveKitRoomMedia implements RoomMedia {
  // The room re-emits participant track, mute, and active-speaker changes.
  late final _media = LiveKitRoomBinding(
    (listener, notify) => listener
      ..on<RoomConnectedEvent>((_) => notify())
      ..on<RoomDisconnectedEvent>((_) => notify())
      ..on<ParticipantConnectedEvent>((_) => notify())
      ..on<ParticipantDisconnectedEvent>((_) => notify())
      ..on<TrackPublishedEvent>((_) => notify())
      ..on<TrackUnpublishedEvent>((_) => notify())
      ..on<TrackSubscribedEvent>((_) => notify())
      ..on<TrackUnsubscribedEvent>((_) => notify())
      ..on<LocalTrackPublishedEvent>((_) => notify())
      ..on<LocalTrackUnpublishedEvent>((_) => notify())
      ..on<TrackMutedEvent>((_) => notify())
      ..on<TrackUnmutedEvent>((_) => notify())
      ..on<ActiveSpeakersChangedEvent>((_) => notify()),
  );

  void attach(Room? room) {
    _media.attach(room);
  }

  /// Detaches only [room], preserving a newer transport's binding.
  void detach(Room room) {
    if (identical(_media.room, room)) _media.attach(null);
  }

  Participant? _participant(String identity) =>
      _media.room?.getParticipantByIdentity(identity);

  @override
  ParticipantMediaState stateOf(String identity) {
    final participant = _participant(identity);
    if (participant == null) return ParticipantMediaState.none;

    final camera = participant.getTrackPublicationBySource(TrackSource.camera);
    // A remote track's isActive only says whether our receiving copy has
    // started, and LiveKit reports a subscription before starting it without
    // a later event. The publication's mute state follows the sender's camera.
    final isCameraOn =
        camera != null &&
        (participant is LocalParticipant
            ? isTrackLive(camera)
            : !(camera.track?.muted ?? camera.muted));
    return ParticipantMediaState(
      hasMicrophone: participant.hasAudio,
      isMicrophoneOn: isMicrophoneOn(participant),
      hasCamera: participant.hasVideo,
      isCameraOn: participant.hasVideo && isCameraOn,
    );
  }

  @override
  Stream<ParticipantMediaState> watch(String identity) {
    return Stream.multi((controller) {
      var last = stateOf(identity);
      controller.add(last);
      final subscription = _media.changes.listen((_) {
        final next = stateOf(identity);
        if (next == last) return;
        last = next;
        controller.add(next);
      });
      controller.onCancel = subscription.cancel;
    });
  }

  @override
  Widget video(ParticipantInfo participant, {bool showStats = false}) {
    return LiveKitParticipantVideo(
      participant: () => _participant(participant.identity),
      changes: _media.changes,
      showStats: showStats,
    );
  }

  @override
  Widget microphoneLevel(
    ParticipantInfo participant, {
    required Color color,
    required double iconSize,
  }) {
    return LiveKitSpeakerLevel(
      participant: () => _participant(participant.identity),
      changes: _media.changes,
      color: color,
      iconSize: iconSize,
    );
  }

  @override
  Widget localMicrophoneLevel({
    required Color color,
    required double iconSize,
    required int barCount,
  }) {
    return LiveKitMicrophoneLevel(
      track: _localMicrophoneTrack,
      changes: _media.changes,
      color: color,
      barCount: barCount,
      iconSize: iconSize,
      microphoneOn: usesNativeAudioVisualizer()
          ? null
          : () {
              final participant = _media.room?.localParticipant;
              return participant != null && isMicrophoneOn(participant);
            },
      speaking: usesNativeAudioVisualizer()
          ? null
          : () => _media.room?.localParticipant?.isSpeaking ?? false,
    );
  }

  AudioTrack? _localMicrophoneTrack() {
    final publication = _media.room?.localParticipant
        ?.getTrackPublicationBySource(TrackSource.microphone);
    if (publication == null || !isTrackLive(publication)) return null;
    final track = publication.track;
    return track is LocalAudioTrack ? track : null;
  }
}
