import 'package:flutter_test/flutter_test.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

// R19: the cup's TDS and the computed extraction yield.
void main() {
  testWidgets('detail and diary show the TDS and the extraction yield', (
    tester,
  ) async {
    await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
        await fx.brew(lot, 18, water: 300, beverage: 270, tds: 1.4);
      },
    );
    expect(find.textContaining('EY 21.0 %'), findsOneWidget);
    await tapText(tester, 'Kenya');
    expect(find.text('1.4 %'), findsOneWidget);
    expect(find.text('21.0 % · ideal 18–22 %'), findsOneWidget);
  });

  testWidgets('form: live helper, needs-cup hint, TDS saved', (tester) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
        await fx.brew(lot, 18, water: 300);
      },
    );
    await tapText(tester, 'Kenya');
    await appBarAction(tester, 'Edit');
    await typeInto(tester, 'TDS', '1.4');
    expect(
      find.text('Enter Coffee in cup to calculate the extraction'),
      findsOneWidget,
    );
    await typeInto(tester, 'Coffee in cup', '270');
    expect(find.text('21.0 % · ideal 18–22 %'), findsOneWidget);
    await rig.save();
    final brew = (await rig.brews()).single;
    expect((brew.tdsPercent, brew.beverageGrams), (1.4, 270));
  });
}
