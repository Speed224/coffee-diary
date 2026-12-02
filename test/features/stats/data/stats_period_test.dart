import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectMidnights(StatsRange r) {
    for (final e in r.edges) {
      expect([e.hour, e.minute, e.second], [0, 0, 0], reason: '$e');
    }
  }

  test('every period: its bucket, count and edges (Wed 25 Nov, Monday '
      'weeks)', () {
    StatsRange r(StatsPeriod p) => statsRange(
      p,
      now: DateTime(2026, 11, 25, 15),
      firstDayOfWeek: DateTime.monday,
    )!;
    // Days up to a month, weeks for 3 and 6 months, months from 9.
    final expected = {
      StatsPeriod.d1: (StatsBucket.day, 1, DateTime(2026, 11, 25)),
      StatsPeriod.d3: (StatsBucket.day, 3, DateTime(2026, 11, 23)),
      StatsPeriod.d7: (StatsBucket.day, 7, DateTime(2026, 11, 19)),
      StatsPeriod.m1: (StatsBucket.day, 30, DateTime(2026, 10, 27)),
      StatsPeriod.m3: (StatsBucket.week, 13, DateTime(2026, 8, 31)),
      StatsPeriod.m6: (StatsBucket.week, 26, DateTime(2026, 6, 1)),
      StatsPeriod.m9: (StatsBucket.month, 9, DateTime(2026, 3)),
      StatsPeriod.m12: (StatsBucket.month, 12, DateTime(2025, 12)),
    };
    expect(expected.keys, StatsPeriod.values.where((p) => p.count > 0));
    for (final MapEntry(key: p, value: (bucket, count, from))
        in expected.entries) {
      final range = r(p);
      expect((range.bucket, range.length, range.from), (bucket, count, from));
      expect(range.to, switch (bucket) {
        StatsBucket.day => DateTime(2026, 11, 26),
        StatsBucket.week => DateTime(2026, 11, 30), // next Monday
        _ => DateTime(2026, 12),
      }, reason: p.name);
      expectMidnights(range);
    }
    expect(StatsPeriod.initial, StatsPeriod.m12);
  });

  test('1m across a short February: 30 days back', () {
    final r = statsRange(
      StatsPeriod.m1,
      now: DateTime(2026, 3, 2, 8),
      firstDayOfWeek: 1,
    )!;
    expect(r.length, 30);
    expect(r.from, DateTime(2026, 2, 1));
    expect(r.to, DateTime(2026, 3, 3));
  });

  test('12m across a year end', () {
    final r = statsRange(
      StatsPeriod.m12,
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
