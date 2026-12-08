import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/platform/timer_cues.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

const _v60 = 'method:v60';

Duration _s(int seconds) => Duration(seconds: seconds);

void main() {
  group('opening the form', () {
    // The two sides; the centred anchors are the kit's (handed_test) and the
    // shell's (app_shell_test) business.
    for (final h in [Handedness.left, Handedness.right]) {
      testWidgets('New brew from the Diary FAB, handedness ${h.name}', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          settings: AppSettings(handedness: h),
        );
        final width = tester.view.physicalSize.width;
        final fab = tester.getCenter(find.byType(FloatingActionButton)).dx;
        switch (h) {
          case Handedness.left:
            expect(fab, lessThan(width / 4));
          case Handedness.centerLeft:
            expect(fab, inExclusiveRange(width / 4, width / 2));
          case Handedness.centerRight:
            expect(fab, inExclusiveRange(width / 2, width * 3 / 4));
          case Handedness.right:
            expect(fab, greaterThan(width * 3 / 4));
        }

        await rig.openNewBrew();
        expect(find.text('New brew'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Dose'), findsOneWidget);
        expect(rig.button('Start timer'), findsOneWidget);
        expect(rig.button('Save'), findsOneWidget);
        // The big button sits on the handed side of the screen.
        final pill = tester.getCenter(rig.button('Start timer')).dx;
        switch (h) {
          case Handedness.left || Handedness.centerLeft:
            expect(pill, lessThan(width / 2));
          case Handedness.right || Handedness.centerRight:
            expect(pill, greaterThan(width / 2));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('timer runs', () {
    testWidgets('V60 start, bloom water, bloom, 2 pours, pause, save', (
      tester,
    ) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'));
        },
      );
      await rig.openNewBrew();
      await rig.pick('Coffee', 'Kenya');
      await rig.type('Dose', '18');
      await rig.type('Water grams', '300');

      await rig.tapTimer('Start timer');
      expect(rig.awake.isOn, isTrue);
      await rig.tapTimer('End pour', after: _s(10));
      await rig.tapTimer('End blooming', after: _s(20));
      await rig.tapTimer('Start pour', after: _s(5));
      await rig.tapTimer('End pour', after: _s(25));
      await rig.tapTimer('Start pour', after: _s(10));
      // Pause closes the open second pour.
      await rig.tapTimer('Pause', after: _s(30));
      expect(rig.awake.isOn, isFalse);
      // Paused: the big button is Save, Resume sits beside it.
      expect(rig.button('Start timer'), findsNothing);
      expect(rig.button('Resume'), findsOneWidget);
      expect(find.text('1:40'), findsOneWidget);
      await tester.pumpAndSettle();
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.methodId, _v60);
      final part = await rig.db.select(rig.db.brewLots).getSingle();
      expect((part.lotId, part.grams), (lotId, 18));
      expect(brew.doseGrams, 18);
      expect(brew.waterGrams, 300);
      expect(
        brew.timing,
        const BrewTiming(
          totalMs: 100000,
          bloomPourEndMs: 10000,
          bloomEndMs: 30000,
          pours: [PourInterval(35000, 60000), PourInterval(70000, 100000)],
        ),
      );
      expect(brew.brewedAt.isAtSameMomentAs(rig.startedAt!), isTrue);
      expect(rig.awake.calls.first, isTrue);
      expect(rig.awake.isOn, isFalse, reason: 'released on leaving');

      // Back on the diary: the row and the lowered stock.
      expect(find.text('Kenya'), findsOneWidget);
      expect(await LotsRepository(rig.db).remainingGrams(lotId), 232);
      expect(tester.takeException(), isNull);
    });
  });

  group('manual entry (Edit times)', () {
    testWidgets('total 0:00 and malformed times are rejected', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.openTimes();

      Future<void> tryTotal(String text, String error) async {
        await rig.type('Total', text);
        await tapSave(tester);
        expect(find.text(error), findsOneWidget, reason: text);
        expect(find.text('Edit times'), findsWidgets);
        expect(find.widgetWithText(TextFormField, 'Total'), findsOneWidget);
      }

      await tryTotal('0:00', 'Enter 0:01 or more');
      await tryTotal('1:75', 'Use m:ss or h:mm:ss');
      // Over 48 h cannot be typed: the text stays.
      await tryTotal('49:00:00', 'Use m:ss or h:mm:ss');

      await rig.type('Total', '316'); // digits only: 3:16
      expect(find.text('3:16'), findsOneWidget);
      await tapSave(tester);
      expect(find.text('3:16'), findsOneWidget);
    });
  });

  group('recipe and bag', () {
    testWidgets('a recipe overwrites every value; method change clears it', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await fx.recipe(
            _v60,
            name: 'Morning',
            dose: 15,
            water: 250,
            grindSetting: '14',
          );
        },
      );
      await rig.openNewBrew();
      await rig.type('Dose', '99');
      await rig.type('Water temperature', '80');
      await rig.type('Grind setting', 'coarse');

      await rig.pick('Recipe', 'Morning');
      expect(rig.inPicker('Recipe', 'Morning'), findsOneWidget);
      expect(double.parse(rig.fieldText('Dose')), 15);
      expect(double.parse(rig.fieldText('Water grams')), 250);
      expect(rig.fieldText('Grind setting'), '14');
      expect(
        rig.fieldText('Water temperature'),
        isEmpty,
        reason: 'blank recipe values overwrite too',
      );

      await rig.pick('Method', 'Espresso');
      expect(
        find.widgetWithText(PickerField, 'Recipe'),
        findsNothing,
        reason: 'espresso has no recipes',
      );
      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('V60'),
        ),
      );
      expect(rig.inPicker('Recipe', 'Morning'), findsNothing);
      expect(double.parse(rig.fieldText('Dose')), 15, reason: 'values stay');

      await rig.save();
      final brew = await rig.onlyBrew();
      expect(brew.recipeId, isNull);
    });
  });

  group('depletion on save', () {
    testWidgets('auto off: asks, archive on yes', (tester) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'), weight: 20);
        },
      );
      await rig.openNewBrew();
      await rig.pick('Coffee', 'Kenya');
      await rig.type('Dose', '20');
      await rig.save();
      expect(find.text('Bag finished'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Archive'),
        ),
      );
      expect((await rig.fx.readLot(lotId)).archived, isTrue);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(BrewFormScreen), findsNothing, reason: 'form closed');
    });
  });

  group('feedback', () {
    testWidgets('cues per event, keep-awake while running', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      expect(rig.cues.prepares, 1);
      await rig.tapTimer('Start timer');
      await rig.tapTimer('End pour', after: _s(10));
      await rig.tapTimer('End blooming', after: _s(20));
      await rig.tapTimer('Pause', after: _s(20));
      await rig.tapTimer('Resume', after: _s(5));
      await rig.tapTimer('Undo last tap', after: _s(5));
      expect(rig.cues.plays.map((p) => p.cue), [
        TimerCue.edge, // start
        TimerCue.mark, // end of the bloom water
        TimerCue.mark, // bloom
        TimerCue.edge, // pause
        TimerCue.edge, // resume
        TimerCue.mark, // undo
      ]);
      expect(rig.cues.plays.every((p) => p.vibrate && p.sound), isTrue);
      // The undo of Resume pauses again: the screen may sleep.
      expect(rig.awake.calls, [true, false, true, false]);
    });
  });
}
