import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:flutter_test/flutter_test.dart';

const _p = PourInterval.new;

void main() {
  final max = maxBrewTime.inMilliseconds;

  group('checkBrewTiming', () {
    test('marks without a total are rejected', () {
      for (final t in [
        const BrewTiming(bloomEndMs: 10),
        const BrewTiming(pours: [PourInterval(10, 20)]),
      ]) {
        expect(() => checkBrewTiming(t), throwsArgumentError);
      }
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

    test('bloom water ends inside the bloom, the bloom inside the total', () {
      BrewTiming t(int? water, int? bloom) =>
          BrewTiming(totalMs: 100, bloomPourEndMs: water, bloomEndMs: bloom);
      // Equal ends are fine: Pause closes both at one instant.
      expect(checkBrewTiming(t(100, 100)).bloomPourEndMs, 100);
      expect(() => checkBrewTiming(t(10, null)), throwsArgumentError);
      expect(() => checkBrewTiming(t(50, 40)), throwsRangeError);
      expect(() => checkBrewTiming(t(null, 101)), throwsRangeError);
      expect(() => checkBrewTiming(t(0, 40)), throwsRangeError);
    });

    test('pours are sorted, inside the total, after the bloom and do not '
        'overlap (touching and unknown ends are fine)', () {
      BrewTiming t(List<PourInterval> p) =>
          BrewTiming(totalMs: 100, bloomEndMs: 10, pours: p);
      expect(checkBrewTiming(t([_p(50, 100), _p(10, 50)])).pours, [
        _p(10, 50),
        _p(50, 100),
      ]);
      expect(checkBrewTiming(t([_p(20), _p(21)])).pours, [_p(20), _p(21)]);
      for (final bad in [
        [_p(9, 20)], // before the bloom ends
        [_p(100)], // starts at the total
        [_p(20, 20)], // empty
        [_p(20, 101)], // past the total
        [_p(20, 40), _p(30, 50)], // overlap
      ]) {
        expect(() => checkBrewTiming(t(bad)), throwsRangeError, reason: '$bad');
      }
      expect(() => checkBrewTiming(t([_p(30), _p(30)])), throwsArgumentError);
      expect(
        () => checkBrewTiming(
          BrewTiming(
            totalMs: max,
            pours: [for (var i = 0; i <= maxPours; i++) _p(i * 10, i * 10 + 5)],
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  test('derived values: durations, gaps, bloom, drawdown; unknown is null', () {
    const t = BrewTiming(
      totalMs: 180000,
      bloomPourEndMs: 10000,
      bloomEndMs: 40000,
      pours: [PourInterval(40000, 65000), PourInterval(75000, 100000)],
    );
    expect(t.bloomMs, 40000);
    expect(t.pourDurationsMs, [25000, 25000]);
    expect(t.gapsMs, [10000]);
    expect(t.drawdownMs, 80000);
    const legacy = BrewTiming(
      totalMs: 180000,
      pours: [PourInterval(60000), PourInterval(90000)],
    );
    expect(legacy.pourDurationsMs, [null, null]);
    expect(legacy.gapsMs, [null]);
    expect(legacy.drawdownMs, isNull);
    expect(const BrewTiming(totalMs: 30000).drawdownMs, isNull);
  });

  test('formatPourInterval', () {
    expect(formatPourInterval(_p(45000, 65000)), '0:45–1:05');
    expect(formatPourInterval(_p(75000)), '1:15');
  });

  group('timingSegments', () {
    List<(SegmentKind, int, int, int)> of(
      BrewTiming t, {
      int? nowMs,
      bool bloomOpen = false,
    }) => [
      for (final s in timingSegments(t, nowMs: nowMs, bloomOpen: bloomOpen))
        (s.kind, s.pour, s.startMs ~/ 1000, s.endMs ~/ 1000),
    ];

    test('bloom water, bloom, pours with gaps and the drawdown', () {
      expect(
        of(
          const BrewTiming(
            totalMs: 180000,
            bloomPourEndMs: 10000,
            bloomEndMs: 40000,
            pours: [PourInterval(75000, 100000), PourInterval(40000, 65000)],
          ),
        ),
        [
          (SegmentKind.bloomPour, 0, 0, 10),
          (SegmentKind.bloom, 0, 10, 40),
          (SegmentKind.pour, 1, 40, 65),
          (SegmentKind.gap, 0, 65, 75),
          (SegmentKind.pour, 2, 75, 100),
          (SegmentKind.end, 0, 100, 180),
        ],
      );
    });

    test('unknown ends run to the next start; the total stays', () {
      final segments = timingSegments(
        const BrewTiming(
          totalMs: 180000,
          bloomEndMs: 40000,
          pours: [PourInterval(60000), PourInterval(90000)],
        ),
      );
      expect(
        [for (final s in segments) (s.kind, s.endMs ~/ 1000, s.unknownEnd)],
        [
          (SegmentKind.bloom, 40, false),
          (SegmentKind.gap, 60, false),
          (SegmentKind.pour, 90, true),
          (SegmentKind.pour, 180, true),
          (SegmentKind.end, 180, false),
        ],
      );
    });

    test('running: open bloom water, open pour, then now', () {
      expect(of(const BrewTiming(), nowMs: 5000, bloomOpen: true), [
        (SegmentKind.bloomPour, 0, 0, 5),
      ]);
      expect(
        of(
          const BrewTiming(bloomPourEndMs: 10000),
          nowMs: 25000,
          bloomOpen: true,
        ),
        [(SegmentKind.bloomPour, 0, 0, 10), (SegmentKind.bloom, 0, 10, 25)],
      );
      const marks = BrewTiming(
        bloomPourEndMs: 10000,
        bloomEndMs: 40000,
        pours: [PourInterval(40000, 60000), PourInterval(70000)],
      );
      expect(of(marks, nowMs: 80000).sublist(2), [
        (SegmentKind.pour, 1, 40, 60),
        (SegmentKind.gap, 0, 60, 70),
        (SegmentKind.pour, 2, 70, 80),
      ]);
      expect(
        of(
          const BrewTiming(pours: [PourInterval(0, 20000)]),
          nowMs: 30000,
        ),
        [(SegmentKind.pour, 1, 0, 20), (SegmentKind.now, 0, 20, 30)],
      );
    });
  });
}
