import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';

import '../livekit_mocks.dart';

class FakePreJoinPreviewTrackFactory extends PreJoinPreviewTrackFactory {
  FakePreJoinPreviewTrackFactory({this.initializeAudioListener = false});

  final bool initializeAudioListener;
  final videoTracks = <MockPreJoinLocalVideoTrack>[];
  final audioTracks = <MockPreJoinLocalAudioTrack>[];

  @override
  Future<LocalVideoTrack?> createVideoTrack(
    CameraCaptureOptions cameraOptions,
  ) async {
    final track = MockPreJoinLocalVideoTrack();
    videoTracks.add(track);
    return track;
  }

  @override
  Future<LocalAudioTrack?> createAudioTrack() async {
    final track = MockPreJoinLocalAudioTrack();
    audioTracks.add(track);
    if (initializeAudioListener) {
      when(track.createListener).thenReturn(MockTrackEventsListener());
    }
    return track;
  }
}
