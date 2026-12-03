import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/brew/pour_grams.dart';
import 'package:coffee_diary/core/brew/pour_grams_fields.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

// Grams per pour on the brew form (ADR-0047): the recipe plan pre-fills them,
// the water follows their sum while empty or filled by the form, and a
// different typed water only gets a hint.
void main() {
  Finder gramsField(int i) => find.descendant(
    of: find.byType(PourGramsField).at(i),
    matching: find.byType(TextField),
  );
  String gramsText(WidgetTester tester, int i) =>
      tester.widget<TextField>(gramsField(i)).controller!.text;

  Future<void> typeGrams(WidgetTester tester, int i, String text) async {
    await tester.ensureVisible(gramsField(i));
    await tester.enterText(gramsField(i), text);
    await tester.pump();
  }

  testWidgets('plan pre-fills, the water follows the sum, a typed water '
      'only gets a hint', (tester) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) => fx.recipe(
        'method:v60',
        name: 'Three pours',
        dose: 15,
        plan: const PourPlan(bloomGrams: 40, pours: [100, 100]),
      ),
    );
    await rig.openNewBrew();
    await rig.pick('Recipe', 'Three pours');
    expect(find.byType(PourGramsField), findsNothing, reason: 'after timer');
    await rig.runV60(
      pours: const [
        (Duration(seconds: 5), Duration(seconds: 20)),
        (Duration(seconds: 5), Duration(seconds: 20)),
        (Duration(seconds: 5), Duration(seconds: 20)),
      ],
    );
    await tester.pumpAndSettle();

    // Bloom water, then three pours; the third was not planned.
    expect(find.byType(PourGramsField), findsNWidgets(4));
    expect(
      [for (var i = 0; i < 4; i++) gramsText(tester, i)],
      ['40', '100', '100', ''],
    );
    expect(rig.fieldText('Water grams'), isEmpty, reason: 'a part is missing');

    await typeGrams(tester, 3, '60');
    expect(rig.fieldText('Water grams'), '300');
    expect(find.text('300 g'), findsOneWidget, reason: 'total poured');

    // Still the form's own value: it follows the pours.
    await typeGrams(tester, 1, '90');
    expect(rig.fieldText('Water grams'), '290');

    // A typed water is never overwritten; it gets the hint instead.
    await rig.type('Water grams', '295');
    await tester.pump();
    expect(find.text('Pours add up to 290 g'), findsOneWidget);
    await typeGrams(tester, 2, '105');
    expect(rig.fieldText('Water grams'), '295');
    expect(find.text('Pours add up to 295 g'), findsNothing);

    await rig.save();
    final brew = await rig.onlyBrew();
    expect(brew.waterGrams, 295);
    expect(brew.bloomPourGrams, 40);
    expect([for (final p in brew.pours) p.grams], [90, 105, 60]);
  });

  /// A V60 brew on a 40 + 100 + 100 plan, paused after two pours.
  Future<BrewRig> pausedOnPlan(WidgetTester tester) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) => fx.recipe(
        'method:v60',
        name: 'Two pours',
        dose: 15,
        plan: const PourPlan(bloomGrams: 40, pours: [100, 100]),
      ),
    );
    await rig.openNewBrew();
    await rig.pick('Recipe', 'Two pours');
    await rig.runV60();
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('plan covers every pour: water filled at pause', (tester) async {
    final rig = await pausedOnPlan(tester);
    expect(find.text('240 g'), findsOneWidget, reason: 'total poured');
    expect(rig.fieldText('Water grams'), '240');
    await rig.save();
    expect((await rig.onlyBrew()).waterGrams, 240);
  });

  testWidgets('undo a pour: the self-filled water follows', (tester) async {
    final rig = await pausedOnPlan(tester);
    // Undo the pause and the second pour, pause again: 40 + 100.
    for (var i = 0; i < 3; i++) {
      await rig.tapTimer('Undo last tap');
    }
    await rig.tapTimer('Pause');
    await tester.pumpAndSettle();
    expect(find.byType(PourGramsField), findsNWidgets(2));
    expect(rig.fieldText('Water grams'), '140');

    await rig.save();
    final brew = await rig.onlyBrew();
    expect(brew.waterGrams, 140);
    expect([for (final p in brew.pours) p.grams], [100]);
  });

  testWidgets('reset: the grams go back to the plan, the self-filled water '
      'is cleared', (tester) async {
    final rig = await pausedOnPlan(tester);
    await typeGrams(tester, 1, '90');
    expect(rig.fieldText('Water grams'), '230');

    await rig.tapTimer('Reset timer');
    expect(
      find.textContaining('grams go back to the recipe plan'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Reset timer'));
    await tester.pumpAndSettle();
    expect(rig.fieldText('Water grams'), isEmpty);

    await rig.runV60();
    await tester.pumpAndSettle();
    expect(gramsText(tester, 1), '100');
    expect(rig.fieldText('Water grams'), '240');
  });

  testWidgets('recipe A then B loads B\'s plan; typed grams win', (
    tester,
  ) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        await fx.recipe(
          'method:v60',
          name: 'Plan A',
          dose: 15,
          plan: const PourPlan(bloomGrams: 40, pours: [100, 100]),
        );
        await fx.recipe(
          'method:v60',
          name: 'Plan B',
          dose: 15,
          plan: const PourPlan(bloomGrams: 50, pours: [120, 80]),
        );
      },
    );
    await rig.openNewBrew();
    await rig.pick('Recipe', 'Plan A');
    await rig.pick('Recipe', 'Plan B');
    await rig.runV60();
    await tester.pumpAndSettle();
    List<String> grams() => [for (var i = 0; i < 3; i++) gramsText(tester, i)];
    expect(grams(), ['50', '120', '80']);

    await typeGrams(tester, 1, '125');
    await rig.pick('Recipe', 'Plan A');
    expect(grams(), ['50', '125', '80'], reason: 'typed grams win');
  });

  testWidgets('an empty cup gets an estimate (2 g/g, then the user\'s own '
      'average); the detail shows what the grounds kept', (tester) async {
    final rig = await BrewRig.pump(tester);
    await rig.openNewBrew();
    await rig.type('Dose', '18');
    await rig.type('Water grams', '260');
    expect(find.text('≈ 224 g'), findsOneWidget);
    await rig.type('Coffee in cup', '225');
    expect(find.textContaining('≈'), findsNothing);
    await rig.save();
    await goTo(tester, AppRoutes.brew((await rig.onlyBrew()).id));
    expect(
      find.text('Retained by the grounds: 35 g (1.9 g per g)'),
      findsOneWidget,
    );
  });

  testWidgets('three earlier brews of the method set the estimate', (
    tester,
  ) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        for (final cup in [210.0, 215.0, 220.0]) {
          await fx.brew(null, 18, water: 260, beverage: cup);
        }
        // Another method does not count.
        await fx.brew(
          null,
          18,
          methodId: 'method:chemex',
          water: 260,
          beverage: 100,
        );
      },
    );
    await rig.openNewBrew();
    await rig.pick('Method', 'V60');
    await rig.type('Dose', '20');
    await rig.type('Water grams', '300');
    // Average 2.5 g/g: 300 − 2.5 × 20.
    expect(find.text('≈ 250 g'), findsOneWidget);
  });
}
