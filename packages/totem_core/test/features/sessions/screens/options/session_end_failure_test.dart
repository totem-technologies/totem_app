import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';

import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/options/end_session_confirmation_dialog.dart';
import 'package:totem_core/features/sessions/screens/options/leave_session_confirmation_dialog.dart';
import 'package:totem_core/shared/router.dart';

import '../../../../setup.dart';
import '../../presentation/action_feedback_host.dart';
import '../../session_test_mocks.dart';

class _TestSessionKeeperController extends SessionKeeperController {
  _TestSessionKeeperController(this._onEnd);

  Future<bool> Function() _onEnd;

  void retryWithSuccess(void Function() onRetry) {
    _onEnd = () async {
      onRetry();
      return true;
    };
  }

  @override
  void build(SessionController session) {}

  @override
  Future<bool> endSession() => _onEnd();
}

const _activeState = SessionRoomState(
  connection: ConnectionState(
    phase: SessionPhase.connected,
    state: RoomConnectionState.connected,
  ),
  participants: ParticipantsState(),
  turn: SessionTurnState(
    roomState: RoomState(
      keeper: 'keeper',
      nextSpeaker: Omittable(''),
      currentSpeaker: Omittable('keeper'),
      status: RoomStatus.active,
      turnState: TurnState.speaking,
      sessionSlug: 'session',
      statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
      talkingOrder: [],
      version: 1,
      roundNumber: 1,
    ),
  ),
);

Future<Completer<SessionExitAction?>> _pumpConfirmation(
  WidgetTester tester, {
  required SessionController session,
  required SessionKeeperController keeper,
  required bool fromLeaveDialog,
}) async {
  final dialogCompleted = Completer<SessionExitAction?>();
  final container = ProviderContainer(
    overrides: [
      currentSessionProvider.overrideWith((_) => session),
      sessionKeeperControllerProvider(session).overrideWith(() => keeper),
      currentSessionStateProvider.overrideWithValue(_activeState),
      isCurrentUserKeeperProvider.overrideWithValue(true),
    ],
  );
  final keeperSubscription = container.listen(
    sessionKeeperControllerProvider(session),
    (_, _) {},
  );
  addTearDown(() {
    keeperSubscription.close();
    container.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: ActionFeedbackHost(
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final result = await showDialog<SessionExitAction>(
                    context: context,
                    useRootNavigator: false,
                    builder: (_) => fromLeaveDialog
                        ? const LeaveSessionConfirmationDialog()
                        : EndSessionConfirmationDialog(session: session),
                  );
                  dialogCompleted.complete(result);
                  if (fromLeaveDialog && result != null) {
                    await session.leave();
                  }
                },
                child: const Text('Open confirmation'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return dialogCompleted;
}

void main() {
  setUp(() {
    setupAppConfig();
    silenceLogger();
    TotemRouter.instance = FakeTotemRouter();
  });

  for (final fromLeaveDialog in [false, true]) {
    testWidgets(
      '${fromLeaveDialog ? 'leave confirmation' : 'end confirmation'} stays open after end failure and closes on success',
      (tester) async {
        final session = MockSessionController();
        final pendingEnd = Completer<bool>();
        var endCalls = 0;
        final keeper = _TestSessionKeeperController(() {
          endCalls++;
          return pendingEnd.future;
        });
        when(session.leave).thenAnswer((_) async {});
        final dialogCompleted = await _pumpConfirmation(
          tester,
          session: session,
          keeper: keeper,
          fromLeaveDialog: fromLeaveDialog,
        );
        await tester.tap(find.text('Open confirmation'));
        await tester.pumpAndSettle();

        final action = fromLeaveDialog
            ? 'End session for everyone'
            : 'End session';
        await tester.tap(find.text(action).last);
        await tester.pump();
        // Ending owns its deadline, so a slow end is not shown as a failure.
        await tester.pump(const Duration(seconds: 11));
        check(find.text('Something Went Wrong').evaluate()).isEmpty();
        check(dialogCompleted.isCompleted).isFalse();

        pendingEnd.completeError(AppNetworkException.noConnection());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        check(find.text("Couldn't end the session").evaluate()).isNotEmpty();
        check(
          find
              .text('The session is still running. Please try again.')
              .evaluate(),
        ).isNotEmpty();
        // The confirmation stays open, so confirming again is the retry.
        check(dialogCompleted.isCompleted).isFalse();
        verifyNever(session.leave);
        check(find.text(action).evaluate()).isNotEmpty();

        keeper.retryWithSuccess(() => endCalls++);
        await tester.tap(find.text(action).last);
        await tester.pumpAndSettle();
        check(dialogCompleted.isCompleted).isTrue();
        check(
          await dialogCompleted.future,
        ).equals(fromLeaveDialog ? SessionExitAction.end : null);
        if (fromLeaveDialog) {
          verify(session.leave).called(1);
        } else {
          verifyNever(session.leave);
        }
        check(endCalls).equals(2);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
      // auto_size_text's notification banner does not dispose its TextPainters.
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );
  }
}
