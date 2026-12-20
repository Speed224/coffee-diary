import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

// R19: "Brew again" opens the form with the values of an earlier brew.
void main() {
  testWidgets('the detail icon opens a copied, untouched form', (tester) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
        await fx.brew(
          lot,
          18,
          water: 300,
          beverage: 270,
          tds: 1.4,
          tempC: 94,
          grindSetting: '15',
          notes: 'bright',
        );
      },
    );
    await tapText(tester, 'Kenya');
    // Brew again lives in the menu; the app-bar icon is Suggestions (R22).
    await tapAndSettle(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Brew again');
    expect(find.text('Values copied from the brew of Kenya'), findsOneWidget);
    expect(find.text('Brew again'), findsNothing);
    expect(fieldOf('Dose').evaluate(), isNotEmpty);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('bright'), findsNothing);
    expect(find.text('1.4'), findsNothing);
    // Untouched: leaving asks nothing.
    await goBack(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(await rig.brews(), hasLength(1));

    // Brew again lives in the menu; the app-bar icon is Suggestions (R22).
    await tapAndSettle(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Brew again');
    await rig.save();
    final brews = await rig.brews();
    expect(brews, hasLength(2));
    final copy = brews.firstWhere((b) => b.notes == null);
    expect((copy.doseGrams, copy.waterGrams, copy.tdsPercent), (18, 300, null));
    expect(copy.grindSetting, '15');
  });

  testWidgets('the diary menu has the same entry', (tester) async {
    await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
        await fx.brew(lot, 18, water: 300);
      },
    );
    await rowAction(tester, 'Kenya', 'Brew again');
    expect(find.text('Values copied from the brew of Kenya'), findsOneWidget);
    await typeInto(tester, 'Dose', '19');
    await goBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
  });
}
