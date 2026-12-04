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

  for (final accepted in [true, false]) {
    test(
      'cleanup waits for publication; adapter accepts tracks: $accepted',
      () async {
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
        publication.complete(accepted);
        check(await publishing).equals(accepted);
        await cleanup;
        await receipt.dispose();
        await owner.disposeAll();
        if (accepted) {
          verifyNever(camera.stop);
          verifyNever(camera.dispose);
        } else {
          verify(camera.stop).called(1);
          verify(camera.dispose).called(1);
        }
        verify(microphone.stop).called(1);
        verify(microphone.dispose).called(1);
        check(detached).isTrue();
        // Repeated commands cannot reclaim either accepted or disposed tracks.
        await owner.retain(media).dispose();
        verifyNoMoreInteractions(camera);
        verifyNoMoreInteractions(microphone);
      },
    );
  }

  test('disposeAll allows retry tracks retained during cleanup', () async {
    final owner = JoinMediaOwner();
    final previousTrack = MockLocalVideoTrack();
    owner.retain(SessionJoinMedia(cameraTrack: previousTrack));
    final stopping = Completer<bool>();
    when(previousTrack.stop).thenAnswer((_) => stopping.future);

    final cleanup = owner.disposeAll();
    await pumpEventQueue();
    check(identical(cleanup, owner.disposeAll())).isTrue();

    final retryTrack = MockLocalVideoTrack();
    final retryReceipt = owner.retain(
      SessionJoinMedia(cameraTrack: retryTrack),
    );
    stopping.complete(true);
    await cleanup;

    verify(previousTrack.stop).called(1);
    verify(previousTrack.dispose).called(1);
    verifyNever(retryTrack.stop);
    verifyNever(retryTrack.dispose);
    check(await owner.publish(retryTrack, () async => true)).isTrue();
    await retryReceipt.dispose();
    await owner.disposeAll();
    verifyNever(retryTrack.stop);
    verifyNever(retryTrack.dispose);
  });

  test('disposal still runs when explicit stop fails', () async {
    final owner = JoinMediaOwner();
    final track = MockLocalVideoTrack();
    final receipt = owner.retain(SessionJoinMedia(cameraTrack: track));
    var stopFailed = false;
    when(track.stop).thenAnswer((_) async {
      stopFailed = true;
      throw StateError('stop failed');
    });
    when(track.dispose).thenAnswer((_) async {
      check(stopFailed).isTrue();
      return true;
    });

    await receipt.dispose();

    verify(track.stop).called(1);
    verify(track.dispose).called(1);
  });

  test(
    'track release waits for publication and blocks later publishes',
    () async {
      final owner = JoinMediaOwner();
      final track = MockLocalVideoTrack();
      final receipt = owner.retain(SessionJoinMedia(cameraTrack: track));
      final publication = Completer<bool>();
      final publishing = owner.publish(track, () => publication.future);
      var released = false;
      final release = receipt.dispose().then((_) => released = true);

      await Future<void>.value();
      check(released).isFalse();
      var laterActionCalled = false;
      check(
        await owner.publish(track, () async {
          laterActionCalled = true;
          return true;
        }),
      ).isFalse();
      check(laterActionCalled).isFalse();

      publication.complete(false);
      check(await publishing).isFalse();
      await release;
      check(released).isTrue();
      verify(track.stop).called(1);
      verify(track.dispose).called(1);
    },
  );

  test(
    'publication exception preserves preview-detach and exactly-once release',
    () async {
      final owner = JoinMediaOwner();
      final track = MockLocalVideoTrack();
      var detached = false;
      final receipt = owner.retain(
        SessionJoinMedia(
          cameraTrack: track,
          onBeforeDispose: () => detached = true,
        ),
      );
      when(track.stop).thenAnswer((_) async {
        check(detached).isTrue();
        return true;
      });
      await check(
        owner.publish(
          track,
          () async => throw StateError('publication failed'),
        ),
      ).throws<StateError>();
      await Future.wait([receipt.dispose(), owner.disposeAll()]);
      verify(track.stop).called(1);
      verify(track.dispose).called(1);
      check(detached).isTrue();
    },
  );
}
