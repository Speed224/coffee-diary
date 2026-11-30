import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';

const _v60 = 'method:v60';
const _espresso = 'method:espresso';
const _coldBrew = 'method:coldBrew';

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

    testWidgets('a hidden last method and an archived last bag are skipped', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final coffee = await fx.coffee(name: 'Done coffee');
          final lot = await fx.lot(coffee, archived: true);
          await fx.brew(
            lot,
            18,
            brewedAt: DateTime.utc(2026, 2, 1),
            createdAt: DateTime.utc(2026, 2, 1),
          );
          final hidden = await fx.method(name: 'Hidden', archived: true);
          await fx.brew(
            lot,
            18,
            methodId: hidden,
            brewedAt: DateTime.utc(2026, 2, 5),
            createdAt: DateTime.utc(2026, 2, 5),
          );
        },
      );
      await rig.openNewBrew();
      expect(rig.inPicker('Method', 'V60'), findsOneWidget);
      expect(
        rig.inPicker('Coffee', 'Done coffee', partial: true),
        findsNothing,
      );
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

    testWidgets('espresso: start, stop, save (no bloom, no pours)', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.pick('Method', 'Espresso');
      await rig.type('Dose', '18');
      await rig.type('Yield', '36');

      await rig.tapTimer('Start');
      // Nothing to mark: the pill is Stop at once, no secondary Stop.
      expect(rig.button('Stop'), findsOneWidget);
      expect(find.text('End bloom'), findsNothing);
      await rig.tapTimer('Stop', after: _s(28));
      expect(find.text('0:28'), findsOneWidget);
      await tester.pumpAndSettle();
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.methodId, _espresso);
      expect(brew.totalTimeMs, 28000);
      expect(brew.bloomEndMs, isNull);
      expect(brew.pourMarksMs, isEmpty);
      expect(brew.beverageGrams, 36);
      // No bag: the method is the title; dose, ratio and time follow.
      expect(find.text('Espresso'), findsOneWidget);
      expect(find.text('18 g · 1:2 · 0:28'), findsOneWidget);
    });

    testWidgets('brewedAt stays the timer start after Edit times', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.tapTimer('Start');
      await rig.tapTimer('End bloom', after: _s(30));
      await rig.tapTimer('Stop', after: _s(40));
      await tester.pumpAndSettle();
      await rig.openTimes(time: '1:10');
      await rig.type('Total time', '3:00');
      await tapSave(tester);
      expect(find.text('3:00'), findsOneWidget);
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, 180000);
      expect(brew.brewedAt.isAtSameMomentAs(rig.startedAt!), isTrue);
    });

    testWidgets('Resume continues from the original start', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.tapTimer('Start');
      await rig.tapTimer('Stop', after: _s(10));
      expect(rig.awake.isOn, isFalse);
      await tester.pumpAndSettle();
      await rig.tapTimer('Resume', after: _s(5));
      expect(rig.awake.isOn, isTrue);
      expect(find.text('0:15'), findsOneWidget);
      await rig.tapTimer('Stop', after: _s(5));
      await tester.pumpAndSettle();
      expect(find.text('0:20'), findsOneWidget);
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, 20000);
      expect(brew.brewedAt.isAtSameMomentAs(rig.startedAt!), isTrue);
    });

    testWidgets('method is locked while running, then changeable (B10)', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.tapTimer('Start');
      await rig.tapTimer('End bloom', after: _s(20));
      await rig.tapTimer('Pour 1', after: _s(20));

      await tester.tap(find.widgetWithText(PickerField, 'Method'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);

      await rig.tapTimer('Stop', after: _s(20));
      await tester.pumpAndSettle();
      await rig.pick('Method', 'Espresso');
      expect(rig.inPicker('Method', 'Espresso'), findsOneWidget);
      await rig.save();

      // Espresso has no bloom or pours: the marks are dropped, total kept.
      final brew = await rig.onlyBrew();
      expect(brew.methodId, _espresso);
      expect(brew.totalTimeMs, 60000);
      expect(brew.bloomEndMs, isNull);
      expect(brew.pourMarksMs, isEmpty);
    });

    testWidgets('double taps never skip a phase (tap guard)', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.tapTimer('Start');
      // A second tap at +100 ms on the same spot hits the new pill label.
      await rig.tapTimer('End bloom', after: const Duration(milliseconds: 100));
      expect(find.text('End bloom'), findsOneWidget, reason: 'guarded');
      await rig.tapTimer('End bloom', after: const Duration(milliseconds: 500));
      expect(find.text('Pour 1'), findsOneWidget);
    });
  });

  group('manual entry (Edit times)', () {
    testWidgets('cold brew in hours, no timer', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.pick('Method', 'Cold brew');
      await rig.type('Dose', '60');
      await rig.type('Water', '600');
      await rig.openTimes();
      // Cold brew has no bloom or pours: only the total.
      expect(find.widgetWithText(TextFormField, 'Total time'), findsOneWidget);
      expect(find.text('Add pour'), findsNothing);
      expect(find.text('Bloom ends at'), findsNothing);
      await rig.type('Total time', '18:00:00');
      await tapSave(tester);
      expect(find.text('18:00:00'), findsOneWidget);
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.methodId, _coldBrew);
      expect(brew.totalTimeMs, 18 * 3600 * 1000);
      expect(find.text('60 g · 1:10 · 18:00:00'), findsOneWidget);
    });

    testWidgets('not started timer: brewedAt is the save time', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      final before = DateTime.now();
      await rig.save();
      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, isNull);
      expect(
        brew.brewedAt.difference(before).abs(),
        lessThan(const Duration(minutes: 1)),
      );
    });

    testWidgets('total 0:00 and malformed times are rejected', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.openTimes();

      Future<void> tryTotal(String text, String error) async {
        await rig.type('Total time', text);
        await tapSave(tester);
        expect(find.text(error), findsOneWidget, reason: text);
        expect(find.text('Edit times'), findsWidgets);
        expect(
          find.widgetWithText(TextFormField, 'Total time'),
          findsOneWidget,
        );
      }

      await tryTotal('0:00', 'Enter 0:01 or more');
      await tryTotal('abc', 'Use m:ss or h:mm:ss');
      await tryTotal('1:75', 'Use m:ss or h:mm:ss');
      await tryTotal('49:00:00', 'At most 48 h');

      await rig.type('Total time', '45'); // plain seconds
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
      expect(find.text('Pour 1 at'), findsOneWidget);
      // A pour without a total.
      await rig.type('Pour 1 at', '0:30');
      await tapSave(tester);
      expect(find.text('Enter the total time first'), findsWidgets);

      await rig.type('Total time', '3:00');
      await rig.type('Bloom ends at', '0:40');
      await tapSave(tester);
      expect(find.text('Must be after the bloom ends'), findsOneWidget);

      await rig.type('Pour 1 at', '3:00');
      await tapSave(tester);
      expect(find.text('Must be before the total time'), findsOneWidget);

      await tapText(tester, 'Add pour');
      await rig.type('Pour 1 at', '1:00');
      await tapSave(tester);
      expect(find.text('Required'), findsOneWidget, reason: 'empty pour 2');

      await rig.type('Pour 2 at', '1:00');
      await tapSave(tester);
      expect(find.text('Already exists'), findsWidgets);

      // Remove pour 1: the rows renumber and the save works.
      await tapAndSettle(
        tester,
        find.byIcon(Icons.remove_circle_outline).first,
      );
      expect(find.text('Pour 2 at'), findsNothing);
      expect(rig.fieldText('Pour 1 at'), '1:00');
      await tapSave(tester);
      expect(find.text('Bloom 0:40 · Pour 1 1:00'), findsOneWidget);
      await rig.save();

      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, 180000);
      expect(brew.bloomEndMs, 40000);
      expect(brew.pourMarksMs, [60000]);
    });

    testWidgets('Clear times returns the bar to idle', (tester) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      await rig.tapTimer('Start');
      await rig.tapTimer('Stop', after: _s(30));
      await tester.pumpAndSettle();
      await rig.openTimes(time: '0:30');
      await tapText(tester, 'Clear times');
      expect(rig.button('Start'), findsOneWidget);
      expect(find.text('Tap to enter times'), findsOneWidget);
      expect(rig.awake.isOn, isFalse);
      await rig.save(label: 'Save');

      final brew = await rig.onlyBrew();
      expect(brew.totalTimeMs, isNull);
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

    testWidgets('saving with a recipe links it', (tester) async {
      late String recipeId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          recipeId = await fx.recipe(_v60, name: 'Morning', dose: 15);
        },
      );
      await rig.openNewBrew();
      await rig.pick('Recipe', 'Morning');
      await rig.save();
      expect((await rig.onlyBrew()).recipeId, recipeId);
    });

    testWidgets('helper shows grams left, then an overdrawn warning', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await fx.lot(await fx.coffee(name: 'Kenya'));
        },
      );
      await rig.openNewBrew();
      await rig.pick('Coffee', 'Kenya');
      expect(find.textContaining('left after this brew'), findsNothing);
      await rig.type('Dose', '18');
      expect(find.text('232 g left after this brew'), findsOneWidget);
      await rig.type('Dose', '300');
      expect(find.text('Uses 50 g more than what is left'), findsOneWidget);
      // A warning, not a block.
      await rig.save();
      expect((await rig.onlyBrew()).doseGrams, 300);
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

    testWidgets('auto off: declining leaves the bag active', (tester) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'), weight: 20);
        },
      );
      await rig.openNewBrew();
      await rig.pick('Coffee', 'Kenya');
      await rig.type('Dose', '25');
      await rig.save();
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      expect((await rig.fx.readLot(lotId)).archived, isFalse);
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
    testWidgets('haptics and clicks per event, keep-awake while running', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      await rig.type('Dose', '18');
      rig.platform.clear();
      await rig.tapTimer('Start');
      await rig.tapTimer('End bloom', after: _s(20));
      await rig.tapTimer('Pour 1', after: _s(20));
      await rig.tapTimer('Stop', after: _s(20));
      await rig.tapTimer('Resume', after: _s(5));
      await rig.tapTimer('Stop', after: _s(5));
      expect(rig.platform.haptics, [
        'HapticFeedbackType.heavyImpact', // start
        'HapticFeedbackType.mediumImpact', // bloom
        'HapticFeedbackType.mediumImpact', // pour
        'HapticFeedbackType.heavyImpact', // stop
        'HapticFeedbackType.heavyImpact', // resume
        'HapticFeedbackType.heavyImpact', // stop
      ]);
      expect(rig.platform.sounds, 6);
      expect(rig.awake.calls, [true, false, true, false]);
    });

    testWidgets('haptics off keeps the click; sound off keeps the haptic', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(timerHaptics: false),
      );
      await rig.openNewBrew();
      rig.platform.clear();
      await rig.tapTimer('Start');
      expect(rig.platform.haptics, isEmpty);
      expect(rig.platform.sounds, 1);
    });

    testWidgets('sound off keeps the haptic', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(timerSound: false),
      );
      await rig.openNewBrew();
      rig.platform.clear();
      await rig.tapTimer('Start');
      expect(rig.platform.haptics, ['HapticFeedbackType.heavyImpact']);
      expect(rig.platform.sounds, 0);
    });

    testWidgets('both off: silent', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(timerHaptics: false, timerSound: false),
      );
      await rig.openNewBrew();
      rig.platform.clear();
      await rig.tapTimer('Start');
      expect(rig.platform.haptics, isEmpty);
      expect(rig.platform.sounds, 0);
    });

    testWidgets('keep-awake setting off: never turned on', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(timerKeepAwake: false),
      );
      await rig.openNewBrew();
      rig.platform.clear();
      await rig.tapTimer('Start');
      await rig.tapTimer('Stop', after: _s(5));
      expect(rig.awake.calls, isNot(contains(true)));
    });

    testWidgets('leaving a running timer releases the screen lock', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      rig.platform.clear();
      await rig.tapTimer('Start');
      expect(rig.awake.isOn, isTrue);

      // Back asks to discard (the timer made the form dirty).
      await tester.tap(find.byType(BackButton));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(BrewFormScreen), findsNothing);
      expect(rig.awake.isOn, isFalse);
      expect(await rig.brews(), isEmpty);
    });

    testWidgets('a platform error in feedback does not break the timer', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester);
      await rig.openNewBrew();
      // After opening: Material taps click through the same channel.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            SystemChannels.platform,
            (_) async => throw PlatformException(code: 'nope'),
          );
      rig.platform.clear();
      await rig.tapTimer('Start');
      expect(rig.button('Stop'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
