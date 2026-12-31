import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_benchmark/benchmark_config.dart';
import 'package:totem_benchmark/benchmark_room.dart';
import 'package:totem_benchmark/synthetic_speech.dart';
import 'package:totem_core/features/sessions/widgets/level_bars.dart';
import 'package:totem_core/features/sessions/widgets/participant_tile_surface.dart';

void main() {
  test('configuration defaults to six participants', () {
    check(BenchmarkConfig.fromQuery({}).participants).equals(6);
  });

  test('configuration rejects zero participants', () {
    check(
      () => BenchmarkConfig.fromQuery({'participants': '0'}),
    ).throws<Exception>();
  });

  test('configuration rejects more than twelve participants', () {
    check(
      () => BenchmarkConfig.fromQuery({'participants': '13'}),
    ).throws<Exception>();
  });

  test('configuration rejects an invalid notice value', () {
    check(
      () => BenchmarkConfig.fromQuery({'notice': 'yes'}),
    ).throws<Exception>();
  });

  test('configuration rejects an invalid overlays value', () {
    check(
      () => BenchmarkConfig.fromQuery({'overlays': 'yes'}),
    ).throws<Exception>();
  });

  test('configuration rejects an invalid clip value', () {
    check(
      () => BenchmarkConfig.fromQuery({'clip': 'typo'}),
    ).throws<Exception>();
  });

  test('configuration rejects an invalid video value', () {
    check(
      () => BenchmarkConfig.fromQuery({'video': 'typo'}),
    ).throws<Exception>();
  });

  test('configuration rejects unknown query parameters', () {
    check(
      () => BenchmarkConfig.fromQuery({'unexpected': 'true'}),
    ).throws<Exception>();
  });

  test('rendering controls round-trip through the query configuration', () {
    final config = BenchmarkConfig.fromQuery({
      'clip': 'none',
      'overlays': 'false',
    });
    check(config.clip).equals(TileClip.none);
    check(config.overlays).isFalse();
    check(
      BenchmarkConfig.fromQuery(
        config.toJson().map((key, value) => MapEntry(key, '$value')),
      ).toJson(),
    ).deepEquals(config.toJson());
  });

  testWidgets('joins and leaves preserve the remaining video widgets', (
    tester,
  ) async {
    Future<void> pump(int count) => tester.pumpWidget(
      MaterialApp(
        home: BenchmarkRoom(
          config: BenchmarkConfig(participants: count, notice: false),
          videoBuilder: (id, mode) =>
              ColoredBox(key: ValueKey('video-$id'), color: Colors.black),
        ),
      ),
    );
    await pump(2);
    final video = tester.element(find.byKey(const ValueKey('video-0')));
    await pump(6);
    check(find.byType(ParticipantTileSurface).evaluate()).length.equals(6);
    check(
      tester.element(find.byKey(const ValueKey('video-0'))),
    ).identicalTo(video);
    await pump(2);
    check(find.byType(ParticipantTileSurface).evaluate()).length.equals(2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('waveform animates, freezes and releases its timer', (
    tester,
  ) async {
    Future<void> pump(WaveformMode mode) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: SyntheticWaveform(participant: 0, mode: mode),
          ),
        ),
      ),
    );
    List<double> samples() =>
        tester.widget<LevelBars>(find.byType(LevelBars)).levels.value;
    await pump(WaveformMode.animated);
    final initial = samples();
    await tester.pump(SyntheticSpeech.interval);
    check(samples()).not((it) => it.deepEquals(initial));
    await pump(WaveformMode.frozen);
    check(samples()).deepEquals(SyntheticWaveform.frozenLevels);
    await tester.pump(const Duration(seconds: 1));
    check(samples()).deepEquals(SyntheticWaveform.frozenLevels);
    check(tester.binding.hasScheduledFrame).isFalse();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
