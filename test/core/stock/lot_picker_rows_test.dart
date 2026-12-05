import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lot_choice_row.dart';
import 'package:coffee_diary/core/stock/lot_field.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// R18: the bag picker rows, their text helpers and the search.
void main() {
  late AppDatabase db;
  late Fixtures fx;

  setUp(() {
    db = createTestDb();
    fx = Fixtures(db);
  });

  Future<void> notes(String coffee, String lot, {String? c, String? l}) async {
    await (db.update(db.coffees)..where((t) => t.id.equals(coffee))).write(
      CoffeesCompanion(notes: Value(c)),
    );
    await (db.update(
      db.lots,
    )..where((t) => t.id.equals(lot))).write(LotsCompanion(notes: Value(l)));
  }

  Future<List<LotChoice>> choices() => LotsRepository(db).watchChoices().first;

  group('helpers', () {
    test('notes: bag first, " - ", coffee; either alone; whitespace', () async {
      final c = await fx.coffee();
      final l = await fx.lot(c);
      expect(lotChoiceNotes((await choices()).single), isNull);
      await notes(c, l, c: 'Fruttato', l: ' Aperto col\n nuovo   macinino ');
      expect(
        lotChoiceNotes((await choices()).single),
        'Aperto col nuovo macinino - Fruttato',
      );
      await notes(c, l, c: 'Fruttato');
      expect(lotChoiceNotes((await choices()).single), 'Fruttato');
      await notes(c, l, l: 'Solo sacchetto', c: '  ');
      expect(lotChoiceNotes((await choices()).single), 'Solo sacchetto');
    });

    test('favourite coffees sort first and are named', () async {
      final a = await fx.coffee(name: 'A');
      final b = await fx.coffee(name: 'B', favorite: true);
      await fx.lot(a);
      await fx.lot(b);
      final sorted = sortLotChoices(await choices(), null);
      expect([for (final c in sorted) c.coffee.name], ['B', 'A']);
      expect(sorted.first.coffee.favorite, isTrue);
    });

    test('search text: name, roaster and both notes, not grams', () async {
      final c = await fx.coffee(name: 'Guji', roaster: 'Gardelli');
      final l = await fx.lot(c, weight: 250);
      await notes(c, l, c: 'berry', l: 'grinder');
      final text = lotChoiceSearchText((await choices()).single);
      expect(text, 'Guji Gardelli grinder berry');
      expect(text, isNot(contains('250')));
    });
  });

  group('rows in the field and the sheet', () {
    // Not pumpAndSettle: a marquee loops for ever.
    Future<void> pumpField(WidgetTester tester, String? id) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: LotField(selectedId: id, onChanged: (_) {}),
          ),
          settings: const AppSettings(),
          db: db,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.byType(PickerField));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Iterable<LotChoiceRow> sheetRows(WidgetTester tester) =>
        tester.widgetList<LotChoiceRow>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(LotChoiceRow),
          ),
        );

    testWidgets('the closed field shows the row; chips only when present; '
        'low shows the warning icon', (tester) async {
      usePhoneView(tester);
      final c = await fx.coffee(name: 'Guji', roaster: 'Gardelli');
      final l = await fx.lot(c, weight: 250, threshold: 300);
      await fx.brew(l, 18, brewedAt: DateTime.utc(2026, 3, 10, 12));
      await pumpField(tester, l);
      final row = tester.widget<LotChoiceRow>(find.byType(LotChoiceRow));
      expect(row.animate, isTrue);
      expect(row.roaster, 'Gardelli');
      expect(row.roastDate, isNull);
      expect(row.openedDate, DateTime.utc(2026, 3, 10));
      expect(row.low, isTrue);
      expect(row.gramsLeft, 232);
      expect(find.text('Gardelli'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(LotChoiceRow)).label,
        contains('Guji, Gardelli, 232 g left, Low, opened Mar 10, 2026'),
      );
    });

    testWidgets('a 60-character name scrolls in the field; only the selected '
        'row animates in the sheet', (tester) async {
      usePhoneView(tester);
      final long = 'Ethiopia Guji Hambela Natural Anaerobic ' * 2;
      final a = await fx.coffee(name: long.trim());
      final la = await fx.lot(a);
      final b = await fx.coffee(name: 'Kenya');
      await fx.lot(b);
      await pumpField(tester, la);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<LotChoiceRow>(find.byType(LotChoiceRow)).animate,
        isTrue,
      );
      expect(tester.hasRunningAnimations, isTrue); // the marquee loops
      await open(tester);
      final rows = sheetRows(tester).toList();
      expect(rows, hasLength(2));
      expect(
        {for (final r in rows) r.name.startsWith('Ethiopia'): r.animate},
        {true: true, false: false},
      );
    });

    testWidgets('search finds by roaster and notes, not by grams', (
      tester,
    ) async {
      usePhoneView(tester);
      final a = await fx.coffee(name: 'Guji', roaster: 'Gardelli');
      await fx.lot(a, weight: 250);
      final b = await fx.coffee(name: 'Kenya', roaster: 'Other');
      final lb = await fx.lot(b, weight: 500);
      await notes(b, lb, l: 'macinino nuovo');
      await pumpField(tester, null);
      await open(tester);
      final field = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      Future<List<String>> search(String q) async {
        await tester.enterText(field, q);
        await tester.pump(const Duration(milliseconds: 400));
        return [for (final r in sheetRows(tester)) r.name];
      }

      expect(await search('gardelli'), ['Guji']);
      expect(await search('MACININO'), ['Kenya']);
      expect(await search('250'), isEmpty);
    });

    testWidgets('text scale 2 at 360 x 640: no overflow', (tester) async {
      usePhoneView(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await fx.coffee(name: 'Guji', roaster: 'Gardelli Specialty');
      final l = await fx.lot(c, roastDate: DateTime.utc(2026, 2, 1));
      await notes(c, l, c: 'Fruttato', l: 'Aperto col nuovo macinino');
      await pumpField(tester, l);
      await open(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
