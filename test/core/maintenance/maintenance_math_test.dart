import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/maintenance/maintenance_math.dart';
import 'package:flutter_test/flutter_test.dart';

// All wall-clock times are local (`DateTime(...)`): the assertions hold in any
// time zone, and CI also runs them with TZ=Europe/Rome (DST days).
MaintenanceItem _item({int? days, int? grams, required DateTime lastDone}) =>
    MaintenanceItem(
      id: 'm',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      name: 'Clean',
      grinderId: grams == null ? null : 'g',
      intervalDays: days,
      intervalGrams: grams,
      lastDoneAt: lastDone.toUtc(),
    );

({DateTime brewedAt, double doseGrams}) _dose(DateTime at, double grams) =>
    (brewedAt: at.toUtc(), doseGrams: grams);

void main() {
  group('days items', () {
    final item = _item(days: 30, lastDone: DateTime(2026, 11, 1, 18));

    test('due on last day + N, overdue after; notify at 09:00 local', () {
      for (final (now, left, due) in [
        (DateTime(2026, 11, 30, 23, 59), 1, false),
        (DateTime(2026, 12, 1, 0, 0), 0, true),
        (DateTime(2026, 12, 1, 15), 0, true),
        (DateTime(2026, 12, 3, 8), -2, true),
      ]) {
        final s = maintenanceStatus(item, const [], now);
        expect(s.daysLeft, left, reason: '$now');
        expect(s.due, due, reason: '$now');
        expect(s.dueAt, DateTime(2026, 12, 1));
        expect(s.notifyAt, DateTime(2026, 12, 1, 9));
        expect(s.groundGrams, 0);
      }
    });

    test('progress is days elapsed / N and passes 1 when overdue', () {
      double p(DateTime now) => maintenanceStatus(item, const [], now).progress;
      expect(p(DateTime(2026, 11, 1, 20)), 0);
      expect(p(DateTime(2026, 11, 16)), closeTo(0.5, 1e-9));
      expect(p(DateTime(2026, 12, 1)), 1);
      expect(p(DateTime(2026, 12, 16)), closeTo(1.5, 1e-9));
    });

    test('counts local calendar days across a DST change', () {
      // Europe/Rome springs forward on 2027-03-28 and falls back on
      // 2027-10-31; other zones have their own days: day arithmetic never
      // goes through Duration, so the answer is the same everywhere.
      for (final (last, days, today, left, notify) in [
        (
          DateTime(2027, 3, 20, 9),
          14,
          DateTime(2027, 3, 27, 12),
          7,
          DateTime(2027, 4, 3, 9),
        ),
        (
          DateTime(2027, 3, 27, 23, 30),
          1,
          DateTime(2027, 3, 28, 0, 30),
          0,
          DateTime(2027, 3, 28, 9),
        ),
        (
          DateTime(2027, 10, 30, 10),
          2,
          DateTime(2027, 10, 31, 12),
          1,
          DateTime(2027, 11, 1, 9),
        ),
        (
          DateTime(2027, 10, 1, 8),
          60,
          DateTime(2027, 11, 30, 8),
          0,
          DateTime(2027, 11, 30, 9),
        ),
      ]) {
        final s = maintenanceStatus(
          _item(days: days, lastDone: last),
          const [],
          today,
        );
        expect(s.daysLeft, left, reason: '$last + $days');
        expect(s.notifyAt, notify, reason: '$last + $days');
      }
    });
  });

  group('kg items', () {
    final lastDone = DateTime(2026, 12, 1, 6);
    final item = _item(grams: 5000, lastDone: lastDone);
    final now = DateTime(2026, 12, 10, 12);

    test('below N: not due, no due moment, no notification', () {
      final s = maintenanceStatus(item, [
        _dose(DateTime(2026, 12, 2, 8), 18),
        _dose(DateTime(2026, 12, 3, 8), 20),
      ], now);
      expect(s.groundGrams, 38);
      expect(
        (s.dueAt, s.notifyAt, s.due, s.daysLeft),
        (null, null, false, null),
      );
      expect(s.progress, closeTo(38 / 5000, 1e-9));
    });

    test(
      'the brew that reaches N makes it due; later brews keep that moment',
      () {
        final s = maintenanceStatus(item, [
          _dose(DateTime(2026, 12, 2, 8), 4990),
          _dose(DateTime(2026, 12, 3, 8), 10), // exactly N
          _dose(DateTime(2026, 12, 4, 8), 30),
        ], now);
        expect(s.dueAt, DateTime(2026, 12, 3, 8));
        expect(s.due, isTrue);
        expect(s.groundGrams, 5030);
        expect(s.progress, closeTo(5030 / 5000, 1e-9));
      },
    );

    test(
      'notification: 09:00 the same day before 09:00, else the next day',
      () {
        for (final (crossed, notify) in [
          (DateTime(2026, 12, 3, 7, 30), DateTime(2026, 12, 3, 9)),
          (DateTime(2026, 12, 3, 9), DateTime(2026, 12, 3, 9)),
          (DateTime(2026, 12, 3, 9, 0, 1), DateTime(2026, 12, 4, 9)),
          (DateTime(2026, 12, 3, 10), DateTime(2026, 12, 4, 9)),
          (DateTime(2026, 12, 31, 22), DateTime(2027, 1, 1, 9)),
        ]) {
          final s = maintenanceStatus(item, [_dose(crossed, 5000)], now);
          expect(s.notifyAt, notify, reason: '$crossed');
        }
      },
    );

    test('not due yet when now is before the crossing brew', () {
      final s = maintenanceStatus(item, [
        _dose(DateTime(2026, 12, 12, 8), 5000),
      ], now);
      expect(s.due, isFalse);
      expect(s.dueAt, DateTime(2026, 12, 12, 8));
    });
  });

  test('firstNotifyTimeAtOrAfter keeps 09:00 across a DST night', () {
    for (final at in [DateTime(2027, 3, 27, 23), DateTime(2027, 10, 30, 23)]) {
      final next = firstNotifyTimeAtOrAfter(at);
      expect((next.hour, next.day), (maintenanceNotifyHour, at.day + 1));
    }
  });

  group('lastDoneFromDay (BT26)', () {
    final now = DateTime(2026, 12, 5, 15, 40, 12, 345);

    test('today counts as now', () {
      expect(lastDoneFromDay(DateTime(2026, 12, 5), now), now.toUtc());
      // A date-only value held in UTC, as the date fields store it.
      expect(lastDoneFromDay(DateTime.utc(2026, 12, 5), now), now.toUtc());
    });

    test('a past day counts as the end of that local day, as UTC', () {
      for (final day in [DateTime(2026, 12, 4), DateTime.utc(2026, 12, 4)]) {
        final at = lastDoneFromDay(day, now);
        expect(at.isUtc, isTrue);
        expect(at.toLocal(), DateTime(2026, 12, 4, 23, 59, 59, 999));
      }
      expect(
        lastDoneFromDay(DateTime(2027, 3, 27), now).toLocal(),
        DateTime(2027, 3, 27, 23, 59, 59, 999),
      );
    });
  });
}
