import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/guided_plan.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:flutter_test/flutter_test.dart';

RecipeStep _step(RecipeStepKind kind, int start, {int? end, double? grams}) =>
    RecipeStep(
      kind,
      startMs: start * 1000,
      endMs: end == null ? null : end * 1000,
      grams: grams,
    );

/// The "Classic, 2 pours" dataset plan.
final _classic = GuidedPlan(
  checkRecipePlan(
    RecipePlan([
      _step(RecipeStepKind.bloom, 0, end: 10, grams: 45),
      _step(RecipeStepKind.swirl, 10),
      _step(RecipeStepKind.pour, 45, end: 65, grams: 105),
      _step(RecipeStepKind.pour, 75, end: 95, grams: 100),
      _step(RecipeStepKind.swirl, 100),
      _step(RecipeStepKind.drawdownEnd, 180),
    ]),
  ),
);

GuideProgress _at(int s, int fired, {int shift = 0}) => guideProgress(
  _classic,
  elapsedMs: s * 1000,
  shiftMs: shift * 1000,
  fired: fired,
);

void main() {
  test('events are sorted, grouped by time, and Start opens the Blooming', () {
    expect(
      [for (final e in _classic.events) (e.kind, e.atMs ~/ 1000)],
      [
        (GuideEventKind.bloomPourEnd, 10),
        (GuideEventKind.action, 10),
        (GuideEventKind.pourStart, 45),
        (GuideEventKind.pourEnd, 65),
        (GuideEventKind.pourStart, 75),
        (GuideEventKind.pourEnd, 95),
        (GuideEventKind.action, 100),
        (GuideEventKind.end, 180),
      ],
    );
    expect(_classic.groupEnd(0), 2);
    expect(_classic.groupEnd(2), 3);
    expect(_classic.startsWithBloom, isTrue);
    expect(_classic.startsWithPour, isFalse);
    expect(_classic.endMs, 180000);
  });

  test('a pour end sorts before the next start at the same time', () {
    final g = GuidedPlan(
      checkRecipePlan(
        RecipePlan([
          _step(RecipeStepKind.pour, 30, end: 40, grams: 50),
          _step(RecipeStepKind.pour, 0, end: 30, grams: 50),
        ]),
      ),
    );
    expect(
      [for (final e in g.events) e.kind],
      [
        GuideEventKind.pourEnd,
        GuideEventKind.pourStart,
        GuideEventKind.pourEnd,
      ],
    );
    expect(g.startsWithPour, isTrue);
  });

  test('Blooming water: estimate, total and the next step', () {
    final p = _at(5, 0);
    expect(p.phase, GuidePhase.bloomWater);
    expect((p.untilMs, p.progress, p.pouredEstimate), (10000, 0.5, 22.5));
    expect((p.runningTotal, p.planTotal), (22.5, 250));
    expect(p.next!.step.kind, RecipeStepKind.swirl);
    expect(p.next!.waitsBefore, isFalse);
  });

  test('Blooming rest, with the action card for 5 s only', () {
    final fresh = _at(12, 2);
    expect(fresh.phase, GuidePhase.bloomRest);
    expect(fresh.action?.kind, RecipeStepKind.swirl);
    final later = _at(30, 2);
    expect(later.action, isNull);
    expect(later.untilMs, 45000);
    expect((later.next!.pour, later.next!.step.grams), (1, 105));
    expect(later.next!.waitsBefore, isFalse);
    expect(later.runningTotal, 45);
  });

  test('pour 1 at 0:55 is half poured; pour 2 waits', () {
    final p = _at(55, 3);
    expect(p.phase, GuidePhase.pour);
    expect((p.pourNumber, p.pourCount, p.untilMs), (1, 2, 65000));
    expect((p.pouredEstimate, p.runningTotal), (52.5, 97.5));
    expect((p.next!.pour, p.next!.atMs, p.next!.waitsBefore), (2, 75000, true));
  });

  test('previous step and the steps to come, with their waits', () {
    final start = _at(5, 0);
    expect(start.previous, isNull);
    expect(
      [for (final n in start.upcoming) n.step.kind],
      [
        RecipeStepKind.swirl,
        RecipeStepKind.pour,
        RecipeStepKind.pour,
        RecipeStepKind.swirl,
        RecipeStepKind.drawdownEnd,
      ],
    );
    final pour1 = _at(55, 3);
    expect(pour1.previous!.step.kind, RecipeStepKind.swirl);
    // Pour 2 waits for pour 1's end; the swirl at 1:40 follows pour 2's end.
    expect(
      [for (final n in pour1.upcoming) (n.atMs ~/ 1000, n.waitsBefore)],
      [(75, true), (100, true), (180, true)],
    );
    final gap = _at(70, 4);
    expect(
      (gap.previous!.step.kind, gap.previous!.pour),
      (RecipeStepKind.pour, 1),
    );
    expect(_at(190, 8).upcoming, isEmpty);
    // Every step done, newest first (the Blooming, then the swirl, are older).
    final late = _at(120, 7);
    expect(
      [for (final d in late.done) d.step.kind],
      [
        RecipeStepKind.swirl,
        RecipeStepKind.pour,
        RecipeStepKind.pour,
        RecipeStepKind.swirl,
        RecipeStepKind.bloom,
      ],
    );
    expect(_at(5, 0).done, isEmpty);
  });

  test('an action inside a pour does not make the next pour wait', () {
    final g = GuidedPlan(
      checkRecipePlan(
        RecipePlan([
          _step(RecipeStepKind.pour, 0, end: 20, grams: 50),
          _step(RecipeStepKind.swirl, 10),
          _step(RecipeStepKind.pour, 20, end: 40, grams: 50),
          _step(RecipeStepKind.drawdownEnd, 90),
        ]),
      ),
    );
    final p = guideProgress(g, elapsedMs: 5000, shiftMs: 0, fired: 0);
    expect([for (final n in p.upcoming) n.waitsBefore], [false, false, true]);
  });

  test('gap, drawdown and over', () {
    final gap = _at(70, 4);
    expect(
      (gap.phase, gap.untilMs, gap.pouredEstimate),
      (GuidePhase.wait, 75000, null),
    );
    expect(gap.runningTotal, 150);
    final drawdown = _at(120, 7);
    expect(drawdown.phase, GuidePhase.drawdown);
    expect(drawdown.next!.step.kind, RecipeStepKind.drawdownEnd);
    final over = _at(190, 8);
    expect(
      (over.phase, over.overMs, over.next),
      (GuidePhase.over, 10000, null),
    );
    expect(over.runningTotal, 250);
  });

  test('a shift moves the pending times only', () {
    final p = _at(56, 3, shift: -10);
    expect(p.phase, GuidePhase.pour);
    expect(p.untilMs, 55000);
    expect(p.next!.atMs, 65000);
  });

  test('a pour at 0:00 without Blooming is open from Start', () {
    final g = GuidedPlan(
      checkRecipePlan(
        RecipePlan([
          _step(RecipeStepKind.pour, 0, end: 20, grams: 60),
          _step(RecipeStepKind.drawdownEnd, 60),
        ]),
      ),
    );
    final p = guideProgress(g, elapsedMs: 10000, shiftMs: 0, fired: 0);
    expect((p.phase, p.pourNumber, p.pouredEstimate), (GuidePhase.pour, 1, 30));
  });

  test('the strip timing mixes recorded marks and the shifted plan', () {
    final t = guidedStripTiming(
      _classic,
      const BrewTiming(
        bloomPourEndMs: 10000,
        pours: [PourInterval(45000, 55000)],
      ),
      shiftMs: -10000,
      elapsedMs: 56000,
    );
    expect(t.totalMs, 170000);
    expect(t.bloomEndMs, 45000);
    expect(t.pours, const [
      PourInterval(45000, 55000),
      PourInterval(65000, 85000),
    ]);
  });
}
