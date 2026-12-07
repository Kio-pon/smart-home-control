import 'dart:async';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Asia/Karachi is UTC+05:00 all year (no daylight saving), so a fixed
/// offset converts server timestamps exactly.
const _karachi = Duration(hours: 5);

DateTime toKarachi(DateTime t) => t.toUtc().add(_karachi);

/// Midnight in Karachi for a calendar date, as a UTC instant.
DateTime karachiMidnightUtc(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).subtract(_karachi);

DateTime karachiToday() {
  final k = toKarachi(DateTime.now());
  return DateTime(k.year, k.month, k.day);
}

final _dateTime = DateFormat('d MMM yyyy  HH:mm:ss');
final _date = DateFormat('d MMM yyyy');
final _time = DateFormat('HH:mm:ss');
final _short = DateFormat('d MMM, HH:mm');

String fmtDateTime(DateTime t) => _dateTime.format(toKarachi(t));
String fmtDate(DateTime d) => _date.format(d);
String fmtTime(DateTime t) => _time.format(toKarachi(t));
String fmtShort(DateTime t) => _short.format(toKarachi(t));

/// Turns any failure into one sentence a resident can act on.
String friendlyError(Object e) {
  if (e is PostgrestException) {
    final m = e.message.trim();
    if (e.code == '42501' && m.startsWith('permission denied')) {
      return 'Your access level cannot do this.';
    }
    return m.endsWith('.') ? m : '$m.';
  }
  // Network failures during sign-in arrive wrapped as auth errors.
  if (e is AuthException &&
      e is! AuthRetryableFetchException &&
      e is! AuthUnknownException) {
    if (e.message.toLowerCase().contains('invalid login')) {
      return 'Email or password is incorrect.';
    }
    return e.message;
  }
  if (e is TimeoutException) {
    return 'The server took too long to answer. Try again.';
  }
  return 'Could not reach the server. Check the connection and try again.';
}
