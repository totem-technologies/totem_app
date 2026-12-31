import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';

void main() {
  Future<void> pumpBar(
    WidgetTester tester, {
    required Widget child,
    Size size = const Size(390, 844),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    );
  }

  testWidgets('only enabled accessible actions respond to taps', (
    tester,
  ) async {
    var taps = 0;
    await pumpBar(
      tester,
      child: ActionBar(
        children: [
          ActionBarButton(
            semanticsLabel: 'Send message',
            onPressed: () => taps++,
            child: const Icon(Icons.message),
          ),
          const ActionBarButton(
            semanticsLabel: 'Unavailable action',
            onPressed: null,
            child: Icon(Icons.message),
          ),
        ],
      ),
    );
    await tester.tap(find.bySemanticsLabel('Send message'));
    await tester.tap(find.bySemanticsLabel('Unavailable action'));
    await tester.pump();
    check(taps).equals(1);
  });

  testWidgets('disabled actions expose no semantic tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpBar(
      tester,
      child: const ActionBarButton(
        semanticsLabel: 'Unavailable action',
        onPressed: null,
        child: Icon(Icons.message),
      ),
    );

    final action = find.semantics.byLabel('Unavailable action');
    check(
      action.evaluate().single.getSemanticsData().hasAction(
        SemanticsAction.tap,
      ),
    ).isFalse();
    semantics.dispose();
  });

  testWidgets('semantic activation invokes the enabled action', (tester) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    await pumpBar(
      tester,
      child: ActionBarButton(
        semanticsLabel: 'Activate action',
        onPressed: () => taps++,
        child: const Icon(Icons.message),
      ),
    );

    final action = find.semantics.byLabel('Activate action');
    check(
      action.evaluate().single.getSemanticsData().hasAction(
        SemanticsAction.tap,
      ),
    ).isTrue();
    tester.semantics.tap(action);
    await tester.pump();

    check(taps).equals(1);
    semantics.dispose();
  });

  testWidgets('disabling a pressed action cancels it and allows later taps', (
    tester,
  ) async {
    var taps = 0;
    Widget button(bool enabled) => ActionBarButton(
      onPressed: enabled ? () => taps++ : null,
      child: const Icon(Icons.message),
    );

    await pumpBar(tester, child: button(true));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ActionBarButton)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await pumpBar(tester, child: button(false));
    check(tester.takeException()).isNull();
    await gesture.up();
    await tester.pump();
    check(taps).equals(0);
    check(tester.takeException()).isNull();

    await pumpBar(tester, child: button(true));
    await tester.tap(find.byType(ActionBarButton));
    await tester.pump();
    check(taps).equals(1);
    check(tester.takeException()).isNull();
  });

  testWidgets('cancelling a press does not activate the action', (
    tester,
  ) async {
    var taps = 0;
    await pumpBar(
      tester,
      child: ActionBarButton(
        onPressed: () => taps++,
        child: const Icon(Icons.message),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ActionBarButton)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await gesture.cancel();
    await tester.pump();
    check(taps).equals(0);
    await tester.tap(find.byType(ActionBarButton));
    await tester.pump();
    check(taps).equals(1);
    check(tester.takeException()).isNull();
  });

  testWidgets('removing a hovered, pressed action is safe', (tester) async {
    var taps = 0;
    await pumpBar(
      tester,
      child: ActionBarButton(
        onPressed: () => taps++,
        child: const Icon(Icons.message),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final position = tester.getCenter(find.byType(ActionBarButton));
    await mouse.addPointer(location: position);
    await tester.pump();
    await mouse.down(position);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpWidget(const SizedBox.shrink());
    await mouse.up();
    await mouse.removePointer();
    await tester.pump();
    check(taps).equals(0);
    check(tester.takeException()).isNull();
  });

  testWidgets('actions fit and remain reachable on a phone', (tester) async {
    var activated = 0;
    const size = Size(390, 844);
    await pumpBar(
      tester,
      size: size,
      child: ActionBar(
        children: [
          ActionBarButton(
            semanticsLabel: 'Mute microphone',
            onPressed: () => activated++,
            child: const Icon(Icons.mic_off),
          ),
          ActionBarButton(
            semanticsLabel: 'Turn camera off',
            onPressed: () => activated++,
            child: const Icon(Icons.videocam_off),
          ),
          ActionBarButton(
            semanticsLabel: 'Leave session',
            onPressed: () => activated++,
            child: const Icon(Icons.call_end),
          ),
        ],
      ),
    );

    final mute = tester.getRect(find.bySemanticsLabel('Mute microphone'));
    final camera = tester.getRect(find.bySemanticsLabel('Turn camera off'));
    final leave = tester.getRect(find.bySemanticsLabel('Leave session'));
    check(mute.left).isGreaterOrEqual(0);
    check(mute.right).isLessOrEqual(size.width);
    check(mute.top).isGreaterOrEqual(0);
    check(mute.bottom).isLessOrEqual(size.height);
    check(camera.left).isGreaterOrEqual(0);
    check(camera.right).isLessOrEqual(size.width);
    check(camera.top).isGreaterOrEqual(0);
    check(camera.bottom).isLessOrEqual(size.height);
    check(leave.left).isGreaterOrEqual(0);
    check(leave.right).isLessOrEqual(size.width);
    check(leave.top).isGreaterOrEqual(0);
    check(leave.bottom).isLessOrEqual(size.height);
    check(mute.overlaps(camera)).isFalse();
    check(camera.overlaps(leave)).isFalse();

    await tester.tap(find.bySemanticsLabel('Mute microphone'));
    await tester.tap(find.bySemanticsLabel('Turn camera off'));
    await tester.tap(find.bySemanticsLabel('Leave session'));
    await tester.pump();
    check(activated).equals(3);
    check(tester.takeException()).isNull();
  });

  testWidgets('actions fit in a constrained bar beside row content', (
    tester,
  ) async {
    var activated = 0;
    const size = Size(1200, 900);
    await pumpBar(
      tester,
      size: size,
      child: Row(
        children: [
          const Expanded(child: Text('Next up')),
          SizedBox(
            width: 250,
            child: ActionBar(
              children: [
                ActionBarButton(
                  semanticsLabel: 'Mute microphone',
                  onPressed: () => activated++,
                  child: const Icon(Icons.mic_off),
                ),
                ActionBarButton(
                  semanticsLabel: 'Turn camera off',
                  onPressed: () => activated++,
                  child: const Icon(Icons.videocam_off),
                ),
                ActionBarButton(
                  semanticsLabel: 'Leave session',
                  onPressed: () => activated++,
                  child: const Icon(Icons.call_end),
                ),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    );

    final mute = tester.getRect(find.bySemanticsLabel('Mute microphone'));
    final camera = tester.getRect(find.bySemanticsLabel('Turn camera off'));
    final leave = tester.getRect(find.bySemanticsLabel('Leave session'));
    check(mute.overlaps(camera)).isFalse();
    check(camera.overlaps(leave)).isFalse();
    await tester.tap(find.bySemanticsLabel('Leave session'));
    await tester.pump();
    check(activated).equals(1);
    check(tester.takeException()).isNull();
  });

  testWidgets('shortcut help appears on desktop web', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpBar(
      tester,
      child: const ActionBarShortcutTooltip(
        shortcut: ActionBarShortcut.microphone,
        child: SizedBox(width: 48, height: 48, child: Text('Microphone')),
      ),
    );
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(
      location: tester.getCenter(find.text('Microphone')),
    );
    await tester.pump(const Duration(seconds: 1));
    check(
      find.text('Toggle microphone (M)').evaluate(),
    ).length.equals(kIsWeb ? 1 : 0);
    await pointer.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('shortcut help is not shown on Android', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpBar(
      tester,
      child: const ActionBarShortcutTooltip(
        shortcut: ActionBarShortcut.microphone,
        child: SizedBox(width: 48, height: 48, child: Text('Microphone')),
      ),
    );
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(
      location: tester.getCenter(find.text('Microphone')),
    );
    await tester.pump(const Duration(seconds: 1));
    check(find.text('Toggle microphone (M)').evaluate()).isEmpty();
    await pointer.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
