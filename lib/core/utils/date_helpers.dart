import 'package:intl/intl.dart';
import 'package:timeago/timeago.dart' as timeago;

/// Date/time helpers used by the UI and by business logic (overdue checks).
abstract final class AppDate {
  static final DateFormat _dayMonth = DateFormat('d MMM');
  static final DateFormat _dayMonthYear = DateFormat('d MMM yyyy');
  static final DateFormat _full = DateFormat('EEEE, d MMMM yyyy');
  static final DateFormat _time = DateFormat('h:mm a');
  static final DateFormat _dateTime = DateFormat('d MMM yyyy · h:mm a');
  static final DateFormat _monthYear = DateFormat('MMMM yyyy');
  static final DateFormat _isoDay = DateFormat('yyyy-MM-dd');

  static DateTime get todayStart {
    final DateTime now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static DateTime startOfDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static String dayMonth(DateTime? value) =>
      value == null ? 'Unspecified' : _dayMonth.format(value.toLocal());

  static String dayMonthYear(DateTime? value) =>
      value == null ? 'No date' : _dayMonthYear.format(value.toLocal());

  static String fullDate(DateTime? value) =>
      value == null ? 'No date' : _full.format(value.toLocal());

  static String time(DateTime? value) =>
      value == null ? '' : _time.format(value.toLocal());

  static String dateTime(DateTime? value) =>
      value == null ? 'No date' : _dateTime.format(value.toLocal());

  static String monthYear(DateTime value) => _monthYear.format(value.toLocal());

  static String isoDay(DateTime value) => _isoDay.format(value.toLocal());

  static String relative(DateTime? value) {
    if (value == null) return '';
    return timeago.format(value.toLocal(), allowFromNow: true);
  }

  /// Human readable deadline with urgency, e.g. "Due today", "Due in 3 days",
  /// "2 days overdue".
  static String dueLabel(DateTime? due) {
    if (due == null) return 'No deadline';
    final int days = startOfDay(due).difference(todayStart).inDays;
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    if (days == -1) return '1 day overdue';
    if (days < -1) return '${days.abs()} days overdue';
    if (days <= 7) return 'Due in $days days';
    return 'Due ${dayMonthYear(due)}';
  }

  static bool isOverdue(DateTime? due, {bool isDone = false}) {
    if (due == null || isDone) return false;
    return startOfDay(due).isBefore(todayStart);
  }

  static bool isToday(DateTime? value) {
    if (value == null) return false;
    return startOfDay(value) == todayStart;
  }

  static bool isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return startOfDay(a) == startOfDay(b);
  }

  /// Groups a date into "Today", "Yesterday", "This week" or "Earlier".
  static String groupingLabel(DateTime value) {
    final int days = startOfDay(value).difference(todayStart).inDays;
    if (days == 0) return 'Today';
    if (days == -1) return 'Yesterday';
    if (days > 0) return 'Upcoming';
    if (days > -7) return 'Earlier this week';
    return _monthYear.format(value.toLocal());
  }

  /// Formats a recording duration as `mm:ss` or `h:mm:ss`.
  static String duration(Duration value) {
    final int hours = value.inHours;
    final int minutes = value.inMinutes.remainder(60);
    final int seconds = value.inSeconds.remainder(60);
    final String mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  static String durationFromSeconds(int seconds) =>
      duration(Duration(seconds: seconds));

  /// Parses the AI's ISO-8601 date (or returns null when it is unclear).
  static DateTime? tryParseIso(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final String text = value.toString().trim();
    if (text.isEmpty ||
        text.toLowerCase() == 'null' ||
        text.toLowerCase() == 'unspecified') {
      return null;
    }
    return DateTime.tryParse(text);
  }
}
