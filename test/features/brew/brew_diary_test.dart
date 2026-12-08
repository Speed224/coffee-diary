import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/ui/icon_action_button.dart';
import 'package:coffee_diary/core/ui/split_bar.dart';
import 'package:coffee_diary/features/brew/ui/brew_detail_screen.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:coffee_diary/features/share/ui/share_card_screen.dart';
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
    bloomPourEndMs: 10000,
    bloomEndMs: 30000,
    pours: const [PourInterval(35000, 60000), PourInterval(75000, 105000)],
  );
}

void main() {
  group('diary', () {
    testWidgets('empty state', (tester) async {
      await BrewRig.pump(tester);
      expect(find.text('No brews yet'), findsOneWidget);
      expect(find.text('Your first cup will show up here.'), findsOneWidget);
    });

    testWidgets('empty install: the restore link opens Backup & export and '
        'is gone once any data exists', (tester) async {
      final rig = await BrewRig.pump(tester);
      expect(find.text('Already have a backup? Restore it'), findsOneWidget);

      await tester.tap(find.text('Already have a backup? Restore it'));
      await tester.pumpAndSettle();
      expect(find.text('Import a backup'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await rig.fx.coffee(name: 'Kenya');
      await tester.pumpAndSettle();
      expect(find.text('No brews yet'), findsOneWidget);
      expect(find.text('Already have a backup? Restore it'), findsNothing);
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

    testWidgets('long press: Edit opens the form, Share opens the card', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await fx.brew(lot, 18, brewedAt: _day(0));
        },
      );
      Future<void> longPressPick(String action) async {
        rig.platform.clear();
        await tester.longPress(find.text('Kenya'));
        await tester.pumpAndSettle();
        expect(rig.platform.haptics, isNotEmpty);
        for (final item in ['Edit', 'Rate', 'Share card', 'Delete']) {
          expect(find.text(item), findsWidgets);
        }
        await tapAndSettle(tester, find.text(action).last);
      }

      await longPressPick('Edit');
      expect(find.byType(BrewFormScreen), findsOneWidget);
      await tapAndSettle(tester, find.byType(BackButton));

      await longPressPick('Share card');
      expect(find.byType(ShareCardScreen), findsOneWidget);
    });
  });

  group('detail', () {
    testWidgets('the app bar menu is the shared record menu; Delete leaves', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await fx.brew(lot, 18, brewedAt: _day(0));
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
      // Same items, icons and red Delete as the diary row menu.
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      expect(find.text('Share card'), findsNothing, reason: 'in the app bar');
      await tapText(tester, 'Delete');
      await tapAndSettle(tester, _confirm('Delete'));
      expect(await rig.brews(), isEmpty);
      expect(find.byType(BrewDetailScreen), findsNothing);
    });

    testWidgets('a blend: coffee names joined, parts grams, split bar and one '
        'tile per coffee (BL19-BL20)', (tester) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          final a = await fx.lot(
            await fx.coffee(name: 'Etiopia'),
            weight: 1000,
            price: 20,
          );
          final b = await fx.lot(
            await fx.coffee(name: 'Brasile'),
            weight: 500,
            price: 10,
          );
          await fx.brew(
            null,
            15,
            water: 225,
            brewedAt: _day(0),
            parts: [(lotId: a, grams: 10), (lotId: b, grams: 5)],
          );
        },
      );
      expect(find.text('Etiopia + Brasile'), findsOneWidget);
      expect(find.textContaining('V60 · 10 g + 5 g · 1:15'), findsOneWidget);

      await tapText(tester, 'Etiopia + Brasile');
      expect(find.byType(BrewDetailScreen), findsOneWidget);
      expect(find.byType(SplitBar), findsOneWidget);
      expect(find.text('Etiopia 67 %'), findsOneWidget);
      expect(find.text('Brasile 33 %'), findsOneWidget);
      expect(find.text('10 g · 67 %'), findsOneWidget);
      expect(find.text('5 g · 33 %'), findsOneWidget);
      // Both bags priced: one cost tile (BL16).
      expect(find.text('Cost'), findsOneWidget);
    });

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
        'Water until 0:10',
        'Pours',
        '1',
        '0:35–1:00',
        '+0:25',
        '2',
        '1:15–1:45',
        '+0:30 · Wait 0:15',
        'Total',
        'Drawdown 0:20',
        'Sweet and clean',
      ]) {
        await tester.scrollUntilVisible(
          find.text(text),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(text), findsOneWidget, reason: text);
      }
      // Rate is an icon-only FAB named by its tooltip (owner, round 7).
      final rate = find.byTooltip('Rate');
      expect(rate, findsOneWidget);
      expect(
        find.ancestor(of: rate, matching: find.byType(FloatingActionButton)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(FloatingActionButton),
          matching: find.byIcon(rateIcon),
        ),
        findsOneWidget,
      );
      expect(find.text('Rate'), findsNothing);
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

    testWidgets('IT: the drawdown is "Percolazione" (R9)', (tester) async {
      await BrewRig.pump(
        tester,
        settings: const AppSettings(locale: Locale('it')),
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await _fullBrew(fx, lot);
        },
      );
      await tapText(tester, 'Kenya');
      final drawdown = find.text('Percolazione 0:20');
      await tester.scrollUntilVisible(
        drawdown,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(drawdown, findsOneWidget);
    });

    testWidgets('the cost of the dose from a priced bag (R9)', (tester) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          // 250 g at 12.5 = 50 per kg: 18 g cost 0.90.
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'), price: 12.5);
          await fx.brew(lot, 18);
        },
      );
      await tapText(tester, 'Kenya');
      expect(find.widgetWithText(ListTile, 'Cost'), findsOneWidget);
      expect(find.text('0.90'), findsOneWidget);
    });
  });

  group('edit', () {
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
      expect(find.widgetWithText(TextFormField, 'Water grams'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Coffee in cup'),
        findsOneWidget,
      );
      await rig.save();

      final brew = (await rig.brews()).single;
      expect(brew.methodId, 'method:espresso');
      expect(brew.recipeId, isNull, reason: 'method change clears the recipe');
      expect(brew.waterGrams, 300);
      expect(brew.waterTempC, 93);
      expect(brew.bloomEndMs, 30000);
      expect(brew.pours, const [
        PourInterval(35000, 60000),
        PourInterval(75000, 105000),
      ]);
      expect(brew.totalTimeMs, 125000);
    });
  });

  group('unknown ids', () {
    for (final route in ['/brews/nope/edit']) {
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
}
