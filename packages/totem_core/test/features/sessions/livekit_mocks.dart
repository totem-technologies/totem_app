// ignore_for_file: prefer_final_fields

import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc;
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:livekit_client/src/core/engine.dart';

import 'package:livekit_client/src/track/video_track_view_registration.dart';
import 'package:mocktail/mocktail.dart';

class MockRoom extends Mock implements Room {}

class FakeRoomEvents implements EventsListener<RoomEvent> {
  final handlers = <Type, List<FutureOr<void> Function(Object?)>>{};

  @override
  CancelListenFunc on<E>(
    FutureOr<void> Function(E event) handler, {
    bool Function(E)? filter,
  }) {
    handlers.putIfAbsent(E, () => []).add((event) {
      final typed = event as E;
      if (filter == null || filter(typed)) return handler(typed);
    });
    return () async {};
  }

  Future<void> trigger<E>(E event) async {
    for (final handler in handlers[E] ?? <FutureOr<void> Function(Object?)>[]) {
      await handler(event);
    }
  }

  @override
  Future<bool> dispose() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockMediaStream extends Mock implements webrtc.MediaStream {
  @override
  String get id => 'mock-stream-id';

  @override
  String get ownerTag => 'mock-owner-tag';
}

/// Stubs the flutter_webrtc platform channels so [VideoTrackRenderer] can
/// initialize inside widget tests without a real platform. Returns a teardown.
VoidCallback stubFlutterWebRtcChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var nextTextureId = 1;
  final textureChannels = <MethodChannel>[];

  const mainChannel = MethodChannel('FlutterWebRTC.Method');
  messenger.setMockMethodCallHandler(mainChannel, (call) async {
    switch (call.method) {
      case 'createVideoRenderer':
        final textureId = nextTextureId++;
        final textureChannel = MethodChannel('FlutterWebRTC/Texture$textureId');
        messenger.setMockMethodCallHandler(textureChannel, (_) async => null);
        textureChannels.add(textureChannel);
        return {'textureId': textureId};
      case 'getSources':
        return {'sources': <dynamic>[]};
      case 'videoRendererSetSrcObject':
      case 'videoRendererDispose':
        return null;
    }
    return null;
  });

  return () {
    messenger.setMockMethodCallHandler(mainChannel, null);
    for (final channel in textureChannels) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  };
}

class MockLocalParticipant extends Mock implements LocalParticipant {
  MockLocalParticipant([
    this.id = 'local-participant',
    this.participantName = 'Local Participant',
  ]) {
    when(unpublishAllTracks).thenAnswer((_) async {});
  }
  final String id;
  String participantName;

  @override
  String get name => participantName;

  @override
  String get identity => id;

  @override
  String get sid => id;

  @override
  List<LocalTrackPublication<LocalAudioTrack>> get audioTrackPublications => [];

  @override
  List<LocalTrackPublication<LocalVideoTrack>> get videoTrackPublications => [];

  @override
  List<LocalTrackPublication<LocalTrack>> getTrackPublications() =>
      localTrackPublications;

  List<LocalTrackPublication<LocalTrack>> localTrackPublications = [];

  /// Unstubbed media flags read as off. The session device controller reads
  /// them through LiveKitLocalMedia whenever the room changes; tests stub them
  /// with `when` to change the answer.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final result = super.noSuchMethod(invocation);
    if (result == null &&
        (invocation.memberName == #isMicrophoneEnabled ||
            invocation.memberName == #isCameraEnabled)) {
      return false;
    }
    return result;
  }
}

class FakeRoom extends Fake implements Room {
  FakeRoom(this.participant);

  final MockLocalParticipant participant;
  final EventsEmitter<RoomEvent> _events = EventsEmitter<RoomEvent>();

  @override
  String? get metadata => null;

  @override
  UnmodifiableMapView<String, RemoteParticipant> get remoteParticipants =>
      UnmodifiableMapView({});

  @override
  EventsListener<RoomEvent> createListener({bool synchronized = false}) =>
      EventsListener<RoomEvent>(_events, synchronized: synchronized);

  @override
  LocalParticipant get localParticipant => participant;

  @override
  RoomOptions get roomOptions => const RoomOptions(
    defaultCameraCaptureOptions: CameraCaptureOptions(deviceId: 'camera-1'),
  );

  bool _speakerOn = false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #engine) return FakeEngine();
    if (invocation.memberName == #roomOptions) return const RoomOptions();
    if (invocation.memberName == #speakerOn) return _speakerOn;
    if (invocation.memberName == #setSpeakerOn) {
      _speakerOn = invocation.positionalArguments[0] as bool;
      return Future<void>.value();
    }
    if (invocation.memberName == #selectedVideoInputDeviceId) return null;
    if (invocation.memberName == #name) return 'Test Room';
    return super.noSuchMethod(invocation);
  }
}

class FakeEngine extends Fake implements Engine {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #roomOptions) return const RoomOptions();
    return super.noSuchMethod(invocation);
  }
}

class MockRemoteParticipant extends Mock implements RemoteParticipant {
  MockRemoteParticipant([
    this.id = 'remote-participant',
    this.name = 'Remote Participant',
  ]);

  final String id;
  @override
  final String name;

  @override
  String get identity => id;

  @override
  String get sid => id;

  @override
  List<RemoteTrackPublication<RemoteVideoTrack>> get videoTrackPublications =>
      [];

  @override
  List<RemoteTrackPublication<RemoteTrack>> getTrackPublications() => [];
}

class MockTrackEvent extends Mock implements TrackEvent {}

class MockMediaStreamTrack extends Mock implements webrtc.MediaStreamTrack {
  MockMediaStreamTrack() {
    when(getSettings).thenReturn({});
  }

  @override
  webrtc.StreamTrackCallback? onEnded;
}

class MockRemoteTrackPublication<T extends RemoteTrack> extends Mock
    implements RemoteTrackPublication<T> {}

class MockRemoteAudioTrack extends Mock implements RemoteAudioTrack {}

class MockLocalAudioTrackPublication extends Mock
    implements LocalTrackPublication<LocalAudioTrack> {}

class MockLocalTrackPublication extends Mock
    implements LocalTrackPublication<LocalVideoTrack> {
  MockLocalTrackPublication({
    bool muted = false,
    bool isActive = true,
    LocalVideoTrack? videoTrack,
  }) {
    when(() => track).thenAnswer(
      (_) =>
          videoTrack ?? MockLocalVideoTrack(muted: muted, isActive: isActive),
    );
  }
}

// Default stubs for the VideoTrack mixin methods the SDK calls during
// VideoTrackRenderer initState/dispose. Returning sane values here keeps
// individual tests from having to repeat these three lines.
dynamic _videoTrackDefaults(Invocation invocation) {
  switch (invocation.memberName) {
    case #registerVideoView:
      return 'mock-view-id';
    case #unregisterVideoView:
      return null;
    case #addViewRegistration:
      return VideoTrackViewRegistration();
    case #removeViewRegistration:
      return null;
    case #source:
      return TrackSource.camera;
    case #currentOptions:
      return const CameraCaptureOptions();
    case #mediaStream:
      return MockMediaStream();
    case #mediaStreamTrack:
      final track = MockMediaStreamTrack();
      when(track.getSettings).thenReturn({});
      return track;
  }
  return null;
}

// Members that legitimately return null from the defaults above; without
// this allowlist they would fall through to mocktail's noSuchMethod and
// throw for being unstubbed.
const _videoTrackVoidMembers = {#unregisterVideoView, #removeViewRegistration};

class MockRemoteVideoTrack extends Mock implements RemoteVideoTrack {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final defaulted = _videoTrackDefaults(invocation);
    if (defaulted != null ||
        _videoTrackVoidMembers.contains(invocation.memberName)) {
      return defaulted;
    }
    return super.noSuchMethod(invocation);
  }

  @override
  EventsListener<TrackEvent> createListener({bool synchronized = false}) {
    return MockTrackEventsListener();
  }
}

class MockLocalVideoTrack extends Mock implements LocalVideoTrack {
  MockLocalVideoTrack({this._muted = false, this._isActive = true}) {
    when(() => muted).thenAnswer((_) => _muted);
    when(() => isActive).thenAnswer((_) => _isActive);
    when(start).thenAnswer((_) async => true);
    when(stop).thenAnswer((_) async => true);
    when(dispose).thenAnswer((_) async => true);
  }

  bool _muted;
  bool _isActive;

  @override
  EventsListener<TrackEvent> createListener({bool synchronized = false}) {
    return MockTrackEventsListener();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final defaulted = _videoTrackDefaults(invocation);
    if (defaulted != null ||
        _videoTrackVoidMembers.contains(invocation.memberName)) {
      return defaulted;
    }
    return super.noSuchMethod(invocation);
  }
}

class MockLocalAudioTrack extends Mock implements LocalAudioTrack {
  MockLocalAudioTrack({this._muted = false, this._isActive = true}) {
    when(() => muted).thenAnswer((_) => _muted);
    when(() => isActive).thenAnswer((_) => _isActive);
    when(enable).thenAnswer((_) async => true);
    when(start).thenAnswer((_) async => true);
    when(stop).thenAnswer((_) async => true);
    when(dispose).thenAnswer((_) async => true);
    when(() => mute(stopOnMute: false)).thenAnswer((_) async {
      _muted = true;
      return true;
    });
    when(() => unmute(stopOnMute: false)).thenAnswer((_) async {
      _muted = false;
      return true;
    });
  }

  bool _muted;
  bool _isActive;
  final _defaultMediaStreamTrack = MockMediaStreamTrack();

  /// Every local track has a media stream track. Tests may stub their own,
  /// and subclasses may override it.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final result = super.noSuchMethod(invocation);
    if (result == null && invocation.memberName == #mediaStreamTrack) {
      return _defaultMediaStreamTrack;
    }
    return result;
  }
}

class MockPreJoinLocalVideoTrack extends MockLocalVideoTrack {
  final mockMediaStreamTrack = MockMediaStreamTrack();

  @override
  webrtc.MediaStreamTrack get mediaStreamTrack => mockMediaStreamTrack;
}

class MockPreJoinLocalAudioTrack extends MockLocalAudioTrack {
  final mockMediaStreamTrack = MockMediaStreamTrack();

  @override
  webrtc.MediaStreamTrack get mediaStreamTrack => mockMediaStreamTrack;
}

class MockTrackEventsListener extends Mock
    implements EventsListener<TrackEvent> {
  @override
  CancelListenFunc on<E>(
    FutureOr<void> Function(E event) listener, {
    bool Function(E)? filter,
  }) {
    return () async {};
  }

  @override
  CancelListenFunc listen(void Function(TrackEvent event) listener) {
    return () async {};
  }

  @override
  Future<bool> dispose() async {
    return true;
  }
}

class CapturingTrackEventsListener extends MockTrackEventsListener {
  final _listeners = <void Function(TrackEvent event)>[];

  @override
  CancelListenFunc listen(void Function(TrackEvent event) listener) {
    _listeners.add(listener);
    return () async => _listeners.remove(listener);
  }

  void emit(TrackEvent event) {
    for (final listener in List.of(_listeners)) {
      listener(event);
    }
  }
}
