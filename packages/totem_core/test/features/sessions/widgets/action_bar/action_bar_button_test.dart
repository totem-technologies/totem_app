import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:checks/checks.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_emoji_button.dart';
import 'package:totem_core/features/sessions/widgets/session_control_breadcrumbs.dart';

void main() {
  setUp(SessionControlBreadcrumbs.reset);
  tearDown(SessionControlBreadcrumbs.reset);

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

  testWidgets('pointer and callback breadcrumbs are distinct', (tester) async {
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    var callbacks = 0;
    await pumpBar(
      tester,
      child: ActionBarButton(
        breadcrumbControl: 'test_control',
        onTrackedPressed: () => callbacks++,
        child: const Icon(Icons.message),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ActionBarButton)),
    );
    check(breadcrumbs).length.equals(1);
    check(breadcrumbs.single.data!['control']).equals('test_control');
    check(breadcrumbs.single.data!['enabled']).equals(true);
    check(callbacks).equals(0);

    await gesture.up();
    await tester.pump();
    check(callbacks).equals(1);
    check(breadcrumbs.map((item) => item.message).toList()).deepEquals([
      'Session control pointer',
      'Session control callback_started',
      'Session control callback_completed',
    ]);
  });

  testWidgets('reaction picker callback is breadcrumbed', (tester) async {
    SessionControlBreadcrumbs.reset();
    addTearDown(SessionControlBreadcrumbs.reset);
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ActionBarEmojiButton(
              breadcrumbControl: 'reaction_picker',
              onEmojiSelected: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Send reaction'));
    await tester.pump();

    check(breadcrumbs.map((item) => item.message).toList()).deepEquals([
      'Session control pointer',
      'Session control callback_started',
      'Session control callback_completed',
    ]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('disabled instrumented actions report disabled pointer only', (
    tester,
  ) async {
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    await pumpBar(
      tester,
      child: const ActionBarButton(
        breadcrumbControl: 'test_control',
        onPressed: null,
        semanticsLabel: 'Disabled action',
        child: Icon(Icons.message),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Disabled action'));
    await tester.pump();
    check(breadcrumbs).length.equals(1);
    check(breadcrumbs.single.data!['control']).equals('test_control');
    check(breadcrumbs.single.data!['enabled']).equals(false);
    check(
      tester
          .getSemantics(find.bySemanticsLabel('Disabled action'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
    ).equals(false);
  });

  testWidgets('semantic activation logs callbacks without pointer breadcrumb', (
    tester,
  ) async {
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    final semantics = tester.ensureSemantics();
    var callbacks = 0;
    await pumpBar(
      tester,
      child: ActionBarButton(
        breadcrumbControl: 'test_control',
        semanticsLabel: 'Activate action',
        onTrackedPressed: () => callbacks++,
        child: const Icon(Icons.message),
      ),
    );
    await tester.pump();
    final action = find.semantics.byLabel('Activate action');
    check(
      action.evaluate().single.getSemanticsData().hasAction(
        SemanticsAction.tap,
      ),
    ).isTrue();
    tester.semantics.tap(action);
    await tester.pump();

    check(callbacks).equals(1);
    check(breadcrumbs.map((item) => item.message).toList()).deepEquals([
      'Session control callback_started',
      'Session control callback_completed',
    ]);
    semantics.dispose();
  });

  test(
    'session cooldown allows recent events and separates enabled states',
    () {
      fakeAsync((clock) {
        final breadcrumbs = <Breadcrumb>[];
        SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
        SessionControlBreadcrumbs.beginSession();

        SessionControlBreadcrumbs.pointer('camera', enabled: true);
        SessionControlBreadcrumbs.pointer('camera', enabled: true);
        SessionControlBreadcrumbs.pointer('camera', enabled: false);
        check(breadcrumbs).length.equals(2);
        check(
          breadcrumbs.map((item) => item.data!['enabled']).toList(),
        ).deepEquals([true, false]);

        clock.elapse(const Duration(seconds: 10));
        SessionControlBreadcrumbs.pointer('camera', enabled: true);
        check(breadcrumbs).length.equals(3);

        SessionControlBreadcrumbs.endSession();
        SessionControlBreadcrumbs.beginSession();
        SessionControlBreadcrumbs.pointer('camera', enabled: false);
        check(breadcrumbs).length.equals(4);
        SessionControlBreadcrumbs.endSession();
      });
    },
  );

  test('synchronous callback failure stays synchronous', () {
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    var threwSynchronously = false;
    try {
      SessionControlBreadcrumbs.run<void>('test_control', () {
        throw const FormatException('failure');
      });
    } on FormatException {
      threwSynchronously = true;
    }

    check(threwSynchronously).isTrue();
    check(breadcrumbs.last.message).equals('Session control callback_failed');
  });

  test('async callback failure is breadcrumbed and still propagates', () async {
    final breadcrumbs = <Breadcrumb>[];
    SessionControlBreadcrumbs.breadcrumbSink = breadcrumbs.add;
    var propagated = false;
    try {
      await SessionControlBreadcrumbs.run<void>(
        'test_control',
        () async => throw const FormatException('failure'),
      );
    } on FormatException {
      propagated = true;
    }

    check(propagated).isTrue();
    check(breadcrumbs.map((item) => item.message).toList()).deepEquals([
      'Session control callback_started',
      'Session control callback_failed',
    ]);
    check(
      breadcrumbs.last.data!['error_type'] as String,
    ).equals('FormatException');
  });

  testWidgets('only enabled accessible actions respond to taps', (
    tester,
  ) async {
    var taps = 0;
    await pumpBar(
      tester,
      child: ActionBar(
        children: [
          ActionBarButton(
            breadcrumbControl: 'test_control',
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

  for (final scenario in [
    (name: 'phone', size: const Size(390, 844), constrained: false, row: false),
    (
      name: 'unbounded row',
      size: const Size(390, 844),
      constrained: false,
      row: true,
    ),
    (
      name: 'constrained phone',
      size: const Size(390, 844),
      constrained: true,
      row: false,
    ),
    (
      name: 'wide tablet',
      size: const Size(1200, 900),
      constrained: false,
      row: false,
    ),
  ]) {
    testWidgets('all actions fit and remain reachable in ${scenario.name}', (
      tester,
    ) async {
      final activated = <int>[];
      Widget bar = ActionBar(
        children: [
          for (var i = 0; i < 5; i++)
            ActionBarButton(
              semanticsLabel: 'Action $i',
              onPressed: () => activated.add(i),
              child: Text('$i'),
            ),
        ],
      );
      if (scenario.constrained) {
        bar = SizedBox(width: 250, child: bar);
      } else if (scenario.row) {
        bar = Row(
          children: [
            const Expanded(child: Text('Next up')),
            bar,
            const Spacer(),
          ],
        );
      }
      await pumpBar(tester, size: scenario.size, child: bar);
      Rect? previous;
      for (var i = 0; i < 5; i++) {
        final action = find.bySemanticsLabel('Action $i');
        final rect = tester.getRect(action);
        check(rect.left).isGreaterOrEqual(0);
        check(rect.right).isLessOrEqual(scenario.size.width);
        check(rect.top).isGreaterOrEqual(0);
        check(rect.bottom).isLessOrEqual(scenario.size.height);
        if (previous != null) check(previous.overlaps(rect)).isFalse();
        previous = rect;
        await tester.tap(action);
      }
      await tester.pump();
      check(activated).deepEquals([0, 1, 2, 3, 4]);
      check(tester.takeException()).isNull();
    });
  }

  testWidgets('shortcut help is discoverable only on desktop web', (
    tester,
  ) async {
    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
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
      ).length.equals(kIsWeb && platform == TargetPlatform.windows ? 1 : 0);
      await pointer.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}
