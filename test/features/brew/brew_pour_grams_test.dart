import 'package:coffee_diary/core/brew/pour_grams.dart';
import 'package:coffee_diary/core/brew/pour_grams_fields.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';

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
}
