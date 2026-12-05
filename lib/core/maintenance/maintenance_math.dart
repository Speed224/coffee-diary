import '../db/app_database.dart';

/// Hour of the day (local) maintenance notifications come at (ADR-0057).
const int maintenanceNotifyHour = 9;

/// The state of one maintenance item at a moment (ADR-0057). Derived, never
/// stored.
class MaintenanceStatus {
  /// Creates a status.
  const MaintenanceStatus({
    required this.item,
    required this.groundGrams,
    required this.dueAt,
    required this.notifyAt,
    required this.due,
    required this.progress,
    required this.daysLeft,
  });

  /// The item.
  final MaintenanceItem item;

  /// Grams of the item's grinder ground since `lastDoneAt` (0 for a days
  /// item).
  final double groundGrams;

  /// The instant it is or was due; null = not reached yet (kg items).
  final DateTime? dueAt;

  /// The first 09:00 local at or after [dueAt]; null when [dueAt] is.
  final DateTime? notifyAt;

  /// Whether it is due now.
  final bool due;

  /// How far along it is: days elapsed / N or grams / N (0 to 1 and beyond).
  final double progress;

  /// Days items: the due day minus today (negative = overdue); null for kg.
  final int? daysLeft;
}

/// The first 09:00 local ([maintenanceNotifyHour]) at or after [at].
DateTime firstNotifyTimeAtOrAfter(DateTime at) {
  final local = at.toLocal();
  final same = DateTime(
    local.year,
    local.month,
    local.day,
    maintenanceNotifyHour,
  );
  return same.isBefore(local)
      ? DateTime(local.year, local.month, local.day + 1, maintenanceNotifyHour)
      : same;
}

/// The status of [item] at [now].
///
/// [brews] = (brewedAt, doseGrams) of the item's grinder after its
/// `lastDoneAt`, in time order (ignored by days items). Days items use the
/// local calendar (`DateTime(y, m, d + n)`, never `add(Duration)`: DST).
MaintenanceStatus maintenanceStatus(
  MaintenanceItem item,
  List<({DateTime brewedAt, double doseGrams})> brews,
  DateTime now,
) {
  final days = item.intervalDays;
  if (days != null) return _daysStatus(item, days, now);
  return _gramsStatus(item, item.intervalGrams!, brews, now);
}

MaintenanceStatus _daysStatus(MaintenanceItem item, int days, DateTime now) {
  final last = item.lastDoneAt.toLocal();
  final dueDay = DateTime(last.year, last.month, last.day + days);
  final local = now.toLocal();
  final today = DateTime.utc(local.year, local.month, local.day);
  final left = DateTime.utc(
    dueDay.year,
    dueDay.month,
    dueDay.day,
  ).difference(today).inDays;
  final elapsed = (days - left).clamp(0, days + 100000);
  return MaintenanceStatus(
    item: item,
    groundGrams: 0,
    dueAt: dueDay,
    notifyAt: DateTime(
      dueDay.year,
      dueDay.month,
      dueDay.day,
      maintenanceNotifyHour,
    ),
    due: left <= 0,
    progress: elapsed / days,
    daysLeft: left,
  );
}

MaintenanceStatus _gramsStatus(
  MaintenanceItem item,
  int grams,
  List<({DateTime brewedAt, double doseGrams})> brews,
  DateTime now,
) {
  var ground = 0.0;
  DateTime? dueAt;
  for (final b in brews) {
    ground += b.doseGrams;
    if (dueAt == null && ground >= grams - 1e-9) dueAt = b.brewedAt.toLocal();
  }
  return MaintenanceStatus(
    item: item,
    groundGrams: ground,
    dueAt: dueAt,
    notifyAt: dueAt == null ? null : firstNotifyTimeAtOrAfter(dueAt),
    due: dueAt != null && !now.isBefore(dueAt),
    progress: ground / grams,
    daysLeft: null,
  );
}

/// The `lastDoneAt` instant for a day picked in the form (BT26): [now] when
/// [dateOnly] is today, else the end of that local day, as UTC.
DateTime lastDoneFromDay(DateTime dateOnly, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (dateOnly.year == today.year &&
      dateOnly.month == today.month &&
      dateOnly.day == today.day) {
    return now.toUtc();
  }
  return DateTime(
    dateOnly.year,
    dateOnly.month,
    dateOnly.day,
    23,
    59,
    59,
    999,
  ).toUtc();
}
