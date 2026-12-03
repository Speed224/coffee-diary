import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';

const _phases = TimerPhases(bloom: true, pours: true);
const _p = PourInterval.new;

RecipeStep _w(RecipeStepKind k, int start, int end, double grams) =>
    RecipeStep(k, startMs: start * 1000, endMs: end * 1000, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at * 1000);

/// The "Classic, 2 pours" plan of the sync dataset.
final _classic = checkRecipePlan(
  RecipePlan([
    _w(RecipeStepKind.bloom, 0, 10, 45),
    _a(RecipeStepKind.swirl, 10),
    _w(RecipeStepKind.pour, 45, 65, 105),
    _w(RecipeStepKind.pour, 75, 95, 100),
    _a(RecipeStepKind.swirl, 100),
    _a(RecipeStepKind.drawdownEnd, 180),
  ]),
);

void main() {
  late FakeBrewClock clock;
  late BrewTimer t;
  var events = <TimerEvent>[];

  BrewTimer timer(RecipePlan plan) {
    final timer = BrewTimer(clock: clock, phases: _phases)..guide = plan;
    addTearDown(timer.dispose);
    return timer;
  }

  /// Runs the fake clock [s] seconds in one-second frames, ticking each.
  void run(int s) {
    for (var i = 0; i < s; i++) {
      clock.advance(const Duration(seconds: 1));
      events.addAll(t.tick());
    }
  }

  /// A tap after [s] seconds of frames.
  T tap<T>(int s, T Function() tap) {
    run(s);
    return tap();
  }

  setUp(() {
    clock = FakeBrewClock();
    events = [];
    t = timer(_classic);
  });

  test('a run records the whole plan from Start and Pause alone', () {
    expect((t.nextAction, t.nextIsBloom), (TimerAction.start, true));
    expect(t.next(), TimerEvent.started);
    expect(
      (t.nextAction, t.showsPause, t.canSkipToPour),
      (TimerAction.pause, false, false),
    );
    run(185);
    expect(t.pause(), TimerEvent.paused);
    final timing = t.toTiming();
    expect(
      timing,
      BrewTiming(
        totalMs: 185000,
        bloomPourEndMs: 10000,
        bloomEndMs: 45000,
        pours: [_p(45000, 65000), _p(75000, 95000)],
      ),
    );
    expect(checkBrewTiming(timing), timing);
    // One strong cue per group: 7 groups, one light cue each.
    expect(events.where((e) => e == TimerEvent.stepDue), hasLength(7));
  });

  test('Next step ends the pour now, shifts the plan and Undo restores it', () {
    t.next();
    expect(tap(55, t.skipStep), TimerEvent.stepSkipped);
    expect(t.guideShiftMs, -10000);
    expect(t.pours, [
      (start: const Duration(seconds: 45), end: const Duration(seconds: 55)),
    ]);
    run(10);
    expect(t.pours.last.start, const Duration(seconds: 65));
    run(3);
    expect(t.undo(), TimerEvent.undone);
    expect((t.guideShiftMs, t.guideFired), (0, 3));
    run(3);
    expect(t.pours, [
      (start: const Duration(seconds: 45), end: const Duration(seconds: 65)),
    ]);
    run(5);
    expect(t.pours.last.start, const Duration(seconds: 75));
    t.pause();
    expect(checkBrewTiming(t.toTiming()), t.toTiming());
  });

  test('Pause holds the plan: the pour is not split and ends on time', () {
    t.next();
    run(50);
    t.pause();
    // Paused mid-pour: the pour shows closed at the total, the timer keeps
    // it open.
    expect(t.marks.pours, [_p(45000, 50000)]);
    expect(t.pours.single.end, isNull);
    expect(checkBrewTiming(t.toTiming()), t.toTiming());
    clock.advance(const Duration(minutes: 5));
    expect(t.resume(), TimerEvent.resumed);
    run(14);
    expect(t.pours.single.end, isNull);
    run(1);
    expect(t.pours.single.end, const Duration(seconds: 65));
  });

  test('a pour that starts at the pause has no length and is dropped', () {
    t.next();
    run(45);
    t.pause();
    final timing = t.toTiming();
    expect(timing.pours, isEmpty);
    expect((timing.totalMs, timing.bloomEndMs), (45000, 45000));
    expect(checkBrewTiming(timing), timing);
  });

  test('coming back late records the planned instants with one cue', () {
    t.next();
    clock.advance(const Duration(seconds: 100));
    expect(t.tick(), [TimerEvent.stepDue]);
    expect(t.tick(), isEmpty);
    expect(t.marks.pours, [_p(45000, 65000), _p(75000, 95000)]);
    expect(
      (t.bloomPourEnd, t.bloomEnd),
      (const Duration(seconds: 10), const Duration(seconds: 45)),
    );
  });

  test('a light cue 3 s before a step, none within 4 s of the one before', () {
    final close = timer(
      checkRecipePlan(
        RecipePlan([
          _a(RecipeStepKind.swirl, 10),
          _a(RecipeStepKind.stir, 12),
          _a(RecipeStepKind.press, 30),
        ]),
      ),
    );
    t = close..next();
    run(6);
    expect(events, isEmpty);
    run(1);
    expect(events, [TimerEvent.stepSoon]);
    run(3);
    expect(events.last, TimerEvent.stepDue);
    run(2);
    // 12 s is 2 s after 10 s: its strong cue only.
    expect(events, [
      TimerEvent.stepSoon,
      TimerEvent.stepDue,
      TimerEvent.stepDue,
    ]);
    run(15);
    expect(events.length, 4);
    run(3);
    expect(events.length, 5);
  });

  test('Undo in a running guided run never takes back Start', () {
    t.next();
    run(150);
    expect(t.canUndo, isFalse);
    expect(t.undo(), isNull);
    expect(t.pours, hasLength(2));
    // A Resume can be taken back.
    t.pause();
    clock.advance(const Duration(seconds: 1));
    t.resume();
    clock.advance(const Duration(seconds: 1));
    expect(t.canUndo, isTrue);
  });

  test('Undo after a detach never restores a hold the manual timer lacks', () {
    t.next();
    run(15);
    t.pause();
    clock.advance(const Duration(seconds: 1));
    t.resume();
    run(1);
    t.pause();
    t.guide = null;
    for (var i = 0; i < 3; i++) {
      clock.advance(const Duration(seconds: 1));
      t.undo();
      if (t.status == TimerStatus.paused) {
        final timing = t.toTiming();
        expect(checkBrewTiming(timing), timing);
      }
    }
  });

  test('changing the plan while paused makes the rest of the run manual', () {
    t.next();
    run(50);
    t.pause();
    t.guide = null;
    clock.advance(const Duration(seconds: 1));
    expect(t.guided, isFalse);
    expect(t.toTiming().pours, [_p(45000, 50000)]);
    expect(t.pours.single.end, const Duration(seconds: 50));
    t.resume();
    expect(t.nextAction, TimerAction.startPour);
    expect(t.tick(), isEmpty);
    expect(() => t.guide = _classic, throwsStateError);
  });

  test('Reset keeps the guide; Next step needs a guided run', () {
    t.next();
    run(20);
    t.pause();
    clock.advance(const Duration(seconds: 1));
    t.reset();
    expect((t.guided, t.guideFired, t.guideShiftMs), (true, 0, 0));
    expect(t.nextIsBloom, isTrue);
    final manual = BrewTimer(clock: clock, phases: _phases)..next();
    clock.advance(const Duration(seconds: 5));
    expect((manual.canSkipStep, manual.skipStep()), (false, null));
    manual.dispose();
  });
}
