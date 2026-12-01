import 'dart:convert';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/db/pour_marks_converter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final max = maxBrewTime.inMilliseconds;

  group('checkBrewTiming', () {
    test('empty stays empty', () {
      expect(checkBrewTiming(const BrewTiming()).isEmpty, isTrue);
    });

    test('marks without a total are rejected', () {
      expect(
        () => checkBrewTiming(const BrewTiming(bloomEndMs: 10)),
        throwsArgumentError,
      );
      expect(
        () => checkBrewTiming(const BrewTiming(pourMs: [10])),
        throwsArgumentError,
      );
    });

    test('total boundaries', () {
      expect(checkBrewTiming(BrewTiming(totalMs: max)).totalMs, max);
      expect(checkBrewTiming(const BrewTiming(totalMs: 1)).totalMs, 1);
      expect(
        () => checkBrewTiming(const BrewTiming(totalMs: 0)),
        throwsRangeError,
      );
      expect(
        () => checkBrewTiming(BrewTiming(totalMs: max + 1)),
        throwsRangeError,
      );
    });

    test('bloom must be inside the total', () {
      BrewTiming t(int bloom) => BrewTiming(totalMs: 100, bloomEndMs: bloom);
      expect(checkBrewTiming(t(1)).bloomEndMs, 1);
      expect(checkBrewTiming(t(99)).bloomEndMs, 99);
      expect(() => checkBrewTiming(t(0)), throwsRangeError);
      expect(() => checkBrewTiming(t(100)), throwsRangeError);
    });

    test(
      'pours are sorted and must be after the bloom and before the total',
      () {
        final ok = checkBrewTiming(
          const BrewTiming(totalMs: 100, bloomEndMs: 10, pourMs: [60, 30]),
        );
        expect(ok.pourMs, [30, 60]);
        BrewTiming t(List<int> p) =>
            BrewTiming(totalMs: 100, bloomEndMs: 10, pourMs: p);
        expect(() => checkBrewTiming(t([10])), throwsRangeError);
        expect(() => checkBrewTiming(t([100])), throwsRangeError);
        expect(checkBrewTiming(t([11, 99])).pourMs, [11, 99]);
        expect(() => checkBrewTiming(t([30, 30])), throwsArgumentError);
      },
    );

    test('at most $maxPourMarks pours', () {
      BrewTiming t(int n) => BrewTiming(
        totalMs: 100000,
        pourMs: [for (var i = 1; i <= n; i++) i * 10],
      );
      expect(checkBrewTiming(t(maxPourMarks)).pourMs, hasLength(maxPourMarks));
      expect(() => checkBrewTiming(t(maxPourMarks + 1)), throwsArgumentError);
    });
  });

  test('only drops phases not in the set and keeps the total', () {
    const t = BrewTiming(totalMs: 100, bloomEndMs: 10, pourMs: [50]);
    final noBloom = t.only(const TimerPhases(pours: true));
    expect((noBloom.totalMs, noBloom.bloomEndMs), (100, null));
    expect(noBloom.pourMs, [50]);
    final none = t.only(const TimerPhases());
    expect((none.totalMs, none.bloomEndMs), (100, null));
    expect(none.pourMs, isEmpty);
    expect(t.present, const TimerPhases(bloom: true, pours: true));
    expect(none.present, const TimerPhases());
  });

  test('TimerPhases union', () {
    expect(
      const TimerPhases(bloom: true) | const TimerPhases(pours: true),
      const TimerPhases(bloom: true, pours: true),
    );
  });

  group('PourMarksConverter', () {
    const c = PourMarksConverter();

    test('SQL form', () {
      expect(c.toSql(const [90, 30]), '30,90');
      expect(c.toSql(const []), '');
      expect(c.fromSql(''), isEmpty);
      expect(c.fromSql('90,30,x,'), [30, 90]);
    });

    test('JSON form round-trips as ints', () {
      final text = jsonEncode(c.toJson(const [30, 90]));
      expect(text, '[30,90]');
      expect(c.fromJson(jsonDecode(text) as List<Object?>), [30, 90]);
    });

    test('non-int items are dropped and the rest is sorted', () {
      expect(c.fromJson(const [90, 'a', null, 1.5, 30]), [30, 90]);
    });
  });

  group('timingSegments', () {
    List<(SegmentEnd, int, int, int)> of(BrewTiming t, {int? nowMs}) => [
      for (final s in timingSegments(t, nowMs: nowMs))
        (s.kind, s.pour, s.startMs, s.endMs),
    ];

    test('bloom, pours in time order and the tail to the total', () {
      expect(
        of(
          const BrewTiming(
            totalMs: 100000,
            bloomEndMs: 30000,
            pourMs: [80000, 50000],
          ),
        ),
        [
          (SegmentEnd.bloom, 0, 0, 30000),
          (SegmentEnd.pour, 1, 30000, 50000),
          (SegmentEnd.pour, 2, 50000, 80000),
          (SegmentEnd.end, 0, 80000, 100000),
        ],
      );
    });

    test('a running timer has a tail to now; a total wins over now', () {
      const running = BrewTiming(bloomEndMs: 30000, pourMs: [60000]);
      expect(of(running, nowMs: 75000).last, (SegmentEnd.now, 0, 60000, 75000));
      expect(of(running), hasLength(2));
      expect(
        of(
          const BrewTiming(totalMs: 90000, bloomEndMs: 30000),
          nowMs: 99999,
        ).last,
        (SegmentEnd.end, 0, 30000, 90000),
      );
    });

    test('no marks: only the total as one end segment, nothing otherwise', () {
      expect(of(const BrewTiming(totalMs: 40000)), [
        (SegmentEnd.end, 0, 0, 40000),
      ]);
      expect(of(const BrewTiming()), isEmpty);
      expect(of(const BrewTiming(), nowMs: 5000), [
        (SegmentEnd.now, 0, 0, 5000),
      ]);
    });

    test('tolerates half-typed values and never throws', () {
      // Marks <= 0, >= total, duplicates, pours not after the bloom.
      expect(
        of(
          const BrewTiming(
            totalMs: 60000,
            bloomEndMs: 20000,
            pourMs: [0, -5, 10000, 20000, 30000, 30000, 60000, 90000],
          ),
        ),
        [
          (SegmentEnd.bloom, 0, 0, 20000),
          (SegmentEnd.pour, 1, 20000, 30000),
          (SegmentEnd.end, 0, 30000, 60000),
        ],
      );
      // A bloom at or after the total is ignored.
      expect(of(const BrewTiming(totalMs: 60000, bloomEndMs: 70000)), [
        (SegmentEnd.end, 0, 0, 60000),
      ]);
      // Marks after now are ignored while running.
      expect(of(const BrewTiming(pourMs: [20000, 90000]), nowMs: 50000), [
        (SegmentEnd.pour, 1, 0, 20000),
        (SegmentEnd.now, 0, 20000, 50000),
      ]);
      // Marks without a total or now are kept (nothing to bound them).
      expect(of(const BrewTiming(bloomEndMs: 10000, pourMs: [20000])), [
        (SegmentEnd.bloom, 0, 0, 10000),
        (SegmentEnd.pour, 1, 10000, 20000),
      ]);
    });
  });
}
