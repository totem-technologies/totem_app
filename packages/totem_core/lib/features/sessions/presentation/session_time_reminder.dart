/// Copy for the Keeper's private time-reminder message.
///
/// Minutes are rounded down. A negative duration (clock skew) is treated
/// as zero so the text never claims a negative speaking time.
String sessionTimeReminderMessage(Duration elapsed) {
  final duration = elapsed.isNegative ? Duration.zero : elapsed;
  final minutes = duration.inMinutes;
  final spoken = switch (minutes) {
    < 1 => 'less than a minute',
    1 => '1 minute',
    _ => '$minutes minutes',
  };
  return "You've been speaking for $spoken. "
      'Please try to wrap up in the next minute or so and pass the Totem.';
}
