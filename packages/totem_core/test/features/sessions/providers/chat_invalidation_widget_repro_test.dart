import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Source extends ChangeNotifier {
  int value = 0;

  void update() {
    value++;
    notifyListeners();
  }
}

class _Target extends Notifier<int> {
  @override
  int build() => 0;

  // ignore: use_setters_to_change_properties
  void set(int value) => state = value;
}

final _sourceProvider = Provider<_Source>((ref) {
  final source = _Source();
  ref.onDispose(source.dispose);
  return source;
});
final _targetProvider = NotifierProvider<_Target, int>(_Target.new);
final _projectionProvider = Provider<int>((ref) {
  final source = ref.watch(_sourceProvider)..addListener(ref.invalidateSelf);
  ref.onDispose(() => source.removeListener(ref.invalidateSelf));
  return source.value;
});
final _derivedProvider = Provider<int>(
  (ref) => ref.watch(_projectionProvider) + ref.watch(_targetProvider),
);

class _ChatInvalidationHarness extends ConsumerStatefulWidget {
  const _ChatInvalidationHarness({
    super.key,
    required this.mutateFromProviderListener,
    required this.updateDuringBuild,
    this.mutateProviderDuringBuild = false,
  });

  final bool mutateFromProviderListener;
  final bool updateDuringBuild;
  final bool mutateProviderDuringBuild;

  @override
  ConsumerState<_ChatInvalidationHarness> createState() =>
      _ChatInvalidationHarnessState();
}

class _ChatInvalidationHarnessState
    extends ConsumerState<_ChatInvalidationHarness> {
  void updateSource() => ref.read(_sourceProvider).update();

  @override
  Widget build(BuildContext context) {
    if (widget.mutateFromProviderListener) {
      ref.listen(_projectionProvider, (_, value) {
        ref.read(_targetProvider.notifier).set(value);
      });
    }

    final value = ref.watch(_derivedProvider);
    if (widget.mutateProviderDuringBuild) {
      ref.read(_targetProvider.notifier).set(1);
    }
    if (widget.updateDuringBuild) updateSource();
    return Text('$value');
  }
}

void main() {
  testWidgets(
    'chat-shaped invalidation is safe when source updates externally',
    (tester) async {
      final key = GlobalKey<_ChatInvalidationHarnessState>();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: _ChatInvalidationHarness(
              key: key,
              mutateFromProviderListener: false,
              updateDuringBuild: false,
            ),
          ),
        ),
      );

      key.currentState!.updateSource();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('external invalidation with provider-listener mutation is safe', (
    tester,
  ) async {
    final key = GlobalKey<_ChatInvalidationHarnessState>();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: _ChatInvalidationHarness(
            key: key,
            mutateFromProviderListener: true,
            updateDuringBuild: false,
          ),
        ),
      ),
    );

    key.currentState!.updateSource();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'build-time invalidation plus provider-listener mutation throws',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: _ChatInvalidationHarness(
              mutateFromProviderListener: true,
              updateDuringBuild: true,
            ),
          ),
        ),
      );

      final error = tester.takeException();
      expect(error, isA<FlutterError>());
      expect(error.toString(), contains('setState() or markNeedsBuild'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'direct provider mutation during build matches reported FlutterError',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: _ChatInvalidationHarness(
              mutateFromProviderListener: false,
              updateDuringBuild: false,
              mutateProviderDuringBuild: true,
            ),
          ),
        ),
      );

      final error = tester.takeException();
      expect(error, isA<FlutterError>());
      expect(error.toString(), contains('Tried to modify a provider'));
      expect(error.toString(), contains('while the widget tree was building'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
