import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/settings/stock_view.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/search_field.dart';
import 'package:coffee_diary/features/stock/ui/coffee_form_screen.dart';
import 'package:coffee_diary/features/stock/ui/widgets/lot_tile.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart' show endEditing;
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

const _it = AppSettings(locale: Locale('it'));

/// Opens the real app on the Stock tab.
Future<AppDatabase> _openStock(
  WidgetTester tester, {
  AppDatabase? db,
  AppSettings settings = const AppSettings(),
}) async {
  useTallView(tester);
  final database = await pumpCoffeeDiary(tester, db: db, settings: settings);
  await tapNavDestination(tester, settings.locale == null ? 'Stock' : 'Scorte');
  return database;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps the app bar back button (`pageBack` looks for the English tooltip).
Future<void> _back(WidgetTester tester) =>
    _tap(tester, find.byType(BackButton));

Future<void> _tapText(WidgetTester tester, String text) =>
    _tap(tester, find.text(text));

/// Taps the [PickerField] labelled [label] (its label text sits under the
/// field decoration, so tapping the text would not hit it).
Future<void> _tapPicker(WidgetTester tester, String label) =>
    _tap(tester, find.widgetWithText(PickerField, label));

/// Opens the first coffee card of the stock list.
Future<void> _openFirstCoffee(WidgetTester tester) =>
    _tap(tester, find.byType(Card).first);

Finder _appBarMenu() => find.descendant(
  of: find.byType(AppBar),
  matching: find.byIcon(Icons.more_vert),
);

/// Seeds one coffee with one lot; returns (coffeeId, lotId).
Future<(String, String)> _seed(
  Fixtures fx, {
  String name = 'Kenya AA',
  String? roaster = 'Tim Wendelboe',
  int weight = 250,
}) async {
  final coffee = await fx.coffee(name: name, roaster: roaster);
  final lot = await fx.lot(coffee, weight: weight);
  return (coffee, lot);
}

void main() {
  group('add coffee', () {
    testWidgets('built-in origin + first bag shows remaining in the list', (
      tester,
    ) async {
      await _openStock(tester);
      await _tap(tester, find.byTooltip('Add coffee'));
      expect(find.text('New coffee'), findsOneWidget);

      await tester.enterText(_field('Name'), 'Yirgacheffe');
      await endEditing(tester);
      await _tapPicker(tester, 'Origin');
      await _tap(
        tester,
        find.widgetWithText(RadioListTile<CatalogItem?>, 'Ethiopia'),
      );
      expect(find.text('Ethiopia'), findsOneWidget);
      await tester.enterText(_field('Weight'), '250');
      await endEditing(tester);
      await _tap(tester, find.byTooltip('Save'));

      // Lands on the detail of the new coffee.
      expect(find.text('Yirgacheffe'), findsOneWidget);
      expect(find.text('Origin: Ethiopia', findRichText: true), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);

      await _back(tester);
      expect(find.text('Yirgacheffe'), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);
      expect(find.textContaining('Ethiopia'), findsOneWidget);
    });

    testWidgets('keyboard open: the first tap only ends editing; after Back '
        'hides it with the name still focused, one Save tap saves', (
      tester,
    ) async {
      await _openStock(tester);
      await _tap(tester, find.byTooltip('Add coffee'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.enterText(_field('Name'), 'Yirgacheffe');
      await tester.pumpAndSettle();
      bool nameFocused() => tester
          .widget<EditableText>(
            find.descendant(
              of: _field('Name'),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus;
      expect(nameFocused(), isTrue);
      // Keyboard shown: a tap on a picker only ends the editing.
      await _tapPicker(tester, 'Origin');
      expect(find.byType(RadioListTile<CatalogItem?>), findsNothing);
      expect(nameFocused(), isFalse);

      await tester.enterText(_field('Name'), 'Yirgacheffe');
      await tester.pumpAndSettle();
      // Android Back hides the keyboard; the field keeps its focus.
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(nameFocused(), isTrue);
      await _tap(tester, find.byTooltip('Save'));

      // Lands on the detail of the new coffee.
      expect(find.text('New coffee'), findsNothing);
      expect(find.text('Yirgacheffe'), findsOneWidget);
    });

    testWidgets('empty name is rejected with the Required message', (
      tester,
    ) async {
      await _openStock(tester);
      await _tap(tester, find.byTooltip('Add coffee'));
      await _tap(tester, find.byTooltip('Save'));
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New coffee'), findsOneWidget);
    });
  });

  group('stock list', () {
    testWidgets('filters hiding every coffee say so; Clear filters restores', (
      tester,
    ) async {
      final db = createTestDb();
      await _seed(Fixtures(db));
      await _openStock(
        tester,
        db: db,
        settings: const AppSettings(
          stockView: StockView(status: StockFilter.all, roaster: 'Nobody'),
        ),
      );
      expect(find.text('No coffees match these filters'), findsOneWidget);
      expect(find.text('Kenya AA'), findsNothing);
      await _tapText(tester, 'Clear filters');
      expect(find.text('No coffees match these filters'), findsNothing);
      expect(find.text('Kenya AA'), findsOneWidget);
    });

    testWidgets('search and the In stock / All filter in the sheet', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx);
      final other = await fx.coffee(
        name: 'Geisha',
        roaster: 'Coffee Collective',
      );
      await fx.lot(other, archived: true);
      await fx.linkBuiltIn(other, CatalogKind.origin, 'PA');
      await _openStock(tester, db: db);

      // Archived-only coffee is hidden under "In stock".
      expect(find.text('Kenya AA'), findsOneWidget);
      expect(find.text('Geisha'), findsNothing);

      await _tap(tester, find.byTooltip('Filters'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'All'));
      // Filters apply live: no OK, a tap outside closes the sheet.
      expect(find.text('OK'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Clear filters'), findsNothing);
      expect(find.text('Kenya AA'), findsOneWidget);
      expect(find.text('Geisha'), findsOneWidget);
      // One filter differs from the default: the button says so.
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);

      await tester.enterText(find.byType(SearchField), 'panama');
      await tester.pumpAndSettle();
      expect(find.text('Kenya AA'), findsNothing);
      expect(find.text('Geisha'), findsOneWidget);

      await tester.enterText(find.byType(SearchField), 'wendel');
      await tester.pumpAndSettle();
      expect(find.text('Kenya AA'), findsOneWidget);
      expect(find.text('Geisha'), findsNothing);

      await tester.enterText(find.byType(SearchField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No results'), findsOneWidget);
    });
  });

  group('sort', () {
    testWidgets('accented names sort with their plain letter', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx, name: 'Zeta', roaster: 'Roaster');
      await _seed(fx, name: 'Èlite', roaster: 'Roaster');
      await _seed(fx, name: 'Alfa', roaster: 'Roaster');
      await _openStock(tester, db: db);
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(top('Alfa'), lessThan(top('Èlite')));
      expect(top('Èlite'), lessThan(top('Zeta')));
    });

    testWidgets('the sort is remembered when the app restarts', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx, name: 'Alpha', roaster: 'Zeta Roasters');
      await _seed(fx, name: 'Beta', roaster: 'Acme');
      Future<void> open() async {
        // Like `main`: the settings are loaded from the DB before the app.
        final settings = await SettingsRepository(db).load();
        await _openStock(tester, db: db, settings: settings);
      }

      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      await open();
      // Default: by roaster, ascending.
      expect(top('Beta'), lessThan(top('Alpha')));

      await _tap(tester, find.byTooltip('Sort'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Name'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Descending'));
      await tester.tapAt(const Offset(10, 10)); // Close the sheet.
      await tester.pumpAndSettle();
      expect(top('Beta'), lessThan(top('Alpha')));
      await _tap(tester, find.byTooltip('Sort'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Ascending'));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(top('Alpha'), lessThan(top('Beta')));

      // A new app on the same device starts with the same order.
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(top('Alpha'), lessThan(top('Beta')));
      // Saved as settings, so the export carries it and reads it back.
      final saved = await SettingsRepository(db).load();
      expect(saved.stockView, const StockView(sort: StockSort.name));
      expect(AppSettings.fromJson(saved.toJson()), saved);
    });
  });

  group('bag sort', () {
    testWidgets('sorts the bags of a coffee and saves it as a setting', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final coffee = await fx.coffee(name: 'Kenya AA');
      // 40/kg, oldest roast.
      await fx.lot(coffee, price: 10, roastDate: DateTime(2026, 1, 1));
      // 30/kg, newer roast.
      await fx.lot(
        coffee,
        weight: 1000,
        price: 30,
        roastDate: DateTime(2026, 2, 1),
      );
      // No roast date, no price.
      await fx.lot(coffee, weight: 500);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      List<int> weights() => [
        for (final t in tester.widgetList<LotTile>(find.byType(LotTile)))
          t.stock.lot.weightGrams,
      ];

      // Default: the use order (oldest roast first, undated last).
      expect(weights(), [250, 1000, 500]);
      await _tap(tester, find.byTooltip('Sort bags'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Price per kg'));
      expect(weights(), [1000, 250, 500]);
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Descending'));
      expect(weights(), [250, 1000, 500], reason: 'no price stays last');

      final saved = await SettingsRepository(db).load();
      expect(
        saved.stockView,
        const StockView(bagSort: BagSort.pricePerKg, bagDescending: true),
      );
      expect(AppSettings.fromJson(saved.toJson()), saved);
    });
  });

  group('detail, archive and delete', () {
    testWidgets('detail lists bags and the archived section', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (coffee, _) = await _seed(fx);
      await fx.lot(coffee, weight: 500, archived: true);
      await fx.linkBuiltIn(coffee, CatalogKind.origin, 'KE');
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);

      expect(find.text('Kenya AA'), findsOneWidget);
      expect(
        find.text('Roaster: Tim Wendelboe', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Origin: Kenya', findRichText: true), findsOneWidget);
      expect(find.text('Bags'), findsOneWidget);
      expect(find.text('Archived bags'), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);
      expect(find.text('500 of 500 g left'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      // The shell stays mounted below the pushed route.
      expect(find.byType(NavigationBar, skipOffstage: false), findsOneWidget);
    });

    testWidgets('bags: oldest first, five shown, Show N more expands', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final coffee = await fx.coffee(name: 'Kenya AA');
      DateTime day(int d) => DateTime(2026, 1, d);
      // Expected order: 103, 102 (same roast, older purchase first), 104,
      // 105, 106, 101, then 107 without a roast date.
      await fx.lot(coffee, weight: 101, roastDate: day(5));
      await fx.lot(
        coffee,
        weight: 102,
        roastDate: day(1),
        purchaseDate: day(3),
      );
      await fx.lot(
        coffee,
        weight: 103,
        roastDate: day(1),
        purchaseDate: day(2),
      );
      for (final (w, d) in [(104, 2), (105, 3), (106, 4)]) {
        await fx.lot(coffee, weight: w, roastDate: day(d));
      }
      await fx.lot(coffee, weight: 107);
      await _openStock(tester, db: db);

      Finder bag(int w) => find.text('$w of $w g left');
      final shown = [103, 102, 104, 105, 106];
      for (final w in shown) {
        expect(bag(w), findsOneWidget);
      }
      expect(bag(101), findsNothing);
      expect(bag(107), findsNothing);
      final ys = [for (final w in shown) tester.getTopLeft(bag(w)).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await _tapText(tester, 'Show 2 more');
      expect(bag(101), findsOneWidget);
      expect(bag(107), findsOneWidget);
      expect(find.text('Show 2 more'), findsNothing);
    });

    testWidgets('delete coffee asks first and removes it', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);

      await _tap(tester, _appBarMenu());
      await _tapText(tester, 'Delete');
      expect(find.text('Delete this coffee?'), findsOneWidget);
      expect(
        find.text('This coffee and its bag will be deleted.'),
        findsOneWidget,
      );
      // Cancel keeps it.
      await _tapText(tester, 'Cancel');
      expect(find.text('Delete this coffee?'), findsNothing);
      expect(await db.select(db.coffees).get(), hasLength(1));

      await _tap(tester, _appBarMenu());
      await _tapText(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(await db.select(db.coffees).get(), isEmpty);
      expect(await db.select(db.lots).get(), isEmpty);
      // Back on the list, now empty.
      expect(find.text('No coffees yet'), findsOneWidget);
    });

    testWidgets('a coffee with brews names them, not the bag', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await fx.brew(lot, 15);
      await fx.brew(lot, 15);
      await _openStock(tester, db: db, settings: _it);
      await _openFirstCoffee(tester);

      await _tap(tester, _appBarMenu());
      await _tapText(tester, 'Elimina');
      await tester.tap(find.widgetWithText(FilledButton, 'Elimina'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Non puoi eliminare «Kenya AA»: è usato in 2 estrazioni. Elimina '
          'prima quelle estrazioni, oppure archivia i suoi sacchetti per '
          'toglierlo dalle Scorte.',
        ),
        findsOneWidget,
      );
      expect(await db.select(db.coffees).get(), hasLength(1));
    });

    testWidgets('card three dots: Edit opens the coffee form', (tester) async {
      final db = createTestDb();
      await _seed(Fixtures(db));
      await _openStock(tester, db: db);

      await _tap(
        tester,
        find.descendant(
          of: find.byType(Card).first,
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      expect(find.text('Share card'), findsOneWidget);
      await _tapText(tester, 'Edit');
      expect(find.byType(CoffeeFormScreen), findsOneWidget);
      expect(find.text('Kenya AA'), findsWidgets);
    });
  });

  group('lot edit and depletion', () {
    Future<(AppDatabase, Fixtures, String)> openLotEdit(
      WidgetTester tester, {
      AppSettings settings = const AppSettings(),
    }) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await fx.brew(lot, 100);
      await _openStock(tester, db: db, settings: settings);
      await _openFirstCoffee(tester);
      // Tap the bag tile (not its menu).
      await _tap(tester, find.byType(LotTile));
      expect(find.text('Edit bag'), findsOneWidget);
      return (db, fx, lot);
    }

    testWidgets('auto-archive off: dialog proposes archiving', (tester) async {
      final (_, fx, lot) = await openLotEdit(tester);
      await tester.enterText(_field('Weight'), '100');
      await endEditing(tester);
      await _tap(tester, find.byTooltip('Save'));
      expect(find.text('Bag finished'), findsOneWidget);
      expect(
        find.text('Nothing is left in this bag. Archive it?'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
      await tester.pumpAndSettle();

      expect((await fx.readLot(lot)).archived, isTrue);
      expect((await fx.readLot(lot)).weightGrams, 100);
      expect(find.text('Archived bags'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('auto-archive on: archived with an Undo SnackBar', (
      tester,
    ) async {
      final (_, fx, lot) = await openLotEdit(
        tester,
        settings: const AppSettings(autoArchiveFinishedLots: true),
      );
      await tester.enterText(_field('Weight'), '100');
      await endEditing(tester);
      await _tap(tester, find.byTooltip('Save'));

      expect(find.text('Bag finished'), findsNothing); // no dialog
      expect(find.text('Bag finished and archived'), findsOneWidget);
      expect((await fx.readLot(lot)).archived, isTrue);

      await _tapText(tester, 'Undo');
      expect((await fx.readLot(lot)).archived, isFalse);
      expect(find.text('Archived bags'), findsNothing);
    });
  });

  group('discard changes', () {
    testWidgets('dirty form asks; Keep editing stays, Discard leaves', (
      tester,
    ) async {
      await _openStock(tester);
      await _tap(tester, find.byTooltip('Add coffee'));
      await tester.enterText(_field('Name'), 'Typed');
      await endEditing(tester);
      await tester.pump(); // rebuild with canPop false
      await _back(tester);
      expect(find.text('Discard changes?'), findsOneWidget);

      await _tapText(tester, 'Keep editing');
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('New coffee'), findsOneWidget);
      expect(find.text('Typed'), findsOneWidget);

      await _back(tester);
      await _tapText(tester, 'Discard');
      expect(find.text('New coffee'), findsNothing);
      expect(find.text('No coffees yet'), findsOneWidget);
    });
  });

  group('Italian and dark', () {
    testWidgets('price is prefilled as 12,50 and round-trips through save', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await (db.update(db.lots)..where((t) => t.id.equals(lot))).write(
        const LotsCompanion(price: Value(12.5)),
      );
      await _openStock(tester, db: db, settings: _it);
      await _openFirstCoffee(tester);
      await _tap(tester, find.byType(LotTile));
      expect(find.text('Modifica sacchetto'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(_field('Prezzo')).controller?.text,
        '12,50',
      );
      await _tap(tester, find.byTooltip('Salva'));
      expect(tester.takeException(), isNull);
      expect(find.text('Modifica sacchetto'), findsNothing);
      expect((await db.select(db.lots).getSingle()).price, 12.5);
    });
  });
}
