import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/session_admission_overlay.dart';
import 'package:totem_core/features/sessions/admission/session_admission_scope.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar.dart';

void main() {
  Future<void> pumpQueue(
    WidgetTester tester, {
    required Size size,
    required GlobalKey actionBarKey,
    int count = 1,
    double textScale = 1,
    bool panelOpen = false,
    bool isKeeper = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final user = PublicUserSchema(
      dateCreated: DateTime(2024),
      profileAvatarType: ProfileAvatarTypeEnum.td,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isCurrentUserKeeperProvider.overrideWith((ref) => isKeeper),
          sessionPresentationProvider.overrideWithValue(
            SessionPresentationState(
              panel: panelOpen ? SessionPanel.admission : SessionPanel.none,
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(textScale),
              ),
              child: SessionAdmissionScope(
                requests: [
                  for (var i = 0; i < count; i++)
                    AdmissionEntry(user: user, requestId: '$i'),
                ],
                permanentlyDeclined: const [],
                enabled: true,
                busy: false,
                loading: false,
                onDecision: (_, _) async {},
                onDeclinePermanently: (_) async {},
                onAllow: (_) async {},
                onAdmitAll: () async => true,
                child: Center(
                  child: SessionAdmissionQueueControl(
                    actionBarHeightFor: (context, constraints) =>
                        ActionBar.heightFor(context, constraints, 5),
                    child: ActionBar(
                      key: actionBarKey,
                      children: [
                        for (var i = 0; i < 5; i++)
                          ActionBarButton(
                            semanticsLabel: 'Action $i',
                            onPressed: () {},
                            child: const Icon(Icons.circle),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> clearTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets(
    'centers the action bar with a proportionally sized queue above it',
    (tester) async {
      for (final scenario in [
        (size: const Size(1440, 900), count: 12345),
        (size: const Size(1100, 800), count: 1234),
      ]) {
        final actionBarKey = GlobalKey();
        await pumpQueue(
          tester,
          size: scenario.size,
          actionBarKey: actionBarKey,
          count: scenario.count,
        );

        final bar = tester.getRect(find.byKey(actionBarKey));
        final queue = tester.getRect(
          find.ancestor(
            of: find.text('Waiting to join (${scenario.count})'),
            matching: find.byType(OutlinedButton),
          ),
        );
        check(bar.center.dx).equals(scenario.size.width / 2);
        check(queue.center.dx).equals(bar.center.dx);
        check(queue.bottom).equals(bar.top - 12);
        final actionBarHeight = ActionBar.heightFor(
          tester.element(find.byKey(actionBarKey)),
          BoxConstraints(maxWidth: scenario.size.width),
          5,
        );
        check((queue.height - actionBarHeight * 0.8).abs() < 0.01).isTrue();
        check(tester.takeException()).isNull();
        await clearTree(tester);
      }
    },
  );

  testWidgets('keeps the queue Keeper-only', (tester) async {
    final actionBarKey = GlobalKey();
    await pumpQueue(
      tester,
      size: const Size(1440, 900),
      actionBarKey: actionBarKey,
      isKeeper: false,
    );

    check(find.text('Waiting to join (1)').evaluate()).isEmpty();
    check(find.byKey(actionBarKey).evaluate()).length.equals(1);
    check(tester.takeException()).isNull();
    await clearTree(tester);
  });

  testWidgets(
    'keeps the queue above across widths, text scaling, counts, and panels',
    (tester) async {
      for (final scenario in [
        (
          size: const Size(700, 900),
          count: 1,
          textScale: 1.0,
          panelOpen: false,
        ),
        (
          size: const Size(390, 844),
          count: 1,
          textScale: 1.0,
          panelOpen: false,
        ),
        (
          size: const Size(900, 800),
          count: 123456,
          textScale: 2.0,
          panelOpen: false,
        ),
        (
          size: const Size(250, 844),
          count: 1,
          textScale: 1.0,
          panelOpen: false,
        ),
        (
          size: const Size(1440, 900),
          count: 1,
          textScale: 1.0,
          panelOpen: true,
        ),
      ]) {
        final actionBarKey = GlobalKey();
        await pumpQueue(
          tester,
          size: scenario.size,
          actionBarKey: actionBarKey,
          count: scenario.count,
          textScale: scenario.textScale,
          panelOpen: scenario.panelOpen,
        );

        final bar = tester.getRect(find.byKey(actionBarKey));
        final queue = tester.getRect(
          find.ancestor(
            of: find.text('Waiting to join (${scenario.count})'),
            matching: find.byType(OutlinedButton),
          ),
        );
        check(bar.center.dx).equals(scenario.size.width / 2);
        check(queue.center.dx).equals(bar.center.dx);
        check(queue.bottom).equals(bar.top - 12);
        final actionBarHeight = ActionBar.heightFor(
          tester.element(find.byKey(actionBarKey)),
          BoxConstraints(maxWidth: scenario.size.width),
          5,
        );
        check((queue.height - actionBarHeight * 0.8).abs() < 0.01).isTrue();
        check(tester.takeException()).isNull();
        await clearTree(tester);
      }
    },
  );
}
