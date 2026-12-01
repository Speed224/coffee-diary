import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/brew/ui/brew_detail_screen.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';

DateTime _day(int daysAgo, {int hour = 12}) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day - daysAgo, hour);
}

Finder _confirm(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

/// A fully loaded V60 brew of [lot] with bloom, two pours and a grinder.
Future<String> _fullBrew(Fixtures fx, String? lot, {String? methodId}) async {
  final grinder = await fx.grinder(name: 'Niche', archived: true);
  final recipe = await fx.recipe('method:v60', name: 'Morning');
  return fx.brew(
    lot,
    18,
    methodId: methodId ?? 'method:v60',
    recipeId: recipe,
    grinderId: grinder,
    water: 300,
    tempC: 93,
    grindSetting: '15',
    notes: 'Sweet and clean',
    brewedAt: _day(0),
    totalTimeMs: 125000,
    bloomEndMs: 30000,
    pourMarksMs: [75000, 105000],
  );
}

void main() {
  group('diary', () {
    testWidgets('empty state', (tester) async {
      await BrewRig.pump(tester);
      expect(find.text('No brews yet'), findsOneWidget);
      expect(find.text('Your first cup will show up here.'), findsOneWidget);
    });

    testWidgets('grouped by day, newest first, subtitle parts', (tester) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          final other = await fx.lot(await fx.coffee(name: 'Ethiopia'));
          await fx.brew(
            lot,
            18,
            water: 300,
            totalTimeMs: 45000,
            brewedAt: _day(0),
          );
          await fx.brew(other, 15, brewedAt: _day(0, hour: 9));
          await fx.brew(
            null,
            18,
            methodId: 'method:espresso',
            beverage: 36,
            totalTimeMs: 28000,
            brewedAt: _day(1),
          );
          await fx.brew(lot, 20, water: 320, brewedAt: _day(5));
        },
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(
        find.text(DateFormat.yMMMEd('en').format(_day(5))),
        findsOneWidget,
      );

      // Newest first within and across days.
      double y(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(
        tester.getTopLeft(find.text('Kenya').first).dy,
        greaterThan(y('Today')),
      );
      expect(
        tester.getTopLeft(find.text('Kenya').first).dy,
        lessThan(y('Ethiopia')),
      );
      expect(y('Ethiopia'), greaterThan(y('Today')));
      expect(y('Espresso'), greaterThan(y('Ethiopia')));
      expect(y('Yesterday'), lessThan(y('Espresso')));

      expect(find.text('V60 · 18 g · 1:16.7 · 0:45'), findsOneWidget);
      expect(find.text('V60 · 15 g'), findsOneWidget, reason: 'no ratio, time');
      expect(find.text('18 g · 1:2 · 0:28'), findsOneWidget, reason: 'no bag');
      expect(find.text('V60 · 20 g · 1:16'), findsOneWidget);
    });

    testWidgets('delete asks first and gives the grams back', (tester) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'));
          await fx.brew(lotId, 18, brewedAt: _day(0));
        },
      );
      expect(await LotsRepository(rig.db).remainingGrams(lotId), 232);

      await rowAction(tester, 'Kenya', 'Delete');
      expect(find.text('Delete this brew?'), findsOneWidget);
      expect(find.text('The grams go back to the bag.'), findsOneWidget);
      await tapAndSettle(tester, _confirm('Cancel'));
      expect(await rig.brews(), hasLength(1));
      expect(find.text('Kenya'), findsOneWidget);

      await rowAction(tester, 'Kenya', 'Delete');
      await tapAndSettle(tester, _confirm('Delete'));
      expect(await rig.brews(), isEmpty);
      expect(find.text('No brews yet'), findsOneWidget);
      expect(await LotsRepository(rig.db).remainingGrams(lotId), 250);
    });
  });

  group('detail', () {
    testWidgets('shows every stored value', (tester) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await _fullBrew(fx, lot);
        },
      );
      await tapText(tester, 'Kenya');
      expect(find.byType(BrewDetailScreen), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('V60')),
        findsOneWidget,
      );
      for (final text in [
        'Kenya',
        '18 g',
        '300 g',
        '93 °C',
        'Niche', // archived grinder, by name
        '15',
        'Ratio 1:16.7',
        'Morning',
        '2:05',
        '0:30',
        'Times', // one bounded block: Blooming, Pours once, numbered, Total
        'Blooming',
        'Pours',
        '1',
        '1:15',
        '2',
        '1:45',
        'Total',
        'Sweet and clean',
      ]) {
        await tester.scrollUntilVisible(
          find.text(text),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Rate'), findsOneWidget);
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(top('Blooming'), lessThan(top('Pours')));
      expect(top('Pours'), lessThan(top('1')));
      expect(top('2'), lessThan(top('Total')));
      expect(
        tester.widget<Text>(find.text('Total')).style?.fontWeight,
        FontWeight.w700,
        reason: 'the total row stands out',
      );
    });

    testWidgets('lists values the method no longer shows (B14)', (
      tester,
    ) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          final method = await fx.method(name: 'Slim', archived: true);
          await fx.brew(
            null,
            18,
            methodId: method,
            water: 300,
            notes: 'Old note',
            brewedAt: _day(0),
          );
        },
      );
      await tapText(tester, 'Slim');
      expect(find.text('Slim'), findsWidgets);
      expect(find.text('Water'), findsOneWidget);
      expect(find.text('300 g'), findsOneWidget);
      expect(find.text('Old note'), findsOneWidget);
    });

    testWidgets('delete from the menu returns to the diary', (tester) async {
      late String lotId;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          lotId = await fx.lot(await fx.coffee(name: 'Kenya'));
          await fx.brew(lotId, 18, brewedAt: _day(0));
        },
      );
      await tapText(tester, 'Kenya');
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      await tapText(tester, 'Delete');
      expect(find.text('Delete this brew?'), findsOneWidget);
      await tapAndSettle(tester, _confirm('Delete'));
      expect(find.byType(BrewDetailScreen), findsNothing);
      expect(find.text('No brews yet'), findsOneWidget);
      expect(await rig.brews(), isEmpty);
      expect(await LotsRepository(rig.db).remainingGrams(lotId), 250);
      expect(tester.takeException(), isNull);
    });
  });

  group('edit', () {
    testWidgets('the form starts from the stored values and keeps them', (
      tester,
    ) async {
      late String id;
      late DateTime brewedAt;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          id = await _fullBrew(fx, lot);
          brewedAt = _day(0);
        },
      );
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Edit');
      expect(find.text('Edit brew'), findsOneWidget);
      expect(find.byType(BrewFormScreen), findsOneWidget);
      expect(double.parse(rig.fieldText('Dose')), 18);
      expect(double.parse(rig.fieldText('Water')), 300);
      expect(rig.fieldText('Notes'), 'Sweet and clean');
      expect(find.text('2:05'), findsOneWidget);
      expect(
        find.text('Pour 1 +0:45 · Pour 2 +0:30 · Total 2:05 (+0:20)'),
        findsOne,
      );
      // Stored, not running: Resume is not offered after a load.
      expect(rig.button('Resume'), findsNothing);
      expect(rig.button('Start'), findsNothing);
      // 232 left now; this brew's 18 g is counted back.
      expect(find.text('250 g left after this brew'), findsNothing);
      expect(find.text('232 g left after this brew'), findsOneWidget);

      await rig.save();
      final brew = (await rig.brews()).single;
      expect(brew.id, id);
      expect(brew.doseGrams, 18);
      expect(brew.waterGrams, 300);
      expect(brew.waterTempC, 93);
      expect(brew.grindSetting, '15');
      expect(brew.grinderId, isNotNull);
      expect(brew.recipeId, isNotNull);
      expect(brew.totalTimeMs, 125000);
      expect(brew.bloomEndMs, 30000);
      expect(brew.pourMarksMs, [75000, 105000]);
      expect(brew.brewedAt.isAtSameMomentAs(brewedAt), isTrue);
      expect(find.text('Edit brew'), findsNothing);
    });

    testWidgets('never drops stored fields or marks on a method change (B11)', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await _fullBrew(fx, lot);
        },
      );
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Edit');
      await rig.pick('Method', 'Espresso');
      // Espresso lacks water and temperature, yet they stay editable.
      expect(find.widgetWithText(TextFormField, 'Water'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Yield'), findsOneWidget);
      await rig.save();

      final brew = (await rig.brews()).single;
      expect(brew.methodId, 'method:espresso');
      expect(brew.recipeId, isNull, reason: 'method change clears the recipe');
      expect(brew.waterGrams, 300);
      expect(brew.waterTempC, 93);
      expect(brew.bloomEndMs, 30000);
      expect(brew.pourMarksMs, [75000, 105000]);
      expect(brew.totalTimeMs, 125000);
    });

    testWidgets('extra stored field of a slim method stays editable', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final method = await fx.method(name: 'Slim');
          await fx.brew(
            null,
            18,
            methodId: method,
            water: 300,
            brewedAt: _day(0),
          );
        },
      );
      await tapText(tester, 'Slim');
      await appBarAction(tester, 'Edit');
      expect(rig.fieldText('Water'), isNotEmpty);
      await rig.type('Water', '250');
      await rig.save();
      expect((await rig.brews()).single.waterGrams, 250);
    });

    testWidgets('changing the bag moves the grams', (tester) async {
      late String a, b;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          a = await fx.lot(await fx.coffee(name: 'Kenya'));
          b = await fx.lot(await fx.coffee(name: 'Ethiopia'));
          await fx.brew(a, 18, brewedAt: _day(0));
        },
      );
      final lots = LotsRepository(rig.db);
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Edit');
      await rig.pick('Coffee', 'Ethiopia');
      await rig.save();
      expect(await lots.remainingGrams(a), 250);
      expect(await lots.remainingGrams(b), 232);
      // Back on the detail, which now shows the new coffee.
      expect(find.text('Ethiopia'), findsOneWidget);
    });

    testWidgets('editing times of a stored brew, then delete', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await _fullBrew(fx, lot);
        },
      );
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Edit');
      await rig.openTimes(time: '2:05');
      // Untouched fields keep their stored values.
      expect(rig.fieldText('Total'), '2:05');
      expect(rig.fieldText('Blooming'), '0:30');
      expect(rig.fieldText('2'), '1:45');
      await rig.type('Total', '2:30');
      await tapSave(tester);
      await rig.save();
      final brew = (await rig.brews()).single;
      expect(brew.totalTimeMs, 150000);
      expect(brew.pourMarksMs, [75000, 105000]);

      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      await tapText(tester, 'Delete');
      await tapAndSettle(tester, _confirm('Delete'));
      expect(await rig.brews(), isEmpty);
    });

    testWidgets('a running timer started in the form then saved on edit', (
      tester,
    ) async {
      // Starting the timer on an edited brew keeps the stored brewedAt.
      late DateTime brewedAt;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await fx.brew(null, 18, brewedAt: _day(2));
          brewedAt = _day(2);
        },
      );
      await tapText(tester, 'V60');
      await appBarAction(tester, 'Edit');
      await rig.tapTimer('Start');
      await rig.tapTimer('Stop', after: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      await rig.save();
      final brew = (await rig.brews()).single;
      expect(brew.totalTimeMs, 30000);
      expect(brew.brewedAt.isAtSameMomentAs(brewedAt), isTrue);
    });
  });

  group('unknown ids', () {
    for (final route in ['/brews/nope', '/brews/nope/edit']) {
      testWidgets('$route leaves without an exception', (tester) async {
        await BrewRig.pump(tester);
        await goTo(tester, route);
        expect(tester.takeException(), isNull);
        expect(find.byType(BrewDetailScreen), findsNothing);
        expect(find.byType(BrewFormScreen), findsNothing);
        expect(find.text('No brews yet'), findsOneWidget);
      });
    }
  });

  test('timer constants used by the tests', () {
    expect(maxPourMarks, 30);
    expect(maxBrewTime, const Duration(hours: 48));
    expect(SystemChannels.platform.name, 'flutter/platform');
  });
}
