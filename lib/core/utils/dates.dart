/// The calendar date of [local] as a UTC midnight (`DateTime.utc(y, m, d)`).
///
/// Date-only fields store this value and must never be passed to `toLocal()`.
DateTime calendarDateUtc(DateTime local) =>
    DateTime.utc(local.year, local.month, local.day);

/// Whole calendar days from [dateUtc] (a date-only value) to today.
///
/// [now] defaults to the current local time; the result is never negative.
int daysSince(DateTime dateUtc, {DateTime? now}) {
  final today = calendarDateUtc(now ?? DateTime.now());
  final days = today.difference(calendarDateUtc(dateUtc)).inDays;
  return days < 0 ? 0 : days;
}
