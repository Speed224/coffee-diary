import 'dart:math';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';

const _bloomPours = TimerPhases(bloom: true, pours: true);
const _phaseSets = [
  TimerPhases(),
  TimerPhases(bloom: true),
  TimerPhases(pours: true),
  _bloomPours,
];

void main() {
  group('property: any action sequence stays storable', () {
    for (var seed = 0; seed < 300; seed++) {
      test('seed $seed', () {
        final rnd = Random(seed);
        final clock = FakeBrewClock();
        final t = BrewTimer(clock: clock, phases: _phaseSets[seed % 4]);
        var last = Duration.zero;
        var wasRunning = false;

        void checkElapsed() {
          final e = t.elapsed();
          if (t.status == TimerStatus.running && wasRunning) {
            expect(e, greaterThanOrEqualTo(last), reason: 'elapsed went back');
          }
          if (t.status == TimerStatus.running) {
            expect(e, lessThanOrEqualTo(maxBrewTime));
          }
          last = e;
          wasRunning = t.status == TimerStatus.running;
        }

        void checkStored() {
          if (t.status == TimerStatus.running) return;
          final timing = t.toTiming();
          expect(() => checkBrewTiming(timing), returnsNormally);
        }

        for (var step = 0; step < 80; step++) {
          switch (rnd.nextInt(10)) {
            case 0:
            case 1:
              t.primary();
            case 2:
              t.stop();
            case 3:
              t.resume();
            case 4:
              if (t.status != TimerStatus.running) {
                t.phases = _phaseSets[rnd.nextInt(4)];
              }
            case 5:
              // Taps within the guard window.
              clock.advance(Duration(milliseconds: rnd.nextInt(500)));
              t.primary();
              t.primary();
              t.stop();
            case 6:
              clock.advance(Duration(milliseconds: 500 + rnd.nextInt(3000)));
            case 7:
              // Device sleep: wall clock jumps ahead.
              clock.advance(
                Duration(seconds: rnd.nextInt(60)),
                wallExtra: Duration(minutes: rnd.nextInt(600)),
              );
            case 8:
              // Wall clock set back.
              clock.advance(
                Duration(seconds: rnd.nextInt(60)),
                wallBack: Duration(minutes: rnd.nextInt(900)),
              );
            case 9:
              // Cross (or approach) the 48 h limit.
              clock.advance(
                const Duration(seconds: 1),
                wallExtra: Duration(hours: 40 + rnd.nextInt(12)),
              );
          }
          checkElapsed();
          checkStored();
        }
      });
    }
  });

  group('explicit invariants', () {
    late FakeBrewClock clock;
    late BrewTimer t;
    const gap = Duration(seconds: 1);

    setUp(() {
      clock = FakeBrewClock();
      t = BrewTimer(clock: clock, phases: _bloomPours);
    });

    test('at maxBrewTime only Stop is left and no mark is added', () {
      t.primary();
      clock.advance(gap, wallExtra: maxBrewTime);
      expect(t.nextAction, TimerAction.stop);
      expect(t.showsStop, isFalse);
      expect(t.primary(), TimerEvent.stopped);
      expect(t.bloomEnd, isNull);
      expect(t.pours, isEmpty);
      final timing = checkBrewTiming(t.toTiming());
      expect(timing.totalMs, maxBrewTime.inMilliseconds);
    });

    test('marks just before the limit are valid, none at it', () {
      t.primary();
      clock.advance(gap);
      t.primary(); // bloom
      clock.advance(maxBrewTime - const Duration(seconds: 3));
      expect(t.primary(), TimerEvent.poured);
      clock.advance(const Duration(seconds: 5));
      expect(t.elapsed(), maxBrewTime);
      expect(t.primary(), TimerEvent.stopped);
      expect(() => checkBrewTiming(t.toTiming()), returnsNormally);
    });

    test('elapsed is monotonic after a sleep then a clock set back', () {
      t.primary();
      clock.advance(gap, wallExtra: const Duration(hours: 2));
      final slept = t.elapsed();
      expect(slept, greaterThan(const Duration(hours: 2)));
      clock.advance(gap, wallBack: const Duration(hours: 5));
      var prev = t.elapsed();
      expect(prev, greaterThanOrEqualTo(slept));
      for (var i = 0; i < 5; i++) {
        clock.advance(gap);
        final e = t.elapsed();
        expect(e, greaterThanOrEqualTo(prev));
        prev = e;
      }
      expect(t.stop(), TimerEvent.stopped);
      expect(() => checkBrewTiming(t.toTiming()), returnsNormally);
    });

    test('no End bloom after pours when the method changes then Resume', () {
      t.phases = const TimerPhases(pours: true);
      t.primary();
      clock.advance(gap);
      expect(t.primary(), TimerEvent.poured);
      clock.advance(gap);
      t.stop();
      t.phases = _bloomPours;
      clock.advance(gap);
      expect(t.resume(), TimerEvent.resumed);
      expect(t.nextAction, TimerAction.pour);
      clock.advance(gap);
      expect(t.primary(), TimerEvent.poured);
      expect(t.bloomEnd, isNull);
      clock.advance(gap);
      t.stop();
      expect(() => checkBrewTiming(t.toTiming()), returnsNormally);
    });
  });
}
