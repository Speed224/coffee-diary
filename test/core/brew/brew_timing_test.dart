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
}
