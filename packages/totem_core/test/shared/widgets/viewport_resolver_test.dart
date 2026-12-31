import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

void main() {
  group('ViewportResolver', () {
    testWidgets('returns smallPortrait for portrait phones', (tester) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      check(resolvedKind).equals(ViewportKind.smallPortrait);
    });

    testWidgets('returns smallLandscape for landscape phones', (tester) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(800, 400)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      check(resolvedKind).equals(ViewportKind.smallLandscape);
    });

    testWidgets('returns mediumSmall for tablets in portrait', (tester) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(800, 1024)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      check(resolvedKind).equals(ViewportKind.mediumSmall);
    });

    testWidgets('returns mediumSmall for tablets in landscape', (tester) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1024, 800)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      check(resolvedKind).equals(ViewportKind.mediumSmall);
    });

    testWidgets('returns mediumPlus above 900 in portrait', (tester) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1024, 1366)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      check(resolvedKind).equals(ViewportKind.mediumPlus);
    });

    testWidgets('switches to mediumPlus just above the 900 breakpoint', (
      tester,
    ) async {
      ViewportKind? resolvedKind;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(900, 1000)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      check(resolvedKind).equals(ViewportKind.mediumSmall);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(901, 1000)),
            child: ViewportResolver(
              builder: (context, kind) {
                resolvedKind = kind;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      check(resolvedKind).equals(ViewportKind.mediumPlus);
    });
  });
}
