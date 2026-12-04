import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/media/livekit_local_media.dart';

import '../../../../setup.dart';
import '../../../permissions/fake_media_permission_adapter.dart';
import '../../livekit_mocks.dart';
import '../core/session_controller_mock.dart';

class _SessionWithLiveKitMedia extends FakeSessionController {
  _SessionWithLiveKitMedia(this.media);

  final LiveKitLocalMedia media;

  @override
  LiveKitLocalMedia get localMedia => media;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupAppConfig);

  test(
    'queued device disable disconnects after reconnect invalidates media work',
    () async {
      final participant = MockLocalParticipant();
      final room = FakeRoom(participant);
      final media = LiveKitLocalMedia(
        cameraCaptureOptions: SessionController.defaultCameraCaptureOptions,
      )..attach(room);
      final session = _SessionWithLiveKitMedia(media);
      final container = ProviderContainer(
        overrides: grantedMediaPermissionOverrides(),
      );
      addTearDown(() async {
        container.dispose();
        media.attach(null);
      });

      final started = Completer<void>();
      final finishEarlierOperation = Completer<void>();
      when(
        () => participant.setMicrophoneEnabled(
          any(),
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).thenAnswer((_) async {
        started.complete();
        await finishEarlierOperation.future;
        return null;
      });

      final devices = container.read(
        sessionDeviceControllerProvider(session).notifier,
      );
      final earlierMediaOperation = media.setMicrophoneEnabled(true);
      await started.future;
      final disabling = devices.disableMicrophone();

      session.mockState = SessionRoomState(
        connection: session.state.connection.copyWith(isReconnecting: true),
        participants: session.state.participants,
        turn: session.state.turn,
      );
      media.pauseForReconnect(room);
      finishEarlierOperation.complete();

      await earlierMediaOperation;
      await disabling;

      check(session.disconnectFromRoomCalled).isTrue();
      verify(
        () => participant.setMicrophoneEnabled(
          true,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      ).called(1);
      verifyNever(
        () => participant.setMicrophoneEnabled(
          false,
          audioCaptureOptions: any(named: 'audioCaptureOptions'),
        ),
      );
    },
  );
}
