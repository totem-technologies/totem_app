import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/spaces/widgets/sessions_calendar.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/shared/totem_icons.dart';

Finder _totemIcon(String icon) => find.byWidgetPredicate(
  (widget) => widget is TotemIcon && widget.icon == icon,
);

NextSessionSchema _session(
  DateTime start, {
  bool attending = false,
  bool open = false,
}) => NextSessionSchema(
  title: 'session',
  slug: 'session-${start.millisecondsSinceEpoch}',
  start: start,
  link: 'https://example.com/session',
  seatsLeft: 10,
  duration: 60,
  meetingProvider: MeetingProviderEnum.livekit,
  calLink: 'https://example.com/calendar',
  attending: attending,
  cancelled: false,
  open: open,
  joinable: false,
);

Future<void> _pumpCalendar(
  WidgetTester tester,
  List<NextSessionSchema> sessions, {
  void Function(DateTime, List<NextSessionSchema>)? onDayTap,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 350,
          child: SessionsCalendar(
            nextSessions: sessions,
            onSessionDayTap: onDayTap,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'starts at the first session and navigates months across a year',
    (tester) async {
      await _pumpCalendar(tester, [
        _session(DateTime(2025, 1, 15)),
        _session(DateTime(2024, 12, 20)),
        _session(DateTime(2025, 2, 10)),
      ]);
      check(tester.widgetList(find.text('January 2025'))).length.equals(1);
      await tester.tap(_totemIcon(TotemIcons.arrowBack));
      await tester.pump();
      check(tester.widgetList(find.text('December 2024'))).length.equals(1);
      await tester.tap(_totemIcon(TotemIcons.arrowForward));
      await tester.pump();
      check(tester.widgetList(find.text('January 2025'))).length.equals(1);

      await tester.tap(_totemIcon(TotemIcons.arrowForward));
      await tester.pump();
      check(tester.widgetList(find.text('February 2025'))).length.equals(1);
    },
  );

  testWidgets(
    'updates its month from the first session until the user navigates',
    (tester) async {
      await _pumpCalendar(tester, [_session(DateTime(2025, 1, 15))]);
      check(tester.widgetList(find.text('January 2025'))).length.equals(1);

      await _pumpCalendar(tester, [_session(DateTime(2025, 3, 15))]);
      check(tester.widgetList(find.text('March 2025'))).length.equals(1);

      await tester.tap(_totemIcon(TotemIcons.arrowForward));
      await tester.pump();
      check(tester.widgetList(find.text('April 2025'))).length.equals(1);

      await _pumpCalendar(tester, [_session(DateTime(2025, 5, 15))]);
      check(tester.widgetList(find.text('April 2025'))).length.equals(1);
    },
  );

  testWidgets(
    'uses the local date when a UTC session crosses a month boundary',
    (tester) async {
      final localSessionDate = DateTime(2024, 12, 31, 23, 30);
      final session = _session(localSessionDate.toUtc());
      final taps = <(DateTime, List<NextSessionSchema>)>[];

      await _pumpCalendar(tester, [
        session,
      ], onDayTap: (day, events) => taps.add((day, events)));

      check(tester.widgetList(find.text('December 2024'))).length.equals(1);
      await tester.tap(find.text('31'));
      await tester.pump();

      check(taps).length.equals(1);
      check(taps.single.$1).equals(DateTime(2024, 12, 31));
      check(taps.single.$2).deepEquals([session]);
    },
  );

  testWidgets(
    'uses the local date when a UTC session crosses into a new month',
    (tester) async {
      final localSessionDate = DateTime(2025, 1, 1, 0, 30);
      final session = _session(localSessionDate.toUtc());
      final taps = <(DateTime, List<NextSessionSchema>)>[];

      await _pumpCalendar(tester, [
        session,
      ], onDayTap: (day, events) => taps.add((day, events)));

      check(tester.widgetList(find.text('January 2025'))).length.equals(1);
      await tester.tap(find.text('1').first);
      await tester.pump();

      check(taps).length.equals(1);
      check(taps.single.$1).equals(DateTime(2025, 1, 1));
      check(taps.single.$2).deepEquals([session]);
    },
  );

  testWidgets('taps return only sessions on that date, ignoring their times', (
    tester,
  ) async {
    final sessions = [
      _session(DateTime(2025, 6, 15)),
      _session(DateTime(2025, 6, 15, 23, 59)),
      _session(DateTime(2025, 6, 16)),
    ];
    final taps = <(DateTime, List<NextSessionSchema>)>[];
    await _pumpCalendar(
      tester,
      sessions,
      onDayTap: (day, events) => taps.add((day, events)),
    );

    await tester.tap(find.text('20'));
    await tester.pump();
    check(taps).isEmpty();

    await tester.tap(find.text('15'));
    await tester.pump();
    check(taps).length.equals(1);
    check(taps.single.$1).equals(DateTime(2025, 6, 15));
    check(taps.single.$2).deepEquals(sessions.take(2));

    await tester.tap(find.text('16'));
    await tester.pump();
    check(taps).length.equals(2);
    check(taps.last.$1).equals(DateTime(2025, 6, 16));
    check(taps.last.$2).deepEquals([sessions.last]);
  });
}
