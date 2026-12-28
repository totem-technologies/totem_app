import 'package:checks/checks.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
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
  testWidgets('lays out a content-width bubble with trailing timestamp', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: MessageBubble(
              text: 'Hello',
              timestamp: '10:25 AM',
              isOwn: true,
            ),
          ),
        ),
      ),
    );

    final bubble = find.ancestor(
      of: find.text('Hello'),
      matching: find.byType(DecoratedBox),
    );

    check(tester.widgetList(find.byType(IntrinsicWidth))).length.equals(1);
    check(tester.getSize(find.byType(MessageBubble)).width).equals(400);
    check(tester.getSize(bubble).width).isLessThan(336);
    check(
      tester.getTopRight(find.text('10:25 AM')).dx,
    ).isCloseTo(tester.getTopRight(bubble).dx - 14, 0.1);
  });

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

      final message = tester.widget<RichText>(find.byType(RichText).first);
      final spans = _textSpans(message.text).toList();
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

      final editable = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      for (final link in [
        'https://example.com/path?q=one',
        'hello@example.com',
        '+1 (415) 555-2671',
      ]) {
        final offset = text.indexOf(link) + 2;
        final point = editable
            .getBoxesForSelection(
              TextSelection(baseOffset: offset, extentOffset: offset + 1),
            )
            .single
            .toRect()
            .center;
        await tester.tapAt(editable.localToGlobal(point));
        await tester.pump();
      }
      check(launcher.launches).deepEquals([
        'https://example.com/path?q=one',
        'mailto:hello@example.com',
        'tel:+14155552671',
      ]);
    },
  );

  for (final scenario in [
    (text: '(https://example.com)', url: 'https://example.com'),
    (text: '[https://example.com]', url: 'https://example.com'),
    (text: '"https://example.com"', url: 'https://example.com'),
    (text: "'https://example.com'", url: 'https://example.com'),
    (
      text: 'https://example.com/wiki/Foo_(bar)',
      url: 'https://example.com/wiki/Foo_(bar)',
    ),
    (
      text: '(https://example.com/wiki/Foo_(bar)),!',
      url: 'https://example.com/wiki/Foo_(bar)',
    ),
  ]) {
    testWidgets('opens the intended URL in ${scenario.text}', (tester) async {
      final originalLauncher = UrlLauncherPlatform.instance;
      final launcher = _FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              text: scenario.text,
              timestamp: '10:25 AM',
              isOwn: false,
            ),
          ),
        ),
      );
      final message = tester.widget<RichText>(find.byType(RichText).first);
      check(
        _textSpans(message.text).map((span) => span.text ?? '').join(),
      ).equals(scenario.text);
      final editable = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      final offset = scenario.text.indexOf('https://') + 3;
      final point = editable
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: offset + 1),
          )
          .single
          .toRect()
          .center;
      await tester.tapAt(editable.localToGlobal(point));
      await tester.pump();
      check(launcher.launches).deepEquals([scenario.url]);
    });
  }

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
    final editable = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);

    Future<void> hoverAt(int offset) async {
      final point = editable
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: offset + 1),
          )
          .single
          .toRect()
          .center;
      await mouse.moveTo(editable.localToGlobal(point));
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

  testWidgets('renders only the edited suffix in italic', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            text: 'Updated message',
            edited: true,
            timestamp: '10:25 AM',
            isOwn: false,
          ),
        ),
      ),
    );

    final rendered = tester.widget<RichText>(find.byType(RichText).first);
    check(rendered.text.toPlainText()).equals('Updated message\uFFFC');
    check(find.text(' (edited)').evaluate()).length.equals(1);
    check(find.byType(SelectionArea).evaluate()).length.equals(1);
    final editedText = tester.widget<Text>(find.text(' (edited)'));
    check(editedText.style?.fontStyle).equals(FontStyle.italic);
    check(find.byType(SelectionContainer).evaluate().length).isGreaterThan(0);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            text: 'Message deleted',
            deleted: true,
            timestamp: '10:25 AM',
            isOwn: true,
          ),
        ),
      ),
    );
    check(find.text('Message deleted').evaluate()).length.equals(1);
    final deletedText = tester.widget<Text>(find.text('Message deleted'));
    check(deletedText.style?.fontStyle).equals(FontStyle.italic);
    check(deletedText.style?.color).equals(AppTheme.textMuted);
    check(find.byType(SelectionArea).evaluate()).length.equals(1);
  });

  testWidgets('action visibility follows hover, focus, and long press', (
    tester,
  ) async {
    var actionOpen = false;
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => MessageBubble(
              text: 'Message',
              timestamp: '10:25 AM',
              isOwn: true,
              actionOpen: actionOpen,
              action: IconButton(
                focusNode: focusNode,
                tooltip: 'Message actions',
                onPressed: () {},
                icon: const Icon(Icons.more_vert),
              ),
              onLongPress: () => setState(() => actionOpen = true),
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    AnimatedOpacity opacity() => tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byTooltip('Message actions'),
        matching: find.byType(AnimatedOpacity),
      ),
    );

    check(opacity().opacity).equals(0.0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Message')));
    await tester.pump();
    check(opacity().opacity).equals(1.0);
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    check(opacity().opacity).equals(0.0);

    focusNode.requestFocus();
    await tester.pump();
    check(opacity().opacity).equals(1.0);
    focusNode.unfocus();
    await tester.pump();
    check(opacity().opacity).equals(0.0);

    await tester.longPress(find.text('Message'));
    await tester.pump();
    check(opacity().opacity).equals(1.0);
  });

  testWidgets('secondary click preserves selected text for its context menu', (
    tester,
  ) async {
    var actionsOpened = 0;
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            text: 'Selectable message',
            edited: true,
            timestamp: '10:25 AM',
            isOwn: true,

            onSecondaryTap: () => actionsOpened++,
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    await tester.longPress(find.byType(RichText).first);
    await tester.pumpAndSettle();
    final selectAll = find.text('Select all');
    check(selectAll.evaluate()).length.equals(1);
    await tester.tap(selectAll);
    await tester.pumpAndSettle();
    final copy = find.text('Copy');
    check(copy.evaluate()).length.equals(1);
    final rightClick = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    addTearDown(rightClick.removePointer);
    await rightClick.down(tester.getCenter(find.byType(RichText).first));
    await rightClick.up();
    await tester.pump();
    check(actionsOpened).equals(0);

    await tester.tap(copy);
    await tester.pump();
    check(copied).deepEquals(['Selectable message']);

    copied.clear();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            text: 'Message deleted',
            deleted: true,
            timestamp: 'now',
            isOwn: false,
          ),
        ),
      ),
    );
    check(find.text('Message deleted').evaluate()).length.equals(1);
    final deletedText = tester.widget<Text>(find.text('Message deleted'));
    check(deletedText.style?.fontStyle).equals(FontStyle.italic);
    await tester.longPress(find.text('Message deleted'));
    await tester.pumpAndSettle();
    check(find.text('Copy').evaluate()).isEmpty();
    check(copied).isEmpty();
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

    final messageText = tester.widget<RichText>(find.byType(RichText).first);
    final actionableSpans = _textSpans(
      messageText.text,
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
    for (final span in actionableSpans) {
      check(span.style?.decoration).equals(TextDecoration.underline);
    }
  });
}
