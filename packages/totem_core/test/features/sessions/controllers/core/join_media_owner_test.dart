import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/sessions/controllers/core/join_media_owner.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';

import '../../../../setup.dart';
import '../../livekit_mocks.dart';

void main() {
  setupAppConfig();
  silenceLogger();

  test('accepted publication transfers track ownership', () async {
    final owner = JoinMediaOwner();
    final camera = MockLocalVideoTrack();
    final microphone = MockLocalAudioTrack();
    var detached = false;
    final media = SessionJoinMedia(
      cameraTrack: camera,
      microphoneTrack: microphone,
      onBeforeDispose: () => detached = true,
    );
    when(camera.stop).thenAnswer((_) async {
      check(detached).isTrue();
      return true;
    });
    final receipt = owner.retain(media);
    final publication = Completer<bool>();
    final publishing = owner.publish(camera, () => publication.future);
    var cleaned = false;
    final cleanup = owner.disposeAll().then((_) => cleaned = true);
    await Future<void>.value();
    check(cleaned).isFalse();
    verifyNever(camera.stop);
    verifyNever(microphone.stop);
    publication.complete(true);
    check(await publishing).isTrue();
    await cleanup;
    await receipt.dispose();
    await owner.disposeAll();
    verifyNever(camera.stop);
    verifyNever(camera.dispose);
    verify(microphone.stop).called(1);
    verify(microphone.dispose).called(1);
    check(detached).isTrue();
    await owner.retain(media).dispose();
    verifyNoMoreInteractions(camera);
    verifyNoMoreInteractions(microphone);
  });

  test('rejected publication releases after pending cleanup', () async {
    final owner = JoinMediaOwner();
    final track = MockLocalVideoTrack();
    final publication = Completer<bool>();
    final receipt = owner.retain(SessionJoinMedia(cameraTrack: track));
    final publishing = owner.publish(track, () => publication.future);
    var cleaned = false;
    final cleanup = owner.disposeAll().then((_) => cleaned = true);
    await Future<void>.value();
    check(cleaned).isFalse();
    verifyNever(track.stop);
    publication.complete(false);
    check(await publishing).isFalse();
    await cleanup;
    await receipt.dispose();
    verify(track.stop).called(1);
    verify(track.dispose).called(1);
  });
}
