import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/widgets/action_button.dart';
import 'package:totem_core/features/sessions/widgets/transition_card.dart';

void main() {
  void cardTest(
    String description,
    AsyncValueSetter<WidgetTester> body, {
    TestVariant<Object?> variant = const DefaultTestVariant(),
  }) {
    testWidgets(
      description,
      (tester) async {
        try {
          await body(tester);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      },
      variant: variant,
      // AutoSizeText's third-party TextPainter exclusion already existed here.
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );
  }

  Future<void> pumpCard(
    WidgetTester tester,
    Widget card, {
    Size size = const Size(360, 740),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: card)),
      ),
    );
  }

  Future<void> tapAction(WidgetTester tester) async {
    await tester.tap(find.byType(ActionButton));
    await tester.pump();
  }

  const phones = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

  cardTest('touch join button joins exactly once on tap', (tester) async {
    var actions = 0;
    await pumpCard(
      tester,
      JoinTransitionCard(
        onActionPressed: () async {
          actions++;
          return true;
        },
      ),
    );
    await tester.tap(find.text('Join'));
    await tester.pump();
    check(actions).equals(1);
  }, variant: phones);

  cardTest('join button joins on space bar', (tester) async {
    var actions = 0;
    await pumpCard(
      tester,
      JoinTransitionCard(
        onActionPressed: () async {
          actions++;
          return true;
        },
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    check(actions).equals(1);
  }, variant: TargetPlatformVariant.all());

  cardTest('disabled join button is dimmed and ignores taps', (tester) async {
    var actions = 0;
    await pumpCard(
      tester,
      JoinTransitionCard(
        enabled: false,
        onActionPressed: () async {
          actions++;
          return true;
        },
      ),
    );
    final opacities = tester
        .widgetList<Opacity>(
          find.descendant(
            of: find.byType(ActionButton),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity)
        .toList();
    check(opacities).contains(0.5);
    await tester.tap(find.text('Join'));
    await tester.pump();
    check(actions).equals(0);
  }, variant: phones);

  cardTest('pass action runs once on tap', (tester) async {
    var actions = 0;
    await pumpCard(
      tester,
      PassTransitionCard(
        onActionPressed: () async {
          actions++;
          return true;
        },
      ),
    );
    await tapAction(tester);
    check(actions).equals(1);
  }, variant: phones);

  cardTest('desktop receive action runs on tap at a narrow viewport', (
    tester,
  ) async {
    var received = 0;
    await pumpCard(
      tester,
      ReceiveTransitionCard(
        onActionPressed: () async {
          received++;
          return true;
        },
      ),
      size: const Size(500, 800),
    );
    await tester.tap(find.text('Receive'));
    await tester.pump();
    check(received).equals(1);
    check(tester.takeException()).isNull();
  }, variant: desktop);

  cardTest('disabled joining rejects input; waiting offers cancellation', (
    tester,
  ) async {
    var joined = 0;
    var cancelled = 0;
    Future<bool> join() async {
      joined++;
      return true;
    }

    await pumpCard(
      tester,
      JoinTransitionCard(onActionPressed: join, enabled: false),
      size: const Size(1280, 900),
    );
    await tester.tap(find.text('Join'));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    check(joined).equals(0);
    await pumpCard(
      tester,
      JoinTransitionCard(
        onActionPressed: join,
        waiting: true,
        onLeaveWaiting: () => cancelled++,
      ),
      size: const Size(1280, 900),
    );
    await tester.tap(find.text('Leave waiting room'));
    await tester.pump();
    check(cancelled).equals(1);
  }, variant: desktop);

  cardTest('touch instructions do not advertise a hardware keyboard', (
    tester,
  ) async {
    await pumpCard(
      tester,
      PassTransitionCard(onActionPressed: () async => true),
    );
    check(find.textContaining('press space bar').evaluate()).isEmpty();
  }, variant: phones);

  cardTest('waiting for the receiver exposes no turn action', (tester) async {
    await pumpCard(tester, const WaitingReceiveTransitionCard());
    check(
      find
          .bySemanticsLabel(RegExp(r'^(Receive|Pass|Join|Start session)$'))
          .evaluate(),
    ).isEmpty();
    check(tester.takeException()).isNull();
  }, variant: desktop);

  cardTest('edited prompt submits its text', (tester) async {
    String? submitted;
    await pumpCard(
      tester,
      PromptTransitionCard(
        onManagePrompts: () {},
        onActionPressed:
            ({customPrompt, sessionPromptId, clearPrompt = false}) async {
              submitted = customPrompt;
              return true;
            },
      ),
    );
    await tester.enterText(find.byType(TextField), 'My next prompt');
    await tapAction(tester);
    check(submitted).equals('My next prompt');
    check(tester.takeException()).isNull();
  }, variant: phones);
}
