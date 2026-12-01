import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectMidnights(StatsRange r) {
    for (final e in r.edges) {
      expect([e.hour, e.minute, e.second], [0, 0, 0], reason: '$e');
    }
  }

  group('weeks12', () {
    test('Monday start, now mid-week', () {
      // Wed 2026-11-25.
      final r = statsRange(
        StatsPeriod.weeks12,
        now: DateTime(2026, 11, 25, 15),
        firstDayOfWeek: DateTime.monday,
      )!;
      expect(r.bucket, StatsBucket.week);
      expect(r.length, 12);
      expect(r.edges.last, DateTime(2026, 11, 30));
      expect(r.edges[11], DateTime(2026, 11, 23));
      expect(r.from, DateTime(2026, 9, 7));
      expectMidnights(r);
    });
  });

  test('months12 across a year end', () {
    final r = statsRange(
      StatsPeriod.months12,
      now: DateTime(2026, 2, 10),
      firstDayOfWeek: 1,
    )!;
    expect(r.bucket, StatsBucket.month);
    expect(r.length, 12);
    expect(r.from, DateTime(2025, 3));
    expect(r.to, DateTime(2026, 3));
    expectMidnights(r);
  });

  group('all', () {
    final now = DateTime(2026, 11, 30);
    StatsRange? all(DateTime? first) => statsRange(
      StatsPeriod.all,
      now: now,
      firstDayOfWeek: 1,
      firstBrewAt: first?.toUtc(),
    );

    test('24 months or fewer: months', () {
      final r = all(DateTime(2024, 12, 15))!;
      expect(r.bucket, StatsBucket.month);
      expect(r.length, 24);
      expect(r.from, DateTime(2024, 12));
      expect(r.to, DateTime(2026, 12));
    });

    test('25 months or more: years', () {
      final r = all(DateTime(2024, 11, 15))!;
      expect(r.bucket, StatsBucket.year);
      expect(r.from, DateTime(2024));
      expect(r.to, DateTime(2027));
      expect(r.length, 3);
      expectMidnights(r);
    });
  });
}
