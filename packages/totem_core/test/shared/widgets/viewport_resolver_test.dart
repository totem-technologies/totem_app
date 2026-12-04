import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

void main() {
  test('classifies the 600 and 900 logical-pixel boundaries', () {
    check(
      ViewportResolver.classify(const Size(600, 800), Orientation.portrait),
    ).equals(ViewportKind.smallPortrait);
    check(
      ViewportResolver.classify(const Size(800, 600), Orientation.landscape),
    ).equals(ViewportKind.smallLandscape);
    check(
      ViewportResolver.classify(const Size(601, 800), Orientation.portrait),
    ).equals(ViewportKind.mediumSmall);
    check(
      ViewportResolver.classify(const Size(900, 901), Orientation.portrait),
    ).equals(ViewportKind.mediumSmall);
    check(
      ViewportResolver.classify(const Size(901, 1000), Orientation.portrait),
    ).equals(ViewportKind.mediumPlus);
  });

  testWidgets('updates when the platform view resizes across a breakpoint', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(600, 800);
    addTearDown(tester.view.reset);
    ViewportKind? resolvedKind;

    await tester.pumpWidget(
      MaterialApp(
        home: ViewportResolver(
          builder: (context, kind) {
            resolvedKind = kind;
            return const SizedBox();
          },
        ),
      ),
    );
    check(resolvedKind).equals(ViewportKind.smallPortrait);

    tester.view.physicalSize = const Size(601, 800);
    await tester.pump();
    check(resolvedKind).equals(ViewportKind.mediumSmall);
  });
}
