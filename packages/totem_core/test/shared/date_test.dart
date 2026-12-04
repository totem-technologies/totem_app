import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/shared/date.dart';

void main() {
  group('date formatters', () {
    test('formats Today consistently across date and time labels', () {
      final now = DateTime(2025, 6, 15, 8);
      final session = _utc(2025, 6, 15, 9, 5);

      check(formatShortDate(session, now: now)).equals('Today');
      check(formatSessionDate(session, now: now)).equals('Today');
      check(buildTimeLabel(session, now: now)).equals('Today, 09:05 AM');
      check(formatTimeOnly(session)).equals('9:05');
      check(formatTimePeriod(session)).equals('AM');
      check(
        formatSessionTime(session).replaceAll('\u202f', ' '),
      ).equals('9:05 AM ${session.toLocal().timeZoneName}');
    });

    test('uses the next local calendar day across spring DST', () {
      _checkTomorrow(
        now: DateTime(2025, 3, 8, 23, 30),
        target: _utc(2025, 3, 9, 9, 5),
      );
    });

    test('uses the next local calendar day across fall DST', () {
      _checkTomorrow(
        now: DateTime(2025, 11, 2, 0, 30),
        target: _utc(2025, 11, 3, 9, 5),
      );
    });

    test('local midnight belongs to the new calendar day', () {
      final now = DateTime(2025, 12, 31, 23, 59);
      final midnight = DateTime(2026).toUtc();
      check(formatShortDate(midnight, now: now)).equals('Tomorrow');
      check(
        formatSessionDate(midnight, now: DateTime(2026, 1, 1, 0, 1)),
      ).equals('Today');
      check(formatTimeOnly(midnight)).equals('12:00');
      check(formatTimePeriod(midnight)).equals('AM');
    });

    test('uses the next local calendar day across the year boundary', () {
      _checkTomorrow(
        now: DateTime(2025, 12, 31, 23, 30),
        target: _utc(2026, 1, 1, 9, 5),
      );
    });
  });
}

void _checkTomorrow({required DateTime now, required DateTime target}) {
  check(formatShortDate(target, now: now)).equals('Tomorrow');
  check(formatSessionDate(target, now: now)).equals('Tomorrow');
  check(buildTimeLabel(target, now: now)).equals('Tomorrow, 09:05 AM');
}

DateTime _utc(int year, int month, int day, int hour, int minute) =>
    DateTime(year, month, day, hour, minute).toUtc();
