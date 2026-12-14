import 'package:flutter/material.dart';

import '../../core/control.dart';

/// An open `showDatePicker` dialog, set as text; it closes with that date.
CopilotControl dateDialogControl(Element e, DatePickerDialog w) => CopilotControl(
      kind: 'text',
      label: 'date (YYYY-MM-DD)',
      value: _ymd(w.initialDate ?? w.currentDate),
      act: (v) async {
        final d = DateTime.tryParse('$v'.trim());
        if (d == null) return 'give the date as YYYY-MM-DD, e.g. 2026-12-31';
        final day = _day(d);
        if (day.isBefore(_day(w.firstDate)) || day.isAfter(_day(w.lastDate))) {
          return '${_ymd(day)} cannot be picked here: allowed ${_ymd(w.firstDate)} to ${_ymd(w.lastDate)}';
        }
        if (w.selectableDayPredicate?.call(day) == false) return '${_ymd(day)} cannot be picked here';
        Navigator.of(e).pop(day);
        return null;
      },
    );

/// An open `showTimePicker` dialog, set as text; it closes with that time.
CopilotControl timeDialogControl(Element e, TimePickerDialog w) => CopilotControl(
      kind: 'text',
      label: 'time (HH:mm, 24-hour)',
      value: '${_two(w.initialTime.hour)}:${_two(w.initialTime.minute)}',
      act: (v) async {
        final t = parseTime('$v');
        if (t == null) return 'give the time as HH:mm, e.g. 17:30';
        Navigator.of(e).pop(t);
        return null;
      },
    );

/// Accepts "17:30", "5:30 pm", "5 pm".
TimeOfDay? parseTime(String s) {
  final m = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?\s*([ap]\.?m\.?)?$', caseSensitive: false).firstMatch(s.trim());
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2] ?? '0');
  final half = m[3]?.toLowerCase().replaceAll('.', '');
  if (half != null) {
    if (h < 1 || h > 12) return null;
    h = h % 12 + (half == 'pm' ? 12 : 0);
  }
  if (h > 23 || min > 59) return null;
  return TimeOfDay(hour: h, minute: min);
}

String _two(int n) => n.toString().padLeft(2, '0');

String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
