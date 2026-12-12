import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:totem_core/features/sessions/widgets/emoji_bar.dart';

/// Primes the web renderer's glyph cache before a session displays reactions.
void warmEmojiGlyphs(TextDirection textDirection) {
  const style = TextStyle(fontSize: 24, textBaseline: TextBaseline.ideographic);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  var dy = 0.0;

  try {
    for (final emoji in EmojiBar.defaultEmojis) {
      final painter = TextPainter(
        text: TextSpan(text: emoji, style: style),
        textDirection: textDirection,
        maxLines: 1,
      );
      try {
        painter.layout();
        painter.paint(canvas, Offset(0, dy));
        dy += painter.height + 2;
      } finally {
        painter.dispose();
      }
    }
  } finally {
    recorder.endRecording().dispose();
  }
}
