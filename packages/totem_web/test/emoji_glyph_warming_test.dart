import 'package:checks/checks.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_web/core/rendering/emoji_glyph_warming.dart';

void main() {
  testWidgets('warms emoji glyphs repeatedly without leaking resources', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox.shrink(),
      ),
    );

    for (var i = 0; i < 3; i++) {
      warmEmojiGlyphs(TextDirection.ltr);
    }

    check(tester.takeException()).isNull();
  });
}
