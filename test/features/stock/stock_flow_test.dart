import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/stock/ui/widgets/lot_tile.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

Finder _lotMenu(int index) => find
    .descendant(
      of: find.byType(LotTile),
      matching: find.byIcon(Icons.more_vert),
    )
    .at(index);

Finder _sheetSearch() => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.byType(TextField),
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
      await _tapText(tester, 'Add coffee');
      expect(find.text('New coffee'), findsOneWidget);

      await tester.enterText(_field('Name'), 'Yirgacheffe');
      await _tapPicker(tester, 'Origin');
      await _tap(
        tester,
        find.widgetWithText(RadioListTile<CatalogItem?>, 'Ethiopia'),
      );
      expect(find.text('Ethiopia'), findsOneWidget);
      await tester.enterText(_field('Weight'), '250');
      await _tapText(tester, 'Save');

      // Lands on the detail of the new coffee.
      expect(find.text('Yirgacheffe'), findsOneWidget);
      expect(find.text('Origin: Ethiopia', findRichText: true), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);

      await _back(tester);
      expect(find.text('Yirgacheffe'), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);
      expect(find.textContaining('Ethiopia'), findsOneWidget);
    });

    testWidgets('custom origin created on the spot is selected', (
      tester,
    ) async {
      final db = await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await tester.enterText(_field('Name'), 'Mystery');
      await _tapPicker(tester, 'Origin');
      await tester.enterText(_sheetSearch(), 'Narnia');
      await tester.pumpAndSettle();
      await _tapText(tester, 'Add “Narnia”');
      // The single-choice sheet closes with the new value selected.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Narnia'), findsOneWidget);
      await _tapText(tester, 'Save');

      expect(find.text('Origin: Narnia', findRichText: true), findsOneWidget);
      final customs = await (db.select(
        db.catalogItems,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      expect(
        customs.where((i) => i.kind == CatalogKind.origin && i.label != null),
        hasLength(1),
      );
    });

    testWidgets('weight left empty creates a coffee without bags', (
      tester,
    ) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await tester.enterText(_field('Name'), 'No bag yet');
      await _tapText(tester, 'Save');
      expect(find.text('No bags yet'), findsOneWidget);
      await _back(tester);
      // In-stock filter hides a coffee without active bags.
      expect(find.text('Nothing in stock'), findsOneWidget);
      await _tapText(tester, 'All');
      expect(find.text('No bag yet'), findsOneWidget);
      expect(find.text('No bags in stock'), findsOneWidget);
    });

    testWidgets('empty name is rejected with the Required message', (
      tester,
    ) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await _tapText(tester, 'Save');
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New coffee'), findsOneWidget);
    });

    testWidgets('weight out of range is rejected', (tester) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await tester.enterText(_field('Name'), 'X');
      await tester.enterText(_field('Weight'), '0');
      await _tapText(tester, 'Save');
      expect(find.text('Enter a value from 1 to 100,000'), findsOneWidget);
      expect(find.text('New coffee'), findsOneWidget);
    });

    testWidgets('multi-choice varieties and flavors are shown joined', (
      tester,
    ) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await tester.enterText(_field('Name'), 'Blend');
      await _tapPicker(tester, 'Varieties');
      await _tapText(tester, 'Bourbon');
      await _tapText(tester, 'Gesha');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Bourbon, Gesha'), findsOneWidget);
      await _tapText(tester, 'Save');
      expect(
        find.text('Varieties: Bourbon, Gesha', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('stock list', () {
    testWidgets('search and In stock / All filter', (tester) async {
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

      await _tapText(tester, 'All');
      expect(find.text('Kenya AA'), findsOneWidget);
      expect(find.text('Geisha'), findsOneWidget);

      await tester.enterText(find.byType(SearchBar), 'panama');
      await tester.pumpAndSettle();
      expect(find.text('Kenya AA'), findsNothing);
      expect(find.text('Geisha'), findsOneWidget);

      await tester.enterText(find.byType(SearchBar), 'wendel');
      await tester.pumpAndSettle();
      expect(find.text('Kenya AA'), findsOneWidget);
      expect(find.text('Geisha'), findsNothing);

      await tester.enterText(find.byType(SearchBar), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No results'), findsOneWidget);
    });

    testWidgets('shows low, finished and overdrawn badges', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      for (final (name, dose) in [
        ('LowCoffee', 210.0),
        ('FinishedCoffee', 250.0),
        ('OverdrawnCoffee', 300.0),
        ('OkCoffee', 10.0),
      ]) {
        final (_, lot) = await _seed(fx, name: name, roaster: null);
        await fx.brew(lot, dose);
      }
      await _openStock(tester, db: db);
      expect(find.text('Low'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Overdrawn'), findsOneWidget);
      expect(find.text('40 of 250 g left'), findsOneWidget);
      expect(find.text('0 of 250 g left'), findsOneWidget);
      expect(find.text('-50 of 250 g left'), findsOneWidget);
      expect(find.text('240 of 250 g left'), findsOneWidget);
    });

    testWidgets('empty database shows the empty state and no controls', (
      tester,
    ) async {
      await _openStock(tester);
      expect(find.text('No coffees yet'), findsOneWidget);
      expect(find.byType(SearchBar), findsNothing);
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

    testWidgets('archive and unarchive move a bag between sections', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      expect(find.text('Archived bags'), findsNothing);

      await _tap(tester, _lotMenu(0));
      await _tapText(tester, 'Archive');
      expect((await fx.readLot(lot)).archived, isTrue);
      expect(find.text('Archived bags'), findsOneWidget);
      expect(find.text('Bags'), findsNothing);

      await _tap(tester, _lotMenu(0));
      await _tapText(tester, 'Unarchive');
      expect((await fx.readLot(lot)).archived, isFalse);
      expect(find.text('Archived bags'), findsNothing);
      expect(find.text('Bags'), findsOneWidget);
    });

    testWidgets('archived-only coffee leaves In stock, stays under All', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      await _tap(tester, _lotMenu(0));
      await _tapText(tester, 'Archive');
      await _back(tester);
      expect(find.text('Nothing in stock'), findsOneWidget);
      await _tapText(tester, 'All');
      expect(find.text('Kenya AA'), findsOneWidget);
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

    testWidgets('delete blocked by brews shows the localized message', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await fx.brew(lot, 18);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);

      await _tap(tester, _appBarMenu());
      await _tapText(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Brews in your diary use it, so it can’t be deleted. Archive the bag instead.',
        ),
        findsOneWidget,
      );
      expect(await db.select(db.coffees).get(), hasLength(1));
      expect(find.text('Kenya AA'), findsWidgets);
    });

    testWidgets('delete bag blocked by brews shows the message in Italian', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (_, lot) = await _seed(fx);
      await fx.brew(lot, 18);
      await _openStock(tester, db: db, settings: _it);
      await _openFirstCoffee(tester);

      await _tap(tester, _lotMenu(0));
      await _tapText(tester, 'Elimina');
      expect(find.text('Eliminare questo sacchetto?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Elimina'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Alcune estrazioni del diario lo usano, quindi non si può eliminare. Archivia il sacchetto.',
        ),
        findsOneWidget,
      );
      expect(await db.select(db.lots).get(), hasLength(1));
    });

    testWidgets('delete a bag without brews removes it', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (coffee, _) = await _seed(fx);
      await fx.lot(coffee, weight: 500);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      await _tap(tester, _lotMenu(0));
      await _tapText(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(await db.select(db.lots).get(), hasLength(1));
    });

    testWidgets('detail of a coffee without bags shows the hint', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).coffee(name: 'Empty');
      await _openStock(tester, db: db);
      await _tapText(tester, 'All');
      await _openFirstCoffee(tester);
      expect(find.text('No bags yet'), findsOneWidget);
      expect(find.text('Add bag'), findsOneWidget);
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

    testWidgets('weight below used grams warns without blocking', (
      tester,
    ) async {
      await openLotEdit(tester);
      await tester.enterText(_field('Weight'), '50');
      await tester.pumpAndSettle();
      expect(
        find.text('Brews already used 100 g, more than this weight.'),
        findsOneWidget,
      );
    });

    testWidgets('auto-archive off: dialog proposes archiving', (tester) async {
      final (_, fx, lot) = await openLotEdit(tester);
      await tester.enterText(_field('Weight'), '100');
      await _tapText(tester, 'Save');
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

    testWidgets('auto-archive off: declining keeps the bag active', (
      tester,
    ) async {
      final (_, fx, lot) = await openLotEdit(tester);
      await tester.enterText(_field('Weight'), '100');
      await _tapText(tester, 'Save');
      await _tapText(tester, 'Cancel');
      expect((await fx.readLot(lot)).archived, isFalse);
      expect((await fx.readLot(lot)).weightGrams, 100);
      expect(find.text('Finished'), findsOneWidget);
    });

    testWidgets('auto-archive on: archived with an Undo SnackBar', (
      tester,
    ) async {
      final (_, fx, lot) = await openLotEdit(
        tester,
        settings: const AppSettings(autoArchiveFinishedLots: true),
      );
      await tester.enterText(_field('Weight'), '100');
      await _tapText(tester, 'Save');

      expect(find.text('Bag finished'), findsNothing); // no dialog
      expect(find.text('Bag finished and archived'), findsOneWidget);
      expect((await fx.readLot(lot)).archived, isTrue);

      await _tapText(tester, 'Undo');
      expect((await fx.readLot(lot)).archived, isFalse);
      expect(find.text('Archived bags'), findsNothing);
    });

    testWidgets('a non-crossing edit shows neither prompt nor SnackBar', (
      tester,
    ) async {
      final (_, fx, lot) = await openLotEdit(tester);
      await tester.enterText(_field('Weight'), '300');
      await _tapText(tester, 'Save');
      expect(find.text('Bag finished'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect((await fx.readLot(lot)).weightGrams, 300);
      expect(find.text('200 of 300 g left'), findsOneWidget);
    });

    testWidgets('add bag from the detail screen', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await _seed(fx);
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      await _tapText(tester, 'Add bag');
      expect(find.text('New bag'), findsOneWidget);
      await tester.enterText(_field('Weight'), '500');
      await _tapText(tester, 'Save');
      expect(find.text('500 of 500 g left'), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);
    });
  });

  group('edit coffee', () {
    testWidgets('editing changes the name', (tester) async {
      final db = createTestDb();
      await _seed(Fixtures(db));
      await _openStock(tester, db: db);
      await _openFirstCoffee(tester);
      await _tap(tester, _appBarMenu());
      await _tapText(tester, 'Edit');
      expect(find.text('Edit coffee'), findsOneWidget);
      // No first-bag section when editing.
      expect(find.text('First bag'), findsNothing);
      await tester.enterText(_field('Name'), 'Kenya AB');
      await _tapText(tester, 'Save');
      expect(find.text('Kenya AB'), findsOneWidget);
      expect(find.text('Kenya AA'), findsNothing);
    });
  });

  group('discard changes', () {
    testWidgets('pristine form leaves without a dialog', (tester) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await _back(tester);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('New coffee'), findsNothing);
    });

    testWidgets('dirty form asks; Keep editing stays, Discard leaves', (
      tester,
    ) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      await tester.enterText(_field('Name'), 'Typed');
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

  group('Stock FAB', () {
    for (final h in Handedness.values) {
      testWidgets('Add coffee follows handedness $h', (tester) async {
        useTallView(tester, size: const Size(800, 1200));
        await pumpCoffeeDiary(tester, settings: AppSettings(handedness: h));
        await tapNavDestination(tester, 'Stock');
        final fab = find.widgetWithText(FloatingActionButton, 'Add coffee');
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        switch (h) {
          case Handedness.left:
            expect(rect.left, closeTo(Spacing.m, 0.5));
          case Handedness.center:
            expect(rect.center.dx, closeTo(400, 0.5));
          case Handedness.right:
            expect(rect.right, closeTo(800 - Spacing.m, 0.5));
        }
      });
    }

    testWidgets('is absent on the full-screen coffee form', (tester) async {
      await _openStock(tester);
      await _tapText(tester, 'Add coffee');
      expect(find.text('Add coffee'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(NavigationBar, skipOffstage: false), findsOneWidget);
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
      await _tapText(tester, 'Salva');
      expect(tester.takeException(), isNull);
      expect(find.text('Modifica sacchetto'), findsNothing);
      expect((await db.select(db.lots).getSingle()).price, 12.5);
    });

    testWidgets('stock list and forms render Italian labels', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final (coffee, lot) = await _seed(fx);
      await fx.linkBuiltIn(coffee, CatalogKind.origin, 'ET');
      await fx.brew(lot, 100);
      await _openStock(tester, db: db, settings: _it);

      expect(find.text('Aggiungi caffè'), findsOneWidget);
      expect(find.text('In scorta'), findsOneWidget);
      expect(find.textContaining('Etiopia'), findsOneWidget);
      expect(find.text('Ethiopia'), findsNothing);
      expect(find.text('150 su 250 g rimasti'), findsOneWidget);

      // Search matches the localized origin.
      await tester.enterText(find.byType(SearchBar), 'etiop');
      await tester.pumpAndSettle();
      expect(find.text('Kenya AA'), findsOneWidget);

      await _openFirstCoffee(tester);
      expect(find.text('Origine: Etiopia', findRichText: true), findsOneWidget);
      expect(find.text('Sacchetti'), findsOneWidget);
      await _tapText(tester, 'Aggiungi sacchetto');
      expect(find.text('Nuovo sacchetto'), findsOneWidget);
      expect(find.text('Peso'), findsOneWidget);
      await _back(tester);
      await _back(tester);

      await _tapText(tester, 'Aggiungi caffè');
      expect(find.text('Nuovo caffè'), findsOneWidget);
      expect(find.text('Primo sacchetto'), findsOneWidget);
      expect(find.text('Origine'), findsOneWidget);
      expect(find.text('Livello di tostatura'), findsOneWidget);
      await _tapText(tester, 'Salva');
      expect(find.text('Obbligatorio'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dark theme renders list, detail and forms', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      for (final (name, dose) in [('A', 300.0), ('B', 210.0), ('C', 250.0)]) {
        final (_, lot) = await _seed(fx, name: name);
        await fx.brew(lot, dose);
      }
      await _openStock(
        tester,
        db: db,
        settings: const AppSettings(themeMode: ThemeMode.dark),
      );
      expect(find.text('Overdrawn'), findsOneWidget);
      await _openFirstCoffee(tester);
      expect(find.text('Overdrawn'), findsOneWidget);
      await _tap(tester, find.byType(LotTile));
      expect(find.text('Edit bag'), findsOneWidget);
      await _back(tester);
      await _back(tester);
      await _tapText(tester, 'Add coffee');
      await _tapPicker(tester, 'Origin');
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('settings auto-archive tile', () {
    testWidgets('toggling persists the setting', (tester) async {
      final db = await pumpCoffeeDiary(tester);
      await tapNavDestination(tester, 'Settings');
      expect(
        (await SettingsRepository(db).load()).autoArchiveFinishedLots,
        isFalse,
      );
      await _tapText(tester, 'Archive finished bags');
      expect(
        (await SettingsRepository(db).load()).autoArchiveFinishedLots,
        isTrue,
      );
      await _tapText(tester, 'Archive finished bags');
      expect(
        (await SettingsRepository(db).load()).autoArchiveFinishedLots,
        isFalse,
      );
    });
  });
}
