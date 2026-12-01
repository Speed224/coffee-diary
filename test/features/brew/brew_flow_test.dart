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
const _espresso = 'method:espresso';

Duration _s(int seconds) => Duration(seconds: seconds);

void main() {
  group('opening the form', () {
    for (final h in Handedness.values) {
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
          case Handedness.center:
            expect(fab, closeTo(width / 2, 0.5));
          case Handedness.right:
            expect(fab, greaterThan(width * 3 / 4));
        }

        await rig.openNewBrew();
        expect(find.text('New brew'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Dose'), findsOneWidget);
        expect(rig.button('Start'), findsOneWidget);
        expect(rig.button('Save'), findsOneWidget);
        // The pill sits on the handed side of the screen.
        final pill = tester.getCenter(rig.button('Start')).dx;
        switch (h) {
          case Handedness.left:
            expect(pill, lessThan(width / 2));
          case Handedness.center:
            break;
          case Handedness.right:
            expect(pill, greaterThan(width / 2));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('defaults (B2)', () {
    testWidgets('first run: first method, no bag', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final coffee = await fx.coffee(name: 'Kenya');
          await fx.lot(coffee);
        },
      );
      await rig.openNewBrew();
      expect(rig.inPicker('Method', 'V60'), findsOneWidget);
      expect(rig.inPicker('Coffee', 'Kenya', partial: true), findsNothing);
      expect(rig.inPicker('Coffee', 'No bag'), findsNothing);
    });

    testWidgets('last used method and bag', (tester) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          final old = await fx.coffee(name: 'Old coffee');
          final recent = await fx.coffee(name: 'Recent coffee');
          final oldLot = await fx.lot(old);
          final recentLot = await fx.lot(recent);
          await fx.brew(
            oldLot,
            18,
            brewedAt: DateTime.utc(2026, 2, 1),
            createdAt: DateTime.utc(2026, 2, 1),
          );
          await fx.brew(
            recentLot,
            15,
            methodId: _espresso,
            beverage: 30,
            brewedAt: DateTime.utc(2026, 2, 5),
            createdAt: DateTime.utc(2026, 2, 5),
          );
        },
      ).then((rig) async {
        await rig.openNewBrew();
        expect(rig.inPicker('Method', 'Espresso'), findsOneWidget);
        expect(
          rig.inPicker('Coffee', 'Recent coffee', partial: true),
          findsOneWidget,
        );
        // Values start empty.
        expect(rig.fieldText('Dose'), isEmpty);
      });
    });
  });

  group('timer runs', () {
    testWidgets('V60 start, bloom, 2 pours, stop, save', (tester) async {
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
      await rig.type('Water', '300');

      await rig.tapTimer('Start');
      expect(rig.awake.isOn, isTrue);
      await rig.tapTimer('End bloom', after: _s(30));
      await rig.tapTimer('Pour 1', after: _s(45));
      await rig.tapTimer('Pour 2', after: _s(30));
      // With pours the pill never becomes Stop: the secondary stops.
      expect(rig.button('Stop'), findsOneWidget);
      await rig.tapTimer('Stop', after: _s(20));
      expect(rig.awake.isOn, isFalse);
      // Stopped: the pill is Save, Resume sits beside it, no Start.
      expect(rig.button('Start'), findsNothing);
      expect(rig.button('Resume'), findsOneWidget);
      expect(find.text('2:05'), findsOneWidget);
      await tester.pumpAndSettle();
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.methodId, _v60);
      expect(brew.lotId, lotId);
      expect(brew.doseGrams, 18);
      expect(brew.waterGrams, 300);
      expect(brew.totalTimeMs, 125000);
      expect(brew.bloomEndMs, 30000);
      expect(brew.pourMarksMs, [75000, 105000]);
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
      await tryTotal('abc', 'Use m:ss or h:mm:ss');
      await tryTotal('1:75', 'Use m:ss or h:mm:ss');
      await tryTotal('49:00:00', 'At most 48 h');

      await rig.type('Total', '45'); // plain seconds
      await tapSave(tester);
      expect(find.text('0:45'), findsOneWidget);
    });

    testWidgets('pour rows: add, required, remove, order rules', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.openTimes();

      await tapText(tester, 'Add pour');
      expect(find.text('1'), findsOneWidget);
      // A pour without a total.
      await rig.type('1', '0:30');
      await tapSave(tester);
      expect(find.text('Enter the total time first'), findsWidgets);

      await rig.type('Total', '3:00');
      await rig.type('Blooming', '0:40');
      await tapSave(tester);
      expect(find.text('Must be after the bloom ends'), findsOneWidget);

      await rig.type('1', '3:00');
      await tapSave(tester);
      expect(find.text('Must be before the total time'), findsOneWidget);

      await tapText(tester, 'Add pour');
      await rig.type('1', '1:00');
      await tapSave(tester);
      expect(find.text('Required'), findsOneWidget, reason: 'empty pour 2');

      await rig.type('2', '1:00');
      await tapSave(tester);
      expect(find.text('Already exists'), findsWidgets);

      // Remove pour 1: the rows renumber and the save works.
      await tapAndSettle(
        tester,
        find.byIcon(Icons.remove_circle_outline).first,
      );
      expect(find.text('2'), findsNothing);
      expect(rig.fieldText('1'), '1:00');
      await tapSave(tester);
      expect(find.textContaining('Pour 1 +0:20'), findsOneWidget);
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, 180000);
      expect(brew.bloomEndMs, 40000);
      expect(brew.pourMarksMs, [60000]);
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
      expect(double.parse(rig.fieldText('Water')), 250);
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

    testWidgets('auto on: one SnackBar with Undo', (tester) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(autoArchiveFinishedLots: true),
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'), weight: 20);
        },
      );
      await rig.openNewBrew();
      await rig.pick('Coffee', 'Kenya');
      await rig.type('Dose', '20');
      await rig.save();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Bag finished and archived'), findsOneWidget);
      expect((await rig.fx.readLot(lotId)).archived, isTrue);

      await tapAndSettle(tester, find.text('Undo'));
      expect((await rig.fx.readLot(lotId)).archived, isFalse);
    });
  });

  group('feedback', () {
    testWidgets('cues per event, keep-awake while running', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      expect(rig.cues.prepares, 1);
      await rig.tapTimer('Start');
      await rig.tapTimer('End bloom', after: _s(20));
      await rig.tapTimer('Pour 1', after: _s(20));
      await rig.tapTimer('Stop', after: _s(20));
      await rig.tapTimer('Resume', after: _s(5));
      await rig.tapTimer('Stop', after: _s(5));
      expect(rig.cues.plays.map((p) => p.cue), [
        TimerCue.edge, // start
        TimerCue.mark, // bloom
        TimerCue.mark, // pour
        TimerCue.edge, // stop
        TimerCue.edge, // resume
        TimerCue.edge, // stop
      ]);
      expect(rig.cues.plays.every((p) => p.vibrate && p.sound), isTrue);
      expect(rig.awake.calls, [true, false, true, false]);
    });
  });
}
