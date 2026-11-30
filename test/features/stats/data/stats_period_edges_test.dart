import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/test_db.dart';

/// Europe/Rome in 2026: forward Sun 29 Mar 02:00, back Sun 25 Oct 03:00.
/// The hour-length checks only hold when the machine runs on such a zone.
final bool _hasDst =
    DateTime(2026, 3, 29, 12).timeZoneOffset !=
        DateTime(2026, 3, 28, 12).timeZoneOffset &&
    DateTime(2026, 10, 25, 12).timeZoneOffset !=
        DateTime(2026, 10, 24, 12).timeZoneOffset;

Future<int> _firstWeekday(String language) async {
  final l = await GlobalMaterialLocalizations.delegate.load(Locale(language));
  // MaterialLocalizations: 0 = Sunday ... 6 = Saturday; DateTime: 7 = Sunday.
  return l.firstDayOfWeekIndex == 0 ? DateTime.sunday : l.firstDayOfWeekIndex;
}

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

    test('fall-back week is 169 hours, edges stay at midnight', () {
      final r = _weeks(DateTime(2026, 10, 28, 10), DateTime.monday);
      expectMidnights(r);
      final i = r.edges.indexOf(DateTime(2026, 10, 19));
      expect(r.edges[i + 1], DateTime(2026, 10, 26));
      expect(r.edges[i + 1].difference(r.edges[i]).inHours, 169);
    }, skip: _hasDst ? false : 'machine time zone has no DST');

    test('Sunday-start week that begins on the DST day', () {
      final r = _weeks(DateTime(2026, 3, 29, 3, 30), DateTime.sunday);
      expect(r.edges[11], DateTime(2026, 3, 29));
      expect(r.to, DateTime(2026, 4, 5));
      final r2 = _weeks(DateTime(2026, 10, 25, 23), DateTime.sunday);
      expect(r2.edges[11], DateTime(2026, 10, 25));
      expectMidnights(r2);
    });

    test('12 weeks always back 84 calendar days across both changes', () {
      for (final now in [DateTime(2026, 4, 20), DateTime(2026, 11, 20)]) {
        final r = _weeks(now, DateTime.monday);
        expect(
          DateTime(r.from.year, r.from.month, r.from.day + 84),
          r.edges[12],
        );
      }
    });

    test('month edges are month starts in March and October', () {
      final r = statsRange(
        StatsPeriod.months12,
        now: DateTime(2026, 11, 3),
        firstDayOfWeek: 1,
      )!;
      expectMidnights(r);
      expect(r.edges.map((e) => e.day).toSet(), {1});
      final mar = r.edges.indexOf(DateTime(2026, 3));
      final oct = r.edges.indexOf(DateTime(2026, 10));
      expect(r.edges[mar + 1], DateTime(2026, 4));
      expect(r.edges[oct + 1], DateTime(2026, 11));
      if (_hasDst) {
        expect(r.edges[mar + 1].difference(r.edges[mar]).inHours, 743);
        expect(r.edges[oct + 1].difference(r.edges[oct]).inHours, 745);
      }
    });
  });

  group('first day of the week by locale', () {
    test('US English starts on Sunday, Italian on Monday', () async {
      expect(await _firstWeekday('en'), DateTime.sunday);
      expect(await _firstWeekday('it'), DateTime.monday);
    });

    test('the same Wednesday lands in different weeks', () async {
      final now = DateTime(2026, 11, 25, 9); // Wednesday
      final en = _weeks(now, await _firstWeekday('en'));
      final it = _weeks(now, await _firstWeekday('it'));
      expect(en.edges[11], DateTime(2026, 11, 22)); // Sunday
      expect(it.edges[11], DateTime(2026, 11, 23)); // Monday
      expect(en.to, DateTime(2026, 11, 29));
      expect(it.to, DateTime(2026, 11, 30));
    });

    test('on the weekday boundaries the week does not slip', () {
      // Sunday, Monday and Saturday against both conventions.
      expect(
        _weeks(DateTime(2026, 11, 22), 1).edges[11],
        DateTime(2026, 11, 16),
      );
      expect(
        _weeks(DateTime(2026, 11, 22), 7).edges[11],
        DateTime(2026, 11, 22),
      );
      expect(
        _weeks(DateTime(2026, 11, 23), 1).edges[11],
        DateTime(2026, 11, 23),
      );
      expect(
        _weeks(DateTime(2026, 11, 23), 7).edges[11],
        DateTime(2026, 11, 22),
      );
      expect(
        _weeks(DateTime(2026, 11, 28), 1).edges[11],
        DateTime(2026, 11, 23),
      );
      expect(
        _weeks(DateTime(2026, 11, 28), 7).edges[11],
        DateTime(2026, 11, 22),
      );
    });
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

    test('the switch follows the current month, not the day', () {
      final first = DateTime(2024, 12, 31, 23);
      expect(all(DateTime(2026, 11, 1), first).bucket, StatsBucket.month);
      expect(all(DateTime(2026, 12, 1), first).bucket, StatsBucket.year);
    });

    test('a single brew this month is one month bucket', () {
      final r = all(DateTime(2026, 11, 30), DateTime(2026, 11, 3, 8));
      expect((r.bucket, r.length), (StatsBucket.month, 1));
    });

    test('year boundary: first brew on 31 Dec, now on 1 Jan', () {
      final r = all(DateTime(2027, 1, 1, 0, 5), DateTime(2026, 12, 31, 23, 55));
      expect(r.bucket, StatsBucket.month);
      expect(r.edges, [DateTime(2026, 12), DateTime(2027), DateTime(2027, 2)]);
    });

    test('years run from the first brew year to the current one', () {
      final r = all(DateTime(2027, 1, 1, 0, 5), DateTime(2019, 6, 1));
      expect(r.bucket, StatsBucket.year);
      expect(r.edges.first, DateTime(2019));
      expect(r.edges.last, DateTime(2028));
      expect(r.length, 9);
    });

    test('a first brew stored near midnight UTC is read as local time', () {
      // 23:30 UTC on 30 Nov is already 1 Dec in Rome (UTC+1): December.
      final first = DateTime.utc(2025, 11, 30, 23, 30);
      final r = all(DateTime(2026, 11, 30), first);
      expect(r.from, DateTime(first.toLocal().year, first.toLocal().month));
    });
  });

  group('brews on the edges land in exactly one bucket', () {
    late Fixtures fx;
    late StatsRepository repo;
    setUp(() {
      final db = createTestDb();
      fx = Fixtures(db);
      repo = StatsRepository(db);
    });

    Future<List<int>> perBucket(StatsRange r, List<DateTime> at) async {
      for (final t in at) {
        await fx.brew(null, 10, brewedAt: t.toUtc());
      }
      return [for (final b in await repo.watchConsumption(r).first) b.brews];
    }

    test('weeks around the spring-forward Sunday', () async {
      final r = _weeks(DateTime(2026, 4, 5, 12), DateTime.monday);
      final counts = await perBucket(r, [
        DateTime(2026, 3, 29, 23, 59, 59), // last second of week of 23 Mar
        DateTime(2026, 3, 30), // first second of week of 30 Mar
        DateTime(2026, 3, 29, 0, 30), // before the jump, same week
        DateTime(2026, 3, 29, 3, 30), // after the jump, same week
      ]);
      final i = r.edges.indexOf(DateTime(2026, 3, 23));
      expect(counts[i], 3);
      expect(counts[i + 1], 1);
      expect(counts.fold<int>(0, (a, b) => a + b), 4);
    });

    test('weeks around the fall-back Sunday, Sunday-start', () async {
      final r = _weeks(DateTime(2026, 11, 3, 12), DateTime.sunday);
      final counts = await perBucket(r, [
        DateTime(2026, 10, 24, 23, 59, 59), // Sat: week of 18 Oct
        DateTime(2026, 10, 25), // Sun midnight: week of 25 Oct
        DateTime(2026, 10, 25, 2, 30), // the repeated hour
        DateTime(2026, 10, 31, 23, 59, 59), // Sat: still week of 25 Oct
        DateTime(2026, 11, 1), // next week
      ]);
      final i = r.edges.indexOf(DateTime(2026, 10, 25));
      expect(counts[i - 1], 1);
      expect(counts[i], 3);
      expect(counts[i + 1], 1);
    });

    test('month and year edges', () async {
      final r = statsRange(
        StatsPeriod.months12,
        now: DateTime(2026, 11, 3),
        firstDayOfWeek: 1,
      )!;
      final counts = await perBucket(r, [
        DateTime(2025, 11, 30, 23, 59, 59), // before the range
        DateTime(2026), // January (index 1)
        DateTime(2026, 3, 31, 23, 59, 59), // March
        DateTime(2026, 4), // April
        DateTime(2026, 10, 31, 23, 59, 59), // October
        DateTime(2026, 11), // November
        DateTime(2026, 12), // after the range
      ]);
      expect(counts, [0, 1, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1]);
    });

    test('the end of a range is exclusive', () async {
      final r = _weeks(DateTime(2026, 11, 25), DateTime.monday);
      final counts = await perBucket(r, [r.to, r.from]);
      expect(counts.first, 1);
      expect(counts.fold<int>(0, (a, b) => a + b), 1);
    });
  });
}
