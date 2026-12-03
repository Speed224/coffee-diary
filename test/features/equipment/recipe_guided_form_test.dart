import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/ui/recipe_step_icon.dart';
import 'package:coffee_diary/features/equipment/ui/recipe_plan_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/pump_app.dart';

Future<void> _addStep(WidgetTester tester, String kind) async {
  await tester.ensureVisible(find.byTooltip('Add step'));
  await tapAndSettle(tester, find.byTooltip('Add step'));
  await tapAndSettle(tester, find.text(kind).last);
  // The step sheet opened on the new entry; close it by dismissing.
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

void main() {
  test('plan controller: defaults, toggling keeps entries, rules', () {
    final c = RecipePlanController(locale: 'en')
      ..load(legacyRecipePlan(40, [100, 60]));
    expect(c.guided, isFalse);
    c.setGuided(true);
    expect(
      [for (final s in c.toPlan().steps) (s.startMs, s.endMs)],
      [(0, 10000), (45000, 65000), (75000, 95000)],
    );
    final drawdown = c.add(RecipeStepKind.drawdownEnd);
    expect(drawdown.startMs, 155000);
    expect(c.addable(), isNot(contains(RecipeStepKind.drawdownEnd)));
    c.setGuided(false);
    c.setGuided(true);
    expect(c.toPlan().steps.length, 4);
    c.setGuided(false);
    expect(c.toPlan(), legacyRecipePlan(40, [100, 60]));

    c
      ..setGuided(true)
      ..stepEntries[2].start.text = '0:30';
    expect(c.problems().values, [RecipeStepProblem.overlap]);
    c.fields = {BrewField.bloom};
    expect(c.problems(), isEmpty, reason: 'hidden pours are not checked');
    expect(c.toPlan().steps.map((s) => s.kind), [
      RecipeStepKind.bloom,
      RecipeStepKind.drawdownEnd,
    ]);
    c.dispose();
  });

  testWidgets('guided V60 recipe: add steps, save, reload, switch off', (
    tester,
  ) async {
    useTallView(tester);
    final db = await pumpCoffeeDiary(tester);
    await goTo(tester, AppRoutes.recipeNew());
    await typeInto(tester, 'Name', 'Guided');
    await typeInto(tester, 'Dose', '15');
    await tester.ensureVisible(find.text('Guided recipe'));
    await tapAndSettle(tester, find.text('Guided recipe'));
    await _addStep(tester, 'Blooming');
    await _addStep(tester, 'Pour');
    await _addStep(tester, 'Swirl');
    await _addStep(tester, 'Drawdown ends');
    expect(find.text('Drawdown ends'), findsOneWidget);
    expect(find.text('Pour 1'), findsOneWidget);
    expect(find.byTooltip('Add step'), findsOneWidget);

    // Blooming 0:00-0:10 with 45 g, typed in its sheet.
    await tapAndSettle(tester, find.text('Blooming'));
    await tester.enterText(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextFormField),
          )
          .last,
      '45',
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('45 g'), findsOneWidget);

    await tapSave(tester);
    final recipe = (await db.select(db.recipes).get()).single;
    expect(recipe.plan.isGuided, isTrue);
    expect(recipe.plan.steps.map((s) => s.kind), [
      RecipeStepKind.bloom,
      RecipeStepKind.pour,
      RecipeStepKind.swirl,
      RecipeStepKind.drawdownEnd,
    ]);
    expect(recipe.plan.steps.first.grams, 45);

    // Reload keeps the steps; switched off, only the water with grams stays.
    await goTo(tester, AppRoutes.recipeEdit(recipe.id));
    expect(find.text('Swirl'), findsOneWidget);
    await tester.ensureVisible(find.text('Guided recipe'));
    await tapAndSettle(tester, find.text('Guided recipe'));
    await typeInto(tester, 'Pour 1', '100');
    await tapSave(tester);
    final off = (await db.select(db.recipes).get()).single.plan;
    expect(off, legacyRecipePlan(45, [100]));
  });

  testWidgets('step sheet on a phone: end before start and a blank note are '
      'refused with errors', (tester) async {
    usePhoneView(tester);
    await pumpCoffeeDiary(tester);
    await goTo(tester, AppRoutes.recipeNew());
    await typeInto(tester, 'Name', 'Phone');
    await typeInto(tester, 'Dose', '15');
    await tester.ensureVisible(find.text('Guided recipe'));
    await tapAndSettle(tester, find.text('Guided recipe'));
    await _addStep(tester, 'Pour');
    await _addStep(tester, 'Note');

    // Pour 1 defaults to 0:00-0:20; an end of 0:00 is not after the start.
    await tapAndSettle(tester, find.text('Pour 1'));
    await typeInto(tester, 'End', '000');
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Must end after it starts'),
      ),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byIcon(RecipeStepKind.note.icon).last);
    await typeInto(tester, 'Text', 'x');
    await typeInto(tester, 'Text', '');
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Required'),
      ),
      findsOneWidget,
    );
  });
}
