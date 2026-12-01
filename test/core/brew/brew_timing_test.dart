import 'dart:convert';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/db/pour_marks_converter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final max = maxBrewTime.inMilliseconds;

  group('checkBrewTiming', () {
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

  group('PourMarksConverter', () {
    const c = PourMarksConverter();

    test('JSON form round-trips as ints', () {
      final text = jsonEncode(c.toJson(const [30, 90]));
      expect(text, '[30,90]');
      expect(c.fromJson(jsonDecode(text) as List<Object?>), [30, 90]);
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

    test('no marks: only the total as one end segment, nothing otherwise', () {
      expect(of(const BrewTiming(totalMs: 40000)), [
        (SegmentEnd.end, 0, 0, 40000),
      ]);
      expect(of(const BrewTiming()), isEmpty);
      expect(of(const BrewTiming(), nowMs: 5000), [
        (SegmentEnd.now, 0, 0, 5000),
      ]);
    });
  });
}
