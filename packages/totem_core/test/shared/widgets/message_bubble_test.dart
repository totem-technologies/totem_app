import 'package:checks/checks.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeUrlLauncher extends UrlLauncherPlatform {
  final launches = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launches.add(url);
    return true;
  }
}

Iterable<TextSpan> _textSpans(InlineSpan span) sync* {
  if (span is! TextSpan) return;
  yield span;
  for (final child in span.children ?? const <InlineSpan>[]) {
    yield* _textSpans(child);
  }
}

void main() {
  testWidgets(
    'trailing punctuation remains outside links and taps launch their targets',
    (tester) async {
      final originalLauncher = UrlLauncherPlatform.instance;
      final launcher = _FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

      const text =
          'https://example.com/path?q=one, hello@example.com; +1 (415) 555-2671!';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              text: text,
              timestamp: '10:25 AM',
              isOwn: false,
            ),
          ),
        ),
      );

      final message = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );
      final spans = _textSpans(message.textSpan!).toList();
      check(spans.map((span) => span.text ?? '').join()).equals(text);
      check(
        spans
            .where((span) => span.recognizer is TapGestureRecognizer)
            .map((span) => span.text)
            .toList(),
      ).deepEquals([
        'https://example.com/path?q=one',
        'hello@example.com',
        '+1 (415) 555-2671',
      ]);

      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      Future<void> tapLink(String link) async {
        final offset = text.indexOf(link) + 2;
        final caret = editable.getLocalRectForCaret(
          TextPosition(offset: offset),
        );
        await tester.tapAt(editable.localToGlobal(caret.center));
        await tester.pump();
      }

      await tapLink('https://example.com/path?q=one');
      await tapLink('hello@example.com');
      await tapLink('+1 (415) 555-2671');
      check(launcher.launches).deepEquals([
        'https://example.com/path?q=one',
        'mailto:hello@example.com',
        'tel:+14155552671',
      ]);
    },
  );

  testWidgets('mouse cursor distinguishes links from selectable plain text', (
    tester,
  ) async {
    const text = 'Read https://example.com now';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MessageBubble(text: text, timestamp: '10:25 AM', isOwn: false),
        ),
      ),
    );
    final editable = tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);

    Future<void> hoverAt(int offset) async {
      final caret = editable.getLocalRectForCaret(TextPosition(offset: offset));
      await mouse.moveTo(editable.localToGlobal(caret.center));
      await tester.pump();
    }

    await hoverAt(2);
    check(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
    ).equals(SystemMouseCursors.text);
    await hoverAt(text.indexOf('https://') + 3);
    check(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
    ).equals(SystemMouseCursors.click);
    await hoverAt(text.indexOf('now') + 1);
    check(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
    ).equals(SystemMouseCursors.text);
  });

  testWidgets('highlights URLs, emails, and phone numbers as actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            text:
                'Visit https://example.com, email hello@example.com, or call +1 (415) 555-2671.',
            timestamp: '10:25 AM',
            isOwn: false,
          ),
        ),
      ),
    );

    final messageText = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    final actionableSpans = _textSpans(
      messageText.textSpan!,
    ).where((span) => span.recognizer is TapGestureRecognizer).toList();

    check(
      actionableSpans.map((span) => span.text),
    ).contains('https://example.com');
    check(
      actionableSpans.map((span) => span.text),
    ).contains('hello@example.com');
    check(
      actionableSpans.map((span) => span.text),
    ).contains('+1 (415) 555-2671');
  });
}
