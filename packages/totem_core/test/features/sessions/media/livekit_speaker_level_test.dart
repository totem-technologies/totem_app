import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart'
    hide ConnectionState, logger;
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/features/sessions/media/livekit_audio_visualizer.dart';
import 'package:totem_core/features/sessions/media/livekit_speaker_level.dart';
import 'package:totem_core/features/sessions/widgets/level_bars.dart';
import 'package:totem_core/shared/totem_icons.dart';

import '../livekit_mocks.dart';

class _MockParticipant extends Mock implements RemoteParticipant {}

class _MockRemoteAudioTrack extends Mock implements RemoteAudioTrack {}

void main() {
  late _MockParticipant participant;
  late StreamController<void> changes;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('livekit_client'), (
          call,
        ) async {
          return call.method == 'startVisualizer' ? true : null;
        });
  });

  setUp(() {
    participant = _MockParticipant();
    changes = StreamController<void>.broadcast(sync: true);
    when(() => participant.hasAudio).thenReturn(true);
    when(() => participant.isMuted).thenReturn(false);
    when(() => participant.isSpeaking).thenReturn(false);
  });

  tearDown(() => changes.close());

  Future<void> pump(WidgetTester tester, {Participant? Function()? lookup}) {
    return tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          height: 20,
          child: LiveKitSpeakerLevel(
            participant: lookup ?? () => participant,
            changes: changes.stream,
            color: Colors.white,
            iconSize: 20,
          ),
        ),
      ),
    );
  }

  TotemIcon icon(WidgetTester tester) =>
      tester.widget<TotemIcon>(find.byType(TotemIcon));

  testWidgets('shows the microphone-off icon without a participant', (
    tester,
  ) async {
    await pump(tester, lookup: () => null);

    check(icon(tester).icon).equals(TotemIcons.microphoneOff);
  });

  testWidgets('shows idle dots without a microphone track on iOS', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);

    final bars = tester.widget<LevelBars>(find.byType(LevelBars));
    check(bars.levels.value).deepEquals(const [0, 0, 0, 0, 0]);
    check(find.byType(TotemIcon).evaluate()).isEmpty();
    check(find.byType(SoundWaveformWidget).evaluate()).isEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'uses the microphone track rather than server speaking state on iOS',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final publication = MockRemoteTrackPublication<RemoteTrack>();
      final track = _MockRemoteAudioTrack();
      when(() => publication.muted).thenReturn(false);
      when(() => track.muted).thenReturn(false);
      when(() => publication.track).thenReturn(track);
      when(
        () => participant.getTrackPublicationBySource(TrackSource.microphone),
      ).thenReturn(publication);

      await pump(tester);

      final waveform = tester.widget<SoundWaveformWidget>(
        find.byType(SoundWaveformWidget),
      );
      check(waveform.barCount).equals(5);
      check(find.byType(LevelBars).evaluate()).length.equals(1);
      check(find.byType(TotemIcon).evaluate()).isEmpty();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'uses Android speaking events across track replacement and removal',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final firstPublication = MockRemoteTrackPublication<RemoteTrack>();
      final replacementPublication = MockRemoteTrackPublication<RemoteTrack>();
      final firstTrack = _MockRemoteAudioTrack();
      final replacementTrack = _MockRemoteAudioTrack();
      final replacementParticipant = _MockParticipant();
      final publication = firstPublication;
      Participant? activeParticipant = participant;
      var speaking = false;
      var replacementSpeaking = true;
      when(() => participant.isSpeaking).thenAnswer((_) => speaking);
      when(() => firstPublication.muted).thenReturn(false);
      when(() => replacementPublication.muted).thenReturn(false);
      when(() => firstTrack.muted).thenReturn(false);
      when(() => replacementTrack.muted).thenReturn(false);
      when(() => firstPublication.track).thenReturn(firstTrack);
      when(() => replacementPublication.track).thenReturn(replacementTrack);
      when(
        () => participant.getTrackPublicationBySource(TrackSource.microphone),
      ).thenAnswer((_) => publication);
      when(() => replacementParticipant.hasAudio).thenReturn(true);
      when(() => replacementParticipant.isMuted).thenReturn(false);
      when(
        () => replacementParticipant.isSpeaking,
      ).thenAnswer((_) => replacementSpeaking);
      when(
        () => replacementParticipant.getTrackPublicationBySource(
          TrackSource.microphone,
        ),
      ).thenReturn(replacementPublication);

      await pump(tester, lookup: () => activeParticipant);
      check(
        tester.widget<LevelBars>(find.byType(LevelBars)).levels.value,
      ).deepEquals(const [0, 0, 0, 0, 0]);
      check(find.byType(SoundWaveformWidget).evaluate()).isEmpty();

      speaking = true;
      changes.add(null);
      await tester.pump();
      check(
        tester.widget<LevelBars>(find.byType(LevelBars)).levels.value,
      ).deepEquals(const [0.5, 0.5, 0.5, 0.5, 0.5]);

      activeParticipant = replacementParticipant;
      changes.add(null);
      await pump(tester, lookup: () => activeParticipant);
      check(find.byType(LevelBars).evaluate()).length.equals(1);
      check(find.byType(SoundWaveformWidget).evaluate()).isEmpty();
      check(
        tester.widget<LevelBars>(find.byType(LevelBars)).levels.value,
      ).deepEquals(const [0.5, 0.5, 0.5, 0.5, 0.5]);

      replacementSpeaking = false;
      changes.add(null);
      await tester.pump();
      check(
        tester.widget<LevelBars>(find.byType(LevelBars)).levels.value,
      ).deepEquals(const [0, 0, 0, 0, 0]);

      activeParticipant = null;
      changes.add(null);
      await tester.pump();
      check(icon(tester).icon).equals(TotemIcons.microphoneOff);
      check(find.byType(LevelBars).evaluate()).isEmpty();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      check(changes.hasListener).isFalse();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('switches to the microphone-off icon when muted', (tester) async {
    await pump(tester);

    when(() => participant.isMuted).thenReturn(true);
    changes.add(null);
    await tester.pump();

    check(icon(tester).icon).equals(TotemIcons.microphoneOff);
  });
}
