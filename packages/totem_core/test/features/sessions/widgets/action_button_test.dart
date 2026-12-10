import 'dart:async';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/widgets/action_button.dart';

void main() {
  void autoSizeTest(String description, AsyncValueSetter<WidgetTester> body) {
    testWidgets(
      description,
      body,
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );
  }

  Future<void> pumpTestWidget(
    WidgetTester tester, {
    required Widget child,
    double width = 320,
    TextScaler? textScaler,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: Scaffold(
              body: Center(
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('ActionButton', () {
    autoSizeTest('invokes callback and shows loading while pending', (
      tester,
    ) async {
      var calls = 0;
      final completer = Completer<bool>();

      await pumpTestWidget(
        tester,
        child: ActionButton(
          text: 'Continue',
          onActionCompleted: () {
            calls++;
            return completer.future;
          },
        ),
      );

      await tester.tap(find.byType(InkWell));
      await tester.pump();

      check(calls).equals(1);
      check(
        tester.widgetList(find.byType(CircularProgressIndicator)),
      ).length.equals(1);

      completer.complete(false);
      await tester.pump();
      await tester.pump();

      check(tester.widgetList(find.text('Continue'))).length.equals(1);
      check(
        tester.widgetList(find.byType(CircularProgressIndicator)),
      ).length.equals(0);
    });

    autoSizeTest('keeps loading on successful completion when configured', (
      tester,
    ) async {
      await pumpTestWidget(
        tester,
        child: ActionButton(
          text: 'Start',
          keepLoadingOnSuccess: true,
          onActionCompleted: () async => true,
        ),
      );

      await tester.tap(find.byType(InkWell));
      await tester.pump();
      await tester.pump();

      check(
        tester.widgetList(find.byType(CircularProgressIndicator)),
      ).length.equals(1);
      check(tester.widgetList(find.text('Start'))).length.equals(0);
    });

    autoSizeTest('respects external loading state and blocks presses', (
      tester,
    ) async {
      var calls = 0;

      await pumpTestWidget(
        tester,
        child: ActionButton(
          text: 'Receive',
          isLoading: true,
          onActionCompleted: () async {
            calls++;
            return true;
          },
        ),
      );

      await tester.tap(find.byType(InkWell));
      await tester.pump();

      check(calls).equals(0);
      check(
        tester.widgetList(find.byType(CircularProgressIndicator)),
      ).length.equals(1);
    });
  });

  autoSizeTest('uses the hero label unless a label style is given', (
    tester,
  ) async {
    await pumpTestWidget(
      tester,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ActionButton(text: 'Default', onActionCompleted: () async => true),
          ActionButton(
            text: 'Docked',
            labelStyle: const TextStyle(fontSize: 14),
            onActionCompleted: () async => true,
          ),
        ],
      ),
    );

    TextStyle? labelOf(String text) => tester
        .widget<AutoSizeText>(find.widgetWithText(AutoSizeText, text))
        .style;

    check(labelOf('Default'))
      ..has((style) => style?.fontSize, 'fontSize').equals(21)
      ..has((style) => style?.fontWeight, 'fontWeight').equals(FontWeight.w600)
      ..has(
        (style) => style?.fontFamily,
        'fontFamily',
      ).equals(AppTheme.fontFamilySans);
    check(
      labelOf('Docked'),
    ).has((style) => style?.fontSize, 'fontSize').equals(14);
  });

  autoSizeTest('dims and ignores taps while disabled', (tester) async {
    var calls = 0;
    await pumpTestWidget(
      tester,
      child: ActionButton(
        text: 'Join',
        enabled: false,
        onActionCompleted: () async {
          calls++;
          return true;
        },
      ),
    );

    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(ActionButton),
        matching: find.byType(Opacity),
      ),
    );
    check(opacity.opacity).equals(0.5);
    await tester.tap(find.byType(InkWell));
    await tester.pump();
    check(calls).equals(0);
  });

  autoSizeTest('keeps Join usable with large text on every platform', (
    tester,
  ) async {
    try {
      for (final platform in [
        TargetPlatform.iOS,
        TargetPlatform.android,
        TargetPlatform.macOS,
      ]) {
        var calls = 0;
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pumpTestWidget(
          tester,
          textScaler: const TextScaler.linear(2),
          child: ActionButton(
            text: 'Join',
            onActionCompleted: () async {
              calls++;
              return true;
            },
          ),
        );

        check(tester.widgetList(find.text('Join'))).length.equals(1);
        await tester.tap(find.byType(InkWell));
        await tester.pump();
        check(calls).equals(1);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
