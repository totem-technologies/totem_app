import 'package:checks/checks.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/widgets/adaptive_call_layout.dart';

void main() {
  testWidgets('keeps representative tiles visible and separated when crowded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 1392,
            height: 520,
            child: AdaptiveCallLayout(
              participants: [
                ColoredBox(key: ValueKey(0), color: Color(0xff000000)),
                ColoredBox(key: ValueKey(1), color: Color(0xff000000)),
                ColoredBox(key: ValueKey(2), color: Color(0xff000000)),
                ColoredBox(key: ValueKey(3), color: Color(0xff000000)),
                ColoredBox(key: ValueKey(4), color: Color(0xff000000)),
                ColoredBox(key: ValueKey(5), color: Color(0xff000000)),
              ],
            ),
          ),
        ),
      ),
    );

    final bounds = tester.getRect(find.byType(AdaptiveCallLayout));
    final tiles = find.byType(ColoredBox);
    final first = tester.getRect(tiles.at(0));
    final middle = tester.getRect(tiles.at(2));
    final last = tester.getRect(tiles.at(5));

    check(tiles.evaluate().length).equals(6);
    check(first.width > 0 && first.height > 0).isTrue();
    check(
      first.left >= bounds.left &&
          first.top >= bounds.top &&
          first.right <= bounds.right &&
          first.bottom <= bounds.bottom,
    ).isTrue();
    check(middle.width > 0 && middle.height > 0).isTrue();
    check(
      middle.left >= bounds.left &&
          middle.top >= bounds.top &&
          middle.right <= bounds.right &&
          middle.bottom <= bounds.bottom,
    ).isTrue();
    check(last.width > 0 && last.height > 0).isTrue();
    check(
      last.left >= bounds.left &&
          last.top >= bounds.top &&
          last.right <= bounds.right &&
          last.bottom <= bounds.bottom,
    ).isTrue();
    check(first.overlaps(middle)).isFalse();
    check(first.overlaps(last)).isFalse();
    check(middle.overlaps(last)).isFalse();
  });
}
