import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';

const _bloomPours = TimerPhases(bloom: true, pours: true);
const _pours = TimerPhases(pours: true);
const _p = PourInterval.new;

void main() {
  late FakeBrewClock clock;

  BrewTimer timer([TimerPhases p = const TimerPhases()]) =>
      BrewTimer(clock: clock, phases: p);

  /// Waits [s] seconds on the fake clock (past the tap guard).
  void wait(int s) => clock.advance(Duration(seconds: s));

  setUp(() => clock = FakeBrewClock());

  test('bloom method: flower, end water, end bloom, then start/end pours '
      'until Pause', () {
    final t = timer(_bloomPours);
    final steps = <(TimerAction?, bool)>[];
    void tap(int after) {
      wait(after);
      steps.add((t.nextAction, t.nextIsBloom));
      t.next();
    }

    tap(0); // start: bloom water opens
    tap(10); // end pour (bloom water)
    tap(30); // end bloom
    tap(5); // start pour 1
    tap(20); // end pour 1
    tap(10); // start pour 2
    tap(25); // end pour 2
    expect(steps, [
      (TimerAction.start, true),
      (TimerAction.endPour, true),
      (TimerAction.endBloom, true),
      (TimerAction.startPour, false),
      (TimerAction.endPour, false),
      (TimerAction.startPour, false),
      (TimerAction.endPour, false),
    ]);
    expect(t.showsPause, isTrue);
    wait(40);
    expect(t.pause(), TimerEvent.paused);
    expect(t.nextAction, isNull);
    final timing = t.toTiming();
    expect(
      timing,
      const BrewTiming(
        totalMs: 140000,
        bloomPourEndMs: 10000,
        bloomEndMs: 40000,
        pours: [PourInterval(45000, 65000), PourInterval(75000, 100000)],
      ),
    );
    expect(checkBrewTiming(timing), timing);
  });

  test('pours without bloom: play also opens pour 1 at 0', () {
    final t = timer(_pours);
    expect((t.nextAction, t.nextIsBloom), (TimerAction.start, false));
    expect(t.next(), TimerEvent.started);
    expect(t.nextAction, TimerAction.endPour);
    wait(20);
    expect(t.next(), TimerEvent.pourEnded);
    wait(5);
    expect(t.next(), TimerEvent.pourStarted);
    wait(5);
    t.pause();
    expect(t.toTiming().pours, [_p(0, 20000), _p(25000, 30000)]);
  });

  test('no pours: play, then the big button is Pause, then Save', () {
    final t = timer();
    t.next();
    expect((t.nextAction, t.showsPause), (TimerAction.pause, false));
    wait(28);
    expect(t.next(), TimerEvent.paused);
    expect((t.nextAction, t.canResume), (null, true));
    expect(t.toTiming(), const BrewTiming(totalMs: 28000));
  });

  group('auto-close', () {
    test('skip-ahead while the bloom is open closes it and starts a pour; '
        'one undo takes both back', () {
      final t = timer(_bloomPours)..next();
      // Not during the bloom water.
      expect(t.canSkipToPour, isFalse);
      wait(10);
      t.next(); // end of the bloom water
      expect((t.nextAction, t.canSkipToPour), (TimerAction.endBloom, true));
      wait(20);
      expect(t.startPour(), TimerEvent.pourStarted);
      expect(t.marks.bloomEndMs, 30000);
      expect(t.marks.pours, [_p(30000)]);
      wait(1);
      t.undo();
      expect(t.marks.bloomEndMs, isNull);
      expect(t.marks.pours, isEmpty);
      expect(t.nextAction, TimerAction.endBloom);
    });

    test('skip-ahead while a pour is open closes it at the same instant; '
        'one undo takes both back', () {
      final t = timer(_pours)..next();
      expect((t.nextAction, t.canSkipToPour), (TimerAction.endPour, true));
      wait(15);
      expect(t.startPour(), TimerEvent.pourStarted);
      expect(t.marks.pours, [_p(0, 15000), _p(15000)]);
      wait(1);
      t.undo();
      expect(t.marks.pours, [_p(0)]);
      // No skip without pours, nor once paused.
      expect(timer().canSkipToPour, isFalse);
      wait(1);
      t.pause();
      expect(t.canSkipToPour, isFalse);
    });

    test('pause closes an open bloom or pour at the pause instant', () {
      final t = timer(_bloomPours)..next();
      wait(8);
      t.pause();
      expect(
        t.toTiming(),
        const BrewTiming(totalMs: 8000, bloomPourEndMs: 8000, bloomEndMs: 8000),
      );
      final u = timer(_pours)..next();
      wait(9);
      u.pause();
      expect(u.toTiming().pours, [_p(0, 9000)]);
      expect(() => checkBrewTiming(u.toTiming()), returnsNormally);
    });
  });

  test('pause and resume: the paused time is not counted', () {
    final t = timer(_pours)..next();
    final started = t.startedAt;
    wait(20);
    t.pause();
    wait(300);
    expect(t.elapsed(), const Duration(seconds: 20));
    expect(t.resume(), TimerEvent.resumed);
    expect(t.startedAt, started);
    wait(10);
    expect(t.elapsed(), const Duration(seconds: 30));
    t.next(); // start pour 2
    wait(5);
    t.pause();
    expect(t.toTiming().totalMs, 35000);
    expect(t.toTiming().pours, [_p(0, 20000), _p(30000, 35000)]);
  });

  group('undo', () {
    test('takes back a mark, then the start', () {
      final t = timer(_bloomPours)..next();
      wait(10);
      t.next(); // end bloom water
      wait(1);
      expect(t.undo(), TimerEvent.undone);
      expect((t.bloomPourEnd, t.nextAction), (null, TimerAction.endPour));
      wait(1);
      t.undo();
      expect(
        (t.status, t.startedAt, t.canUndo),
        (TimerStatus.idle, null, false),
      );
    });

    test('undo of Pause continues as if it never happened', () {
      final t = timer(_pours)..next();
      wait(20);
      t.pause();
      wait(30);
      t.undo();
      expect(t.status, TimerStatus.running);
      expect(t.elapsed(), const Duration(seconds: 50));
      expect(t.marks.pours, [_p(0)]);
    });

    test('a tap inside the 500 ms guard is ignored', () {
      final t = timer(_pours)..next();
      clock.advance(const Duration(milliseconds: 499));
      expect((t.undo(), t.next(), t.pause()), (null, null, null));
      clock.advance(const Duration(milliseconds: 1));
      expect(t.next(), TimerEvent.pourEnded);
    });
  });

  test('reset (only while paused) clears time, marks and the undo history', () {
    final t = timer(_bloomPours)..next();
    wait(10);
    t.next();
    wait(10);
    expect((t.canReset, t.reset()), (false, null));
    t.pause();
    wait(1);
    expect(t.reset(), TimerEvent.reset);
    expect(
      (t.status, t.elapsed(), t.marks, t.canUndo, t.canReset),
      (TimerStatus.idle, Duration.zero, const BrewTiming(), false, false),
    );
    expect(t.nextAction, TimerAction.start);
  });

  test('loaded times are paused, not resumable, with nothing to undo', () {
    const timing = BrewTiming(
      totalMs: 120000,
      bloomPourEndMs: 10000,
      bloomEndMs: 30000,
      pours: [PourInterval(30000, 60000), PourInterval(90000)],
    );
    final t = BrewTimer(clock: clock, phases: _bloomPours, initial: timing);
    expect(
      (t.status, t.canResume, t.canUndo, t.canReset, t.startedAt),
      (TimerStatus.paused, false, false, true, null),
    );
    expect(t.resume(), isNull);
    expect(t.toTiming(), timing);
    t.load(const BrewTiming());
    expect(t.status, TimerStatus.idle);
  });

  test('phases cannot change while running', () {
    final t = timer(_pours)..next();
    expect(() => t.phases = _bloomPours, throwsStateError);
    expect(() => t.toTiming(), throwsStateError);
  });
}
