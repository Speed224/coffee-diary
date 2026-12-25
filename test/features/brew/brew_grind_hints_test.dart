import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

// R19 (A): chips with the grinds used before with this coffee and grinder.
void main() {
  testWidgets('chips show the average score; a tap fills the setting', (
    tester,
  ) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'), weight: 5000);
        final grinder = await fx.grinder(name: 'Niche');
        for (final (setting, score, day) in [
          ('15', 8, 1),
          ('15', 7, 2),
          ('22', null, 3),
        ]) {
          final id = await fx.brew(
            lot,
            18,
            grinderId: grinder,
            grindSetting: setting,
            brewedAt: DateTime.utc(2026, 3, day),
          );
          if (score != null) await fx.rating(id, score);
        }
      },
    );
    await rig.openNewBrew();
    expect(find.text('Used with this coffee'), findsNothing);
    await tapPicker(tester, 'Grinder');
    await tapText(tester, 'Niche');
    expect(find.text('Used with this coffee'), findsOneWidget);
    expect(find.text('15 · 7.5/10'), findsOneWidget);
    await tapAndSettle(tester, find.text('15 · 7.5/10'));
    expect(
      tester.widget<TextFormField>(fieldOf('Grind setting')).controller?.text,
      '15',
    );
    await rig.type('Dose', '18');
    expect(find.text('Used with this coffee'), findsOneWidget);
    await rig.save();
    final saved = (await rig.brews()).reduce(
      (a, b) => a.brewedAt.isAfter(b.brewedAt) ? a : b,
    );
    expect(saved.grindSetting, '15');
  });

  testWidgets('a chip shows the dial text of a ready-made grinder', (
    tester,
  ) async {
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'), weight: 5000);
        final grinder = await fx.grinder(
          name: 'C5 ESP Pro',
          clickMin: 0,
          clickMax: 150,
          clickStep: 1,
          clicksPerNumber: 5,
          clicksPerTurn: 50,
        );
        final id = await fx.brew(
          lot,
          18,
          grinderId: grinder,
          grindClicks: 30,
          brewedAt: DateTime.utc(2026, 3),
        );
        await fx.rating(id, 8);
      },
    );
    await rig.openNewBrew();
    await tapPicker(tester, 'Grinder');
    await tapText(tester, 'C5 ESP Pro');
    expect(find.text('30 clicks (0.6.0) · 8/10'), findsOneWidget);
  });
}
