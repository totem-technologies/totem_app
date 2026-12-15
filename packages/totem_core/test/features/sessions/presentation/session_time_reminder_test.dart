import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/presentation/session_time_reminder.dart';

void main() {
  group('sessionTimeReminderMessage', () {
    const wrapUp =
        'Please try to wrap up in the next minute or so and pass the Totem.';

    for (final (elapsed, spoken) in [
      (Duration.zero, 'less than a minute'),
      (const Duration(seconds: 59), 'less than a minute'),
      (const Duration(minutes: 1), '1 minute'),
      (const Duration(seconds: 119), '1 minute'),
      (const Duration(minutes: 3), '3 minutes'),
      (const Duration(minutes: 5), '5 minutes'),
      (const Duration(minutes: 75), '75 minutes'),
      (const Duration(seconds: -5), 'less than a minute'),
    ]) {
      test('formats $elapsed as "$spoken"', () {
        check(
          sessionTimeReminderMessage(elapsed),
        ).equals("You've been speaking for $spoken. $wrapUp");
      });
    }
  });
}
