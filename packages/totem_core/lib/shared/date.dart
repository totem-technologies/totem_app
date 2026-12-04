import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;

/// Formats date as "Today", "Tomorrow", or short format like "5 Feb".
/// Used for compact date displays in cards.
String formatShortDate(DateTime dateTime, {DateTime? now}) {
  final today = (now ?? DateTime.now()).toLocal();
  final date = dateTime.toLocal();

  if (DateUtils.isSameDay(today, date)) {
    return 'Today';
  }

  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  if (DateUtils.isSameDay(tomorrow, date)) {
    return 'Tomorrow';
  }

  return DateFormat('d MMM').format(date);
}

/// Formats time without period (e.g., "4:00").
String formatTimeOnly(DateTime dateTime) {
  return DateFormat('h:mm').format(dateTime.toLocal());
}

/// Formats time period only (e.g., "AM" or "PM").
String formatTimePeriod(DateTime dateTime) {
  return DateFormat('a').format(dateTime.toLocal());
}

String formatSessionDate(DateTime dateTime, {DateTime? now}) {
  try {
    final date = dateTime.toLocal();
    final today = (now ?? DateTime.now()).toLocal();

    final isToday = DateUtils.isSameDay(today, date);
    if (isToday) return 'Today';
    final isTomorrow = DateUtils.isSameDay(
      DateTime(today.year, today.month, today.day + 1),
      date,
    );
    if (isTomorrow) return 'Tomorrow';

    final dateFormat = DateFormat('EEEE, MMM d'); // e.g., Monday, Jan 1
    return dateFormat.format(date);
  } catch (error) {
    return 'Date TBA';
  }
}

String formatSessionTime(DateTime dateTime) {
  try {
    final date = dateTime.toLocal();
    final timeFormat = DateFormat.jm(); // e.g., 2:30 PM
    return '${timeFormat.format(date)} ${date.timeZoneName}'.trim();
  } catch (error) {
    return 'Time TBA';
  }
}

String buildTimeLabel(DateTime start, {DateTime? now}) {
  try {
    final today = (now ?? DateTime.now()).toLocal();
    final date = start.toLocal();
    final isToday = DateUtils.isSameDay(today, date);

    final timeFormatter = DateFormat('hh:mm a');

    if (isToday) return 'Today, ${timeFormatter.format(date)}';

    final isTomorrow = DateUtils.isSameDay(
      DateTime(today.year, today.month, today.day + 1),
      date,
    );
    if (isTomorrow) return 'Tomorrow, ${timeFormatter.format(date)}';

    final dateFormatter = DateFormat('E MMM dd');
    return '${dateFormatter.format(date)}, ${timeFormatter.format(date)}';
  } catch (error) {
    return 'Time TBA';
  }
}
