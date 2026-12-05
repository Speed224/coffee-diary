import 'package:coffee_diary/core/brew/guide_speech.dart';
import 'package:coffee_diary/core/brew/guided_plan.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:flutter_test/flutter_test.dart';

RecipeStep _w(RecipeStepKind k, int start, int end, double grams) =>
    RecipeStep(k, startMs: start * 1000, endMs: end * 1000, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at * 1000);

final _classic = GuidedPlan(
  checkRecipePlan(
    RecipePlan([
      _w(RecipeStepKind.bloom, 0, 10, 45),
      _a(RecipeStepKind.swirl, 10),
      _w(RecipeStepKind.pour, 45, 65, 105),
      _w(RecipeStepKind.pour, 75, 95, 100),
      _a(RecipeStepKind.swirl, 100),
      _a(RecipeStepKind.drawdownEnd, 180),
    ]),
  ),
);

List<RecipeStepKind> _kinds(({List<RecipeStep> steps, int announced}) r) => [
  for (final s in r.steps) s.kind,
];

void main() {
  ({List<RecipeStep> steps, int announced}) at(
    int ms, {
    int announced = 0,
    int shift = 0,
  }) => guideAnnouncements(
    _classic,
    elapsedMs: ms,
    shiftMs: shift,
    announced: announced,
  );

  test('a step is read 3 s before it starts, once', () {
    // Start: the Blooming is due now, the swirl at 10 s is not.
    expect(_kinds(at(0)), [RecipeStepKind.bloom]);
    expect(at(6999, announced: 1).steps, isEmpty);
    final swirl = at(7000, announced: 1);
    expect(_kinds(swirl), [RecipeStepKind.swirl]);
    expect(swirl.announced, 2);
    // Asked again with the new count: nothing is repeated.
    expect(at(9000, announced: swirl.announced).steps, isEmpty);
  });

  test('steps already due are read at once (resume, skip)', () {
    final r = at(80000, announced: 2);
    expect(_kinds(r), [RecipeStepKind.pour, RecipeStepKind.pour]);
    expect(r.announced, 4);
  });

  test('Next step moves the plan: the shifted time counts', () {
    // The swirl moved 5 s earlier (due at 5 s): read from 2 s, not from 7 s.
    expect(at(1999, announced: 1, shift: -5000).steps, isEmpty);
    expect(_kinds(at(2000, announced: 1, shift: -5000)), [
      RecipeStepKind.swirl,
    ]);
  });

  test('steps within 3 s of the previous are read together', () {
    final plan = GuidedPlan(
      checkRecipePlan(
        RecipePlan([
          _w(RecipeStepKind.pour, 0, 10, 100),
          _a(RecipeStepKind.swirl, 20),
          const RecipeStep(RecipeStepKind.note, startMs: 22000, text: 'Tilt'),
          _a(RecipeStepKind.drawdownEnd, 60),
        ]),
      ),
    );
    final r = guideAnnouncements(
      plan,
      elapsedMs: 17000,
      shiftMs: 0,
      announced: 1,
    );
    expect(r.steps.map((s) => s.kind), [
      RecipeStepKind.swirl,
      RecipeStepKind.note,
    ]);
    expect(r.announced, 3);
  });
}
