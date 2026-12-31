import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';

import '../../../setup.dart';
import 'action_feedback_host.dart';

SessionCommandFailure _failure(SessionCommandFailureKind kind) =>
    SessionCommandFailure(kind, SessionCommandException(kind, 'detail'));

void main() {
  setUp(silenceLogger);

  group('sessionActionErrorCopy', () {
    test('pass totem distinguishes retry, uncertain, and partial success', () {
      final network = sessionActionErrorCopy(
        SessionAction.passTotem,
        _failure(SessionCommandFailureKind.network),
      );
      check(network).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't pass the totem")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals("It's still your turn. Check your connection and try again.");

      final uncertain = sessionActionErrorCopy(
        SessionAction.passTotem,
        _failure(SessionCommandFailureKind.unknownOutcome),
      );
      check(uncertain).isNotNull()
        ..has((copy) => copy.title, 'title').equals('Still passing the totem')
        ..has((copy) => copy.message, 'message').equals(
          "We couldn't confirm the pass. If the totem doesn't move in a moment, try again.",
        );

      final partial = sessionActionErrorCopy(
        SessionAction.passTotem,
        _failure(SessionCommandFailureKind.partialSuccess),
      );
      check(partial).isNotNull()
        ..has((copy) => copy.title, 'title').equals('Totem passed')
        ..has((copy) => copy.message, 'message').equals(
          "Your microphone couldn't be muted. Please mute it from the controls below.",
        );
    });

    test('accept totem distinguishes uncertain outcome from rejection', () {
      final uncertain = sessionActionErrorCopy(
        SessionAction.acceptTotem,
        _failure(SessionCommandFailureKind.unknownOutcome),
      );
      check(uncertain).isNotNull()
        ..has((copy) => copy.title, 'title').equals('Still receiving the totem')
        ..has((copy) => copy.message, 'message').equals(
          "We couldn't confirm it. If it's not your turn in a moment, try again.",
        );
      final network = sessionActionErrorCopy(
        SessionAction.acceptTotem,
        _failure(SessionCommandFailureKind.network),
      );
      check(network).isNotNull()
        ..has(
          (copy) => copy.title,
          'title',
        ).equals("Couldn't receive the totem")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('We were unable to accept the totem. Please try again.');
    });

    test(
      'force pass identifies a named recipient and handles no recipient',
      () {
        final conflict = sessionActionErrorCopy(
          SessionAction.forcePass,
          _failure(SessionCommandFailureKind.conflict),
          subject: 'Ana',
        );
        check(conflict).isNotNull()
          ..has((copy) => copy.title, 'title').equals("Couldn't pass to Ana")
          ..has(
            (copy) => copy.message,
            'message',
          ).equals("The totem hasn't moved. Please try again.");
        final uncertain = sessionActionErrorCopy(
          SessionAction.forcePass,
          _failure(SessionCommandFailureKind.unknownOutcome),
          subject: 'Ana',
        );
        check(uncertain).isNotNull()
          ..has((copy) => copy.title, 'title').equals('Still passing to Ana')
          ..has((copy) => copy.message, 'message').equals(
            "We couldn't confirm it. Check the room before trying again.",
          );
        final network = sessionActionErrorCopy(
          SessionAction.forcePass,
          _failure(SessionCommandFailureKind.network),
        );
        check(network).isNotNull()
          ..has(
            (copy) => copy.title,
            'title',
          ).equals("Couldn't pass to the next person")
          ..has(
            (copy) => copy.message,
            'message',
          ).equals("The totem hasn't moved. Please try again.");
      },
    );

    test('session lifecycle errors explain that prior state remains', () {
      final start = sessionActionErrorCopy(
        SessionAction.startSession,
        _failure(SessionCommandFailureKind.network),
      );
      check(start).isNotNull()
        ..has(
          (copy) => copy.title,
          'title',
        ).equals("Couldn't start the session")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Everyone is still in the waiting room. Please try again.');
      final end = sessionActionErrorCopy(
        SessionAction.endSession,
        _failure(SessionCommandFailureKind.network),
      );
      check(end).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't end the session")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('The session is still running. Please try again.');
    });

    test('participant action errors retain subject and recovery guidance', () {
      final mute = sessionActionErrorCopy(
        SessionAction.muteParticipant,
        _failure(SessionCommandFailureKind.network),
        subject: 'Ana',
      );
      check(mute).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't mute Ana")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Please check your connection and try again.');
      final camera = sessionActionErrorCopy(
        SessionAction.disableParticipantCamera,
        _failure(SessionCommandFailureKind.network),
        subject: 'Ana',
      );
      check(camera).isNotNull()
        ..has(
          (copy) => copy.title,
          'title',
        ).equals("Couldn't turn off Ana's camera")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Please check your connection and try again.');
      final ban = sessionActionErrorCopy(
        SessionAction.banParticipant,
        _failure(SessionCommandFailureKind.unauthorized),
        subject: 'Ana',
      );
      check(ban).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't ban Ana")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Please check your connection and try again.');
    });

    test('removal distinguishes recovery, uncertain, and partial success', () {
      final recovery = sessionActionErrorCopy(
        SessionAction.removeParticipant,
        _failure(SessionCommandFailureKind.recoveryRequired),
        subject: 'Ana',
      );
      check(recovery).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't remove Ana")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Please check your connection and try again.');
      final uncertain = sessionActionErrorCopy(
        SessionAction.removeParticipant,
        _failure(SessionCommandFailureKind.unknownOutcome),
        subject: 'Ana',
      );
      check(uncertain).isNotNull()
        ..has(
          (copy) => copy.title,
          'title',
        ).equals("We're not sure Ana was removed")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Give it a moment before trying again.');
      final partial = sessionActionErrorCopy(
        SessionAction.removeParticipant,
        _failure(SessionCommandFailureKind.partialSuccess),
        subject: 'Ana',
      );
      check(partial).isNotNull()
        ..has((copy) => copy.title, 'title').equals('Ana was removed')
        ..has(
          (copy) => copy.message,
          'message',
        ).equals("Some cleanup didn't finish. Please keep the session open.");
    });

    test('muting everyone and updating a prompt have actionable errors', () {
      final mute = sessionActionErrorCopy(
        SessionAction.muteEveryone,
        _failure(SessionCommandFailureKind.network),
      );
      check(mute).isNotNull()
        ..has((copy) => copy.title, 'title').equals("Couldn't mute everyone")
        ..has(
          (copy) => copy.message,
          'message',
        ).equals('Please check your connection and try again.');
      final prompt = sessionActionErrorCopy(
        SessionAction.setPrompt,
        _failure(SessionCommandFailureKind.conflict),
      );
      check(prompt).isNotNull()
        ..has(
          (copy) => copy.title,
          'title',
        ).equals("Couldn't update the prompt")
        ..has((copy) => copy.message, 'message').equals('Please try again.');
    });

    test('superseded work is silent and developer details stay private', () {
      check(
        sessionActionErrorCopy(
          SessionAction.muteParticipant,
          _failure(SessionCommandFailureKind.superseded),
          subject: 'Ana',
        ),
      ).isNull();
      final copy = sessionActionErrorCopy(
        SessionAction.muteParticipant,
        SessionCommandFailure(
          SessionCommandFailureKind.network,
          SessionCommandException(
            SessionCommandFailureKind.network,
            'Developer detail for logs.',
          ),
        ),
        subject: 'Ana',
      );
      if (copy == null) fail('Expected a user-facing error copy.');
      check(copy.title.contains('Developer detail')).isFalse();
      check(copy.message.contains('Developer detail')).isFalse();
    });
  });

  test('a repeated failure is reported again, and a superseded one is not', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final reports = <SessionActionReport?>[];
    container.listen(
      sessionActionFeedbackProvider,
      (_, next) => reports.add(next),
    );
    container.read(sessionActionFeedbackProvider.notifier)
      ..report(
        SessionAction.muteParticipant,
        AppNetworkException.noConnection(),
        subject: 'Ana',
      )
      ..report(
        SessionAction.muteParticipant,
        AppNetworkException.noConnection(),
        subject: 'Ana',
      )
      ..report(
        SessionAction.muteParticipant,
        SessionCommandException(
          SessionCommandFailureKind.superseded,
          'This session connection has ended',
        ),
        subject: 'Ana',
      );

    check(reports).length.equals(2);
    check(reports.map((report) => report?.dedupeKey).toSet()).length.equals(1);
  });

  testWidgets(
    'repeated failures of one action replace its banner instead of stacking',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ActionFeedbackHost(child: SizedBox())),
        ),
      );
      final feedback = container.read(sessionActionFeedbackProvider.notifier);
      void reportMuteFailure() => feedback.report(
        SessionAction.muteEveryone,
        AppNetworkException.noConnection(),
      );

      reportMuteFailure();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      reportMuteFailure();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      reportMuteFailure();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      check(find.text("Couldn't mute everyone").evaluate()).length.equals(1);
      // Nothing is queued behind the latest banner once it expires.
      for (var tick = 0; tick < 16; tick++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      check(find.text("Couldn't mute everyone").evaluate()).isEmpty();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    // auto_size_text's notification banner does not dispose its TextPainters.
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    ),
  );
}
