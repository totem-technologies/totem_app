import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_web/core/rendering/emoji_glyph_warming.dart';

void main() {
  testWidgets('disposes text painters when warming emoji glyphs', (_) async {
    for (var i = 0; i < 3; i++) {
      warmEmojiGlyphs(TextDirection.ltr);
    }
  });
}
