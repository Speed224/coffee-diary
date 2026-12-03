import 'dart:math';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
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
    for (var seed = 0; seed < 2; seed++) {
      test('seed $seed', () {
        final rnd = Random(seed);
        final clock = FakeBrewClock();
        final t = BrewTimer(clock: clock, phases: _phaseSets[3 - seed]);
        var last = Duration.zero;
        var wasRunning = false;
        // An undo may restore an earlier reading (taken back with the tap).
        var undone = false;

        void checkElapsed() {
          final e = t.elapsed();
          if (t.status == TimerStatus.running && wasRunning && !undone) {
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
          switch (rnd.nextInt(12)) {
            case 0:
            case 1:
              t.next();
            case 2:
              t.pause();
            case 3:
              t.resume();
            case 4:
              if (t.status != TimerStatus.running) {
                t.phases = _phaseSets[rnd.nextInt(4)];
              }
            case 5:
              // Taps within the guard window.
              clock.advance(Duration(milliseconds: rnd.nextInt(500)));
              t.next();
              t.next();
              t.pause();
            case 10:
              undone = t.undo() != null;
            case 11:
              if (rnd.nextInt(4) == 0) {
                t.reset();
              } else {
                t.startPour();
              }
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
          undone = false;
        }
      });
    }
  });

  group('property: guided runs stay storable', () {
    // A random checked guided plan: optional Blooming, sequential pours,
    // actions anywhere, a final Drawdown ends.
    RecipePlan randomPlan(Random rnd) {
      int ms(int s) => s * 1000;
      var at = 0;
      final steps = <RecipeStep>[];
      if (rnd.nextBool()) {
        at = 3 + rnd.nextInt(15);
        steps.add(
          RecipeStep(
            RecipeStepKind.bloom,
            startMs: 0,
            endMs: ms(at),
            grams: 40,
          ),
        );
        at += rnd.nextInt(30);
      }
      for (var i = rnd.nextInt(4); i >= 0; i--) {
        final end = at + 2 + rnd.nextInt(30);
        steps.add(
          RecipeStep(
            RecipeStepKind.pour,
            startMs: ms(at),
            endMs: ms(end),
            grams: 60,
          ),
        );
        at = end + rnd.nextInt(20);
      }
      for (var i = rnd.nextInt(3); i > 0; i--) {
        steps.add(
          RecipeStep(RecipeStepKind.swirl, startMs: ms(rnd.nextInt(at + 1))),
        );
      }
      steps.add(RecipeStep(RecipeStepKind.drawdownEnd, startMs: ms(at + 30)));
      return checkRecipePlan(RecipePlan(steps));
    }

    for (var seed = 0; seed < 2; seed++) {
      test('seed $seed', () {
        final rnd = Random(seed);
        final clock = FakeBrewClock();
        final t = BrewTimer(clock: clock, phases: _bloomPours)
          ..guide = randomPlan(rnd);
        for (var step = 0; step < 400; step++) {
          clock.advance(Duration(milliseconds: 100 + rnd.nextInt(12000)));
          switch (rnd.nextInt(9)) {
            case 0:
              t.next();
            case 1:
              t.skipStep();
            case 2:
              t.pause();
            case 3:
              t.resume();
            case 4:
              t.undo();
            case 5:
              t.reset();
            case 6:
              if (t.status != TimerStatus.running) {
                t.guide = rnd.nextBool() ? randomPlan(rnd) : null;
              }
            default:
              t.tick();
          }
          if (t.status != TimerStatus.running) {
            final timing = t.toTiming();
            expect(
              () => checkBrewTiming(timing),
              returnsNormally,
              reason: 'seed $seed step $step: $timing',
            );
          }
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

    test('at maxBrewTime only Pause is left and no mark is added', () {
      t.next();
      clock.advance(gap, wallExtra: maxBrewTime);
      expect(t.nextAction, TimerAction.pause);
      expect(t.showsPause, isFalse);
      expect(t.startPour(), isNull);
      expect(t.next(), TimerEvent.paused);
      final timing = checkBrewTiming(t.toTiming());
      expect(timing.totalMs, maxBrewTime.inMilliseconds);
      expect(timing.bloomEndMs, maxBrewTime.inMilliseconds);
    });

    test('no bloom after pours when the method changes, then Resume', () {
      t.phases = const TimerPhases(pours: true);
      t.next();
      clock.advance(gap);
      t.pause();
      t.phases = _bloomPours;
      clock.advance(gap);
      expect(t.resume(), TimerEvent.resumed);
      expect(t.nextAction, TimerAction.startPour);
      clock.advance(gap);
      expect(t.next(), TimerEvent.pourStarted);
      clock.advance(gap);
      t.pause();
      expect(t.bloomEnd, isNull);
      expect(() => checkBrewTiming(t.toTiming()), returnsNormally);
    });
  });
}
