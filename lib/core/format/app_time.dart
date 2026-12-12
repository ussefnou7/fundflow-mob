/// Every time the app shows is on a 12-hour clock with ص or م: «8:30 ص»,
/// «12:05 م». What goes to the server keeps its own 24-hour form.
String appClock(int hour, int minute) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'ص' : 'م'}';
}

/// [appClock] of a moment's wall-clock time; «—» when there is none.
String appTime(DateTime? value) =>
    value == null ? '—' : appClock(value.hour, value.minute);
