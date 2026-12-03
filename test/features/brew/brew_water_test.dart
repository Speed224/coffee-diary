import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

// The brew water picker, its default, the detail row, the diary subtitle and
// the share-card water line (spec r4-waters §7).

void main() {
  testWidgets('last water preselected; pick another; detail, diary, card', (
    tester,
  ) async {
    late String water2;
    final rig = await BrewRig.pump(
      tester,
      seed: (fx) async {
        final w1 = await fx.water(name: 'Aurora', tds: 158);
        water2 = await fx.water(
          name: 'Lete',
          sortOrder: 1,
          tds: 82,
          calcium: 30,
          magnesium: 2,
        );
        await fx.brew(null, 15, waterId: w1, brewedAt: DateTime.utc(2026));
      },
    );
    await rig.openNewBrew();
    expect(rig.inPicker('Water', 'Aurora'), findsOneWidget);

    // The sheet's second line: the coffee verdict, then the first fact.
    await tapPicker(tester, 'Water');
    expect(find.text('Excellent · TDS 82 mg/L'), findsOneWidget);
    expect(find.text('TDS 158 mg/L'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await rig.pick('Water', 'Lete');
    expect(rig.inPicker('Water', 'Lete'), findsOneWidget);
    await rig.type('Dose', '16');
    await rig.save();

    final saved = (await rig.brews()).where((b) => b.doseGrams == 16).single;
    expect(saved.waterId, water2);
    // Diary: the subtitle ends with the water name, on one line.
    final subtitle = find.textContaining('· Lete');
    expect(subtitle, findsOneWidget);
    final text = tester.widget<Text>(subtitle);
    expect((text.maxLines, text.overflow), (1, TextOverflow.ellipsis));

    await tapAndSettle(tester, subtitle);
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('Lete · TDS 82 mg/L · Hardness 8.3 °f'), findsOneWidget);

    await tapAndSettle(tester, find.byTooltip('Share card'));
    Finder line() => find.descendant(
      of: find.byType(ShareCard),
      matching: find.textContaining('Lete · TDS 82'),
    );
    expect(line(), findsOneWidget);
    await tapAndSettle(tester, find.widgetWithText(SwitchListTile, 'Water'));
    expect(line(), findsNothing);
  });

  testWidgets('the water picker is always there and creates on the spot', (
    tester,
  ) async {
    final rig = await BrewRig.pump(tester);
    await rig.openNewBrew();
    expect(find.widgetWithText(PickerField, 'Water'), findsOneWidget);
    await tapPicker(tester, 'Water');
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'Filtered tap',
    );
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Add “Filtered tap”'));
    expect(rig.inPicker('Water', 'Filtered tap'), findsOneWidget);
    expect(await rig.db.select(rig.db.waters).get(), hasLength(1));
  });

  testWidgets(
    'IT: grams say "Grammi acqua", the water picked is "Acqua" (R9)',
    (tester) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(locale: Locale('it')),
        seed: (fx) async {
          final w = await fx.water(name: 'Aurora', tds: 158);
          await fx.brew(null, 15, water: 250, waterId: w);
        },
      );
      await rig.openNewBrew();
      expect(
        find.widgetWithText(TextFormField, 'Grammi acqua'),
        findsOneWidget,
      );
      expect(find.widgetWithText(PickerField, 'Acqua'), findsOneWidget);
      // Never two different things both called "Acqua".
      expect(find.widgetWithText(TextFormField, 'Acqua'), findsNothing);
    },
  );
}
