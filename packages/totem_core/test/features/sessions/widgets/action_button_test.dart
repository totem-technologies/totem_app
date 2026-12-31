import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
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

    autoSizeTest('ignores taps while disabled', (tester) async {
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
      await tester.tap(find.byType(InkWell));
      await tester.pump();
      check(calls).equals(0);
    });
  });
}
