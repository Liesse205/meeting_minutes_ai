import 'package:flutter/material.dart';

import 'date_helpers.dart';

/// Date picker constrained to sensible meeting / deadline ranges.
Future<DateTime?> pickDate(
  BuildContext context, {
  DateTime? initial,
  DateTime? first,
  DateTime? last,
  String helpText = 'Select a date',
}) {
  final DateTime now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: initial ?? now,
    firstDate: first ?? DateTime(now.year - 2),
    lastDate: last ?? DateTime(now.year + 5),
    helpText: helpText,
  );
}

Future<TimeOfDay?> pickTime(
  BuildContext context, {
  TimeOfDay? initial,
  String helpText = 'Select a time',
}) {
  return showTimePicker(
    context: context,
    initialTime: initial ?? const TimeOfDay(hour: 9, minute: 0),
    helpText: helpText,
  );
}

/// Combines a date and a time into a single [DateTime].
DateTime combineDateAndTime(DateTime date, TimeOfDay time) =>
    DateTime(date.year, date.month, date.day, time.hour, time.minute);

String timeOfDayLabel(TimeOfDay time, BuildContext context) =>
    time.format(context);

String dateAndTimeLabel(DateTime value) => AppDate.dateTime(value);
