import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';

import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart'
    as session_state;
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_prompts_modal.dart';

import '../../../setup.dart';
import '../controllers/core/session_controller_mock.dart';
import '../presentation/action_feedback_host.dart';
import '../session_test_mocks.dart';

SessionRoomState _sessionState() => const SessionRoomState(
  connection: session_state.ConnectionState(
    phase: SessionPhase.connected,
    state: RoomConnectionState.connected,
  ),
  participants: ParticipantsState(participants: []),

  turn: SessionTurnState(
    roomState: RoomState(
      keeper: 'keeper-1',
      sessionSlug: 'test-session',
      status: RoomStatus.active,
      statusDetail: RoomStateStatusDetailActive(ActiveDetail()),
      turnState: TurnState.idle,
      talkingOrder: [],
      roundNumber: 1,
      version: 1,
    ),
  ),
);

void main() {
  setUpAll(setupAppConfig);

  testWidgets(
    'reports a failed prepared prompt selection as a room banner',
    (tester) async {
      final session = MockSessionController();
      final keeper = MockSessionKeeperController();
      when(() => session.keeper).thenReturn(keeper);
      when(
        () => keeper.setPrompt(
          customPrompt: null,
          sessionPromptId: 1,
          clearPrompt: false,
        ),
      ).thenThrow(Exception('selection failed'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentSessionProvider.overrideWithValue(session),
            currentSessionStateProvider.overrideWithValue(_sessionState()),
            sessionPromptsControllerProvider('test-session').overrideWithValue(
              const SessionPromptsState(
                snapshot: SessionPromptsSchema(
                  revision: 1,
                  prompts: [
                    SessionPromptSchema(
                      id: 1,
                      prompt: 'A prepared prompt',
                      position: 0,
                      consumedRoundNumbers: [],
                    ),
                  ],
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: ActionFeedbackHost(
              child: Scaffold(
                body: SessionPromptsModal(sessionSlug: 'test-session'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Use now'));
      await tester.pump();

      check(
        tester.widgetList(find.text("Couldn't update the prompt")),
      ).length.equals(1);
      check(find.text('Please try again.').evaluate()).isNotEmpty();
      verify(
        () => keeper.setPrompt(
          customPrompt: null,
          sessionPromptId: 1,
          clearPrompt: false,
        ),
      ).called(1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    // auto_size_text's notification banner does not dispose its TextPainters.
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    ),
  );

  for (final (width, sheet, stacked) in [
    (390.0, true, true),
    (600.0, false, false),
  ]) {
    testWidgets(
      'at width $width prompt actions ${stacked ? 'stack under' : 'share a row with'} the prompt',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentSessionStateProvider.overrideWithValue(_sessionState()),
              sessionPromptsControllerProvider(
                'test-session',
              ).overrideWithValue(
                const SessionPromptsState(
                  snapshot: SessionPromptsSchema(
                    revision: 1,
                    prompts: [
                      SessionPromptSchema(
                        id: 1,
                        prompt: 'A prepared prompt',
                        position: 0,
                        consumedRoundNumbers: [],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    width: width,
                    height: sheet ? null : 500,
                    child: SessionPromptsModal(
                      sessionSlug: 'test-session',
                      sheet: sheet,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final prompt = tester.getRect(find.text('A prepared prompt'));
        final useNow = tester.getRect(find.text('Use now'));
        if (stacked) {
          check(useNow.top).isGreaterOrEqual(prompt.bottom);
        } else {
          check(useNow.top).isLessThan(prompt.bottom);
          check(useNow.bottom).isGreaterThan(prompt.top);
        }
        check(tester.takeException()).isNull();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }
}
