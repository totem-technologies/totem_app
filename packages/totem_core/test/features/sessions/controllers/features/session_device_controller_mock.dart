import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';

class SessionDeviceControllerMockState {
  /// No device stops unless a test supplies a stream.
  Stream<MediaKind> deviceNeedsAttention = const Stream.empty();
  Stream<(MediaKind, TurnOnBlocker)> turnOnBlocked = const Stream.empty();

  bool disableMicrophoneCalled = false;
  bool disableCameraCalled = false;
  bool cameraEnabled = false;
  final turnedOn = <MediaKind>[];
  bool microphoneStarts = true;
  bool microphoneOn = true;
  final flagged = <MediaKind>[];
}

class MockSessionDeviceController extends Mock
    implements SessionDeviceController {
  final controlState = SessionDeviceControllerMockState();
  @override
  StreamSubscription<MediaKind> listenForDeviceNeedsAttention(
    void Function(MediaKind) listener,
  ) => controlState.deviceNeedsAttention.listen(listener);

  @override
  StreamSubscription<(MediaKind, TurnOnBlocker)> listenForTurnOnBlocked(
    void Function((MediaKind, TurnOnBlocker)) listener,
  ) => controlState.turnOnBlocked.listen(listener);

  @override
  MediaControl control(MediaKind kind) => _controlFor(this, kind);
}

class FakeSessionDeviceController implements SessionDeviceController {
  final controlState = SessionDeviceControllerMockState();

  @override
  Future<void> disableMicrophone() async {
    controlState.disableMicrophoneCalled = true;
  }

  @override
  void flagNeedsAttention(MediaKind kind) => controlState.flagged.add(kind);

  @override
  Future<TurnOnOutcome> turnOn(MediaKind kind) async {
    controlState.turnedOn.add(kind);
    switch (kind) {
      case MediaKind.camera:
        controlState.cameraEnabled = true;
      case MediaKind.microphone:
        controlState.microphoneOn = controlState.microphoneStarts;
        if (!controlState.microphoneStarts) {
          return const TurnOnFailed(DeviceFailed(DeviceProblem.failed));
        }
    }
    return const TurnedOn();
  }

  @override
  Future<void> disableCamera() async {
    controlState.disableCameraCalled = true;
    controlState.cameraEnabled = false;
  }

  @override
  StreamSubscription<MediaKind> listenForDeviceNeedsAttention(
    void Function(MediaKind) listener,
  ) => const Stream<MediaKind>.empty().listen(listener);

  @override
  StreamSubscription<(MediaKind, TurnOnBlocker)> listenForTurnOnBlocked(
    void Function((MediaKind, TurnOnBlocker)) listener,
  ) => const Stream<(MediaKind, TurnOnBlocker)>.empty().listen(listener);

  @override
  MediaControl control(MediaKind kind) => _controlFor(this, kind);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A control that turns devices on the way production does, through
/// [SessionDeviceController.turnOn].
MediaControl _controlFor(SessionDeviceController devices, MediaKind kind) =>
    MediaControl(
      kind: kind,
      problem: Provider<DeviceProblem?>((_) => null),
      turnOn: () => devices.turnOn(kind),
    );
