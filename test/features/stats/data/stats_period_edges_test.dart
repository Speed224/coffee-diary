import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// Europe/Rome in 2026: forward Sun 29 Mar 02:00, back Sun 25 Oct 03:00.
/// The hour-length checks only hold when the machine runs on such a zone.
final bool _hasDst =
    DateTime(2026, 3, 29, 12).timeZoneOffset !=
        DateTime(2026, 3, 28, 12).timeZoneOffset &&
    DateTime(2026, 10, 25, 12).timeZoneOffset !=
        DateTime(2026, 10, 24, 12).timeZoneOffset;

StatsRange _weeks(DateTime now, int first) =>
    statsRange(StatsPeriod.weeks12, now: now, firstDayOfWeek: first)!;

void main() {
  void expectMidnights(StatsRange r) {
    for (final e in r.edges) {
      expect([e.hour, e.minute, e.second, e.isUtc], [0, 0, 0, false]);
    }
  }

  group('DST weeks and months', () {
    test('spring-forward week stays 7 calendar days (167 hours)', () {
      final r = _weeks(DateTime(2026, 4, 1, 10), DateTime.monday);
      expectMidnights(r);
      final i = r.edges.indexOf(DateTime(2026, 3, 23));
      expect(r.edges[i + 1], DateTime(2026, 3, 30));
      expect(
        r.edges[i + 1].difference(r.edges[i]).inHours,
        _hasDst ? 167 : 168,
      );
      expect(r.length, 12);
    }, skip: _hasDst ? false : 'machine time zone has no DST');
  });

  group('all', () {
    StatsRange all(DateTime now, DateTime first) => statsRange(
      StatsPeriod.all,
      now: now,
      firstDayOfWeek: 1,
      firstBrewAt: first.toUtc(),
    )!;

    test('exactly 24 months is months, 25 is years', () {
      final now = DateTime(2026, 11, 30);
      expect(all(now, DateTime(2024, 12, 1)).bucket, StatsBucket.month);
      expect(all(now, DateTime(2024, 12, 1)).length, 24);
      expect(all(now, DateTime(2024, 11, 30, 23, 59)).bucket, StatsBucket.year);
    });

    test('year boundary: first brew on 31 Dec, now on 1 Jan', () {
      final r = all(DateTime(2027, 1, 1, 0, 5), DateTime(2026, 12, 31, 23, 55));
      expect(r.bucket, StatsBucket.month);
      expect(r.edges, [DateTime(2026, 12), DateTime(2027), DateTime(2027, 2)]);
    });
  });
}
