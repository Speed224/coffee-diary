import 'package:coffee_diary/core/ui/split_bar.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';

// R20: the brew form with a blend (spec r20-blend-ratio §3.3, AC3-AC8).
void main() {
  late String etiopia;
  late String brasile;
  Future<void> seed(Fixtures fx) async {
    etiopia = await fx.lot(await fx.coffee(name: 'Etiopia'), weight: 250);
    brasile = await fx.lot(await fx.coffee(name: 'Brasile'), weight: 250);
  }

  Finder grams(int i) => find.widgetWithText(TextFormField, 'Grams').at(i);

  Future<void> typeGrams(WidgetTester tester, int i, String text) async {
    await tester.enterText(grams(i), text);
    await tester.pump();
  }

  Future<void> addCoffee(BrewRig rig, String name) async {
    await tapAndSettle(rig.tester, find.text('Add a coffee to the blend'));
    await tapAndSettle(
      rig.tester,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining(name),
      ),
    );
  }

  testWidgets('add, sum, read-only Dose, bar, ratio, remove', (tester) async {
    final rig = await BrewRig.pump(tester, seed: seed);
    await rig.openNewBrew();
    await rig.pick('Coffee', 'Etiopia');
    await rig.type('Dose', '10');
    await rig.type('Water grams', '150');
    expect(find.byType(SplitBar), findsNothing);
    expect(find.text('1:15'), findsOneWidget);
    expect(find.text('Add a coffee to the blend'), findsOneWidget);

    await addCoffee(rig, 'Brasile');
    // The first row took the typed Dose; the new row is empty.
    expect(grams(0), findsOneWidget);
    expect(tester.widget<TextFormField>(grams(0)).controller!.text, '10');
    expect(find.byTooltip('Remove from the blend'), findsNWidgets(2));
    expect(find.widgetWithText(TextFormField, 'Dose'), findsNothing);
    expect(rig.fieldText('Dose · sum'), '10');
    // Only one part has grams: nothing is drawn until a second one does.
    expect(find.textContaining(' %'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SplitBar),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );

    await typeGrams(tester, 1, '5');
    expect(find.byType(SplitBar), findsOneWidget);
    expect(rig.fieldText('Dose · sum'), '15');
    expect(find.text('Etiopia 67 %'), findsOneWidget);
    expect(find.text('Brasile 33 %'), findsOneWidget);
    expect(find.text('1:10'), findsOneWidget, reason: '150 g on 15 g');
    final sum = tester.widget<EditableText>(
      find.descendant(
        of: fieldOf('Dose · sum'),
        matching: find.byType(EditableText),
      ),
    );
    expect(sum.readOnly, isTrue);

    await typeGrams(tester, 1, '20');
    expect(rig.fieldText('Dose · sum'), '30');
    expect(find.text('Etiopia 33 %'), findsOneWidget);
    expect(find.text('1:5'), findsOneWidget);

    // Remove the first row: back to one coffee, Dose editable with its grams.
    await tapAndSettle(tester, find.byTooltip('Remove from the blend').first);
    expect(find.byType(SplitBar), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Grams'), findsNothing);
    expect(find.byTooltip('Remove from the blend'), findsNothing);
    expect(rig.fieldText('Dose'), '20');
    expect(rig.inPicker('Coffee', 'Brasile', partial: true), findsOneWidget);
    await rig.type('Dose', '18');
    expect(rig.fieldText('Dose'), '18');
    expect(tester.takeException(), isNull);
  });

  testWidgets('save writes the parts and Dose = sum; edit loads both', (
    tester,
  ) async {
    final rig = await BrewRig.pump(tester, seed: seed);
    await rig.openNewBrew();
    await rig.pick('Coffee', 'Etiopia');
    await rig.type('Dose', '10');
    await addCoffee(rig, 'Brasile');
    await typeGrams(tester, 1, '5');
    await endEditing(tester);
    await rig.save();

    final brew = await rig.onlyBrew();
    expect(brew.doseGrams, 15);
    final parts = await (rig.db.select(
      rig.db.brewLots,
    )..orderBy([(t) => OrderingTerm.asc(t.position)])).get();
    expect(
      [for (final p in parts) (p.lotId, p.grams, p.position)],
      [(etiopia, 10.0, 0), (brasile, 5.0, 1)],
    );

    // Edit: both parts come back; change one and save.
    await tapText(tester, 'Etiopia + Brasile');
    await appBarAction(tester, 'Edit');
    expect(tester.widget<TextFormField>(grams(0)).controller!.text, '10');
    expect(tester.widget<TextFormField>(grams(1)).controller!.text, '5');
    expect(rig.fieldText('Dose · sum'), '15');
    expect(find.text('Etiopia 67 %'), findsOneWidget);
    await typeGrams(tester, 1, '10');
    await endEditing(tester);
    await rig.save();
    expect((await rig.onlyBrew()).doseGrams, 20);
    final after = await rig.db.select(rig.db.brewLots).get();
    expect(after.map((p) => p.grams), unorderedEquals([10.0, 10.0]));
  });
}
