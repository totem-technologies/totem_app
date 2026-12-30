import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

import '../../setup.dart';

void main() {
  setUp(() {
    setupAppConfig();
    silenceLogger();
  });

  Future<void> pumpDialog(
    WidgetTester tester, {
    required ConfirmationDialog dialog,
  }) async {
    final hostKey = GlobalKey();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(body: SizedBox(key: hostKey)),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      router.dispose();
    });

    showDialog<void>(context: hostKey.currentContext!, builder: (_) => dialog);

    await tester.pumpAndSettle();
  }

  group('ConfirmationDialog', () {
    testWidgets('renders default title, content, and actions', (tester) async {
      await pumpDialog(
        tester,
        dialog: ConfirmationDialog(
          content: 'Delete this item?',
          confirmButtonText: 'Delete',
          onConfirm: () async {},
        ),
      );

      check(tester.widgetList(find.text('Are you sure?'))).length.equals(1);
      check(tester.widgetList(find.text('Delete this item?'))).length.equals(1);
      check(tester.widgetList(find.text('Delete'))).length.equals(1);
      check(tester.widgetList(find.text('Cancel'))).length.equals(1);
    });

    testWidgets('renders confirm and cancel at one size in the app font', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        dialog: ConfirmationDialog(
          content: 'Mute everyone?',
          confirmButtonText: 'Mute',
          onConfirm: () async {},
        ),
      );

      // A button text style without a font family drops the app font.
      TextStyle labelStyle(String text) =>
          DefaultTextStyle.of(tester.element(find.text(text))).style;
      Size buttonSize(String text) => tester.getSize(
        find.ancestor(
          of: find.text(text),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );

      check(labelStyle('Mute').fontFamily).equals(AppTheme.fontFamilySans);
      check(labelStyle('Cancel').fontFamily).equals(AppTheme.fontFamilySans);
      check(labelStyle('Mute').fontSize).equals(labelStyle('Cancel').fontSize);
      check(buttonSize('Mute').height).equals(buttonSize('Cancel').height);
    });

    testWidgets('uses custom title and calls onConfirm once', (tester) async {
      var callCount = 0;

      await pumpDialog(
        tester,
        dialog: ConfirmationDialog(
          title: 'Start session',
          content: 'Ready to begin?',
          confirmButtonText: 'Start',
          onConfirm: () async {
            callCount++;
          },
        ),
      );

      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();

      check(tester.widgetList(find.text('Start session'))).length.equals(1);
      check(callCount).equals(1);
    });

    testWidgets('shows loading while confirm callback is pending', (
      tester,
    ) async {
      final completer = Completer<void>();

      await pumpDialog(
        tester,
        dialog: ConfirmationDialog(
          content: 'Wait for operation',
          confirmButtonText: 'Confirm',
          onConfirm: () => completer.future,
        ),
      );

      await tester.tap(find.text('Confirm'));
      await tester.pump();

      check(
        tester.widgetList(find.byType(TotemLoadingIndicator)),
      ).length.equals(1);

      final cancelButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Cancel'),
      );
      check(cancelButton.onPressed).isNull();

      completer.complete();
      await tester.pumpAndSettle();

      check(
        tester.widgetList(find.byType(TotemLoadingIndicator)),
      ).length.equals(0);
    });

    testWidgets('cancel closes the dialog route', (tester) async {
      await pumpDialog(
        tester,
        dialog: ConfirmationDialog(
          content: 'Cancel test',
          confirmButtonText: 'Confirm',
          onConfirm: () async {},
        ),
      );

      check(tester.widgetList(find.byType(AlertDialog))).length.equals(1);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      check(tester.widgetList(find.byType(AlertDialog))).length.equals(0);
    });

    testWidgets(
      'treats a confirm exceeding its timeout as a failure and re-enables it',
      (tester) async {
        final neverCompletes = Completer<void>();

        await pumpDialog(
          tester,
          dialog: ConfirmationDialog(
            content: 'This will time out',
            confirmButtonText: 'Proceed',
            onConfirm: () => neverCompletes.future,
          ),
        );

        await tester.tap(find.text('Proceed'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();

        check(
          tester.widgetList(find.text('Something Went Wrong')),
        ).length.equals(1);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        // The confirmation stays open and can be confirmed again.
        check(tester.widgetList(find.byType(LoadingIndicator))).isEmpty();
        check(tester.widgetList(find.text('Proceed'))).length.equals(1);
      },
    );

    testWidgets(
      'shows one error for a throwing confirm instead of escaping or timing out',
      (tester) async {
        var calls = 0;

        await pumpDialog(
          tester,
          dialog: ConfirmationDialog(
            content: 'This will fail',
            confirmButtonText: 'Proceed',
            onConfirm: () async {
              calls++;
              throw StateError('confirm failed');
            },
          ),
        );

        await tester.tap(find.text('Proceed'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();

        check(tester.takeException()).isNull();
        check(
          tester.widgetList(find.text('Something Went Wrong')),
        ).length.equals(1);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Proceed'));
        await tester.pumpAndSettle();
        check(calls).equals(2);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      },
    );
  });
}
