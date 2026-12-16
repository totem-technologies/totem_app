import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

void main() {
  testWidgets('resolves viewport kinds across sizes and orientations', (
    tester,
  ) async {
    const cases = <(Size, ViewportKind)>[
      (Size(400, 800), ViewportKind.smallPortrait),
      (Size(800, 400), ViewportKind.smallLandscape),
      (Size(800, 1024), ViewportKind.mediumSmall),
      (Size(1024, 800), ViewportKind.mediumSmall),
      (Size(1024, 1366), ViewportKind.mediumPlus),
      (Size(1366, 1024), ViewportKind.mediumPlus),
    ];

    for (final (size, expected) in cases) {
      ViewportKind? resolvedKind;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      check(resolvedKind).equals(expected);
    }
  });
}
