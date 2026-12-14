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
  int get microphoneIntentRevision => 0;

  @override
  Stream<MediaKind> get deviceNeedsAttention =>
      controlState.deviceNeedsAttention;

  @override
  Stream<(MediaKind, TurnOnBlocker)> get turnOnBlocked =>
      controlState.turnOnBlocked;

  @override
  MediaControl control(MediaKind kind) => _controlFor(this, kind);
}

class FakeSessionDeviceController implements SessionDeviceController {
  @override
  int get microphoneIntentRevision => 0;
  final controlState = SessionDeviceControllerMockState();

  @override
  Future<void> disableMicrophone() async {
    controlState.disableMicrophoneCalled = true;
  }

  @override
  bool get isMicrophoneEnabled => controlState.microphoneOn;

  @override
  void flagNeedsAttention(MediaKind kind) => controlState.flagged.add(kind);

  @override
  String get selectedCameraDeviceId => 'camera-1';

  @override
  bool get isCameraEnabled => controlState.cameraEnabled;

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
  Stream<MediaKind> get deviceNeedsAttention => const Stream.empty();

  @override
  Stream<(MediaKind, TurnOnBlocker)> get turnOnBlocked => const Stream.empty();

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
