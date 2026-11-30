import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

const _it = AppSettings(locale: Locale('it'));

final _en = lookupAppLocalizations(const Locale('en'));

/// Opens the real app (tall view) and optionally pushes [route].
Future<AppDatabase> _open(
  WidgetTester tester, {
  AppDatabase? db,
  AppSettings settings = const AppSettings(),
  String? route,
}) async {
  useTallView(tester);
  final database = await pumpCoffeeDiary(tester, db: db, settings: settings);
  if (route != null) await goTo(tester, route);
  return database;
}

Future<BrewMethod> _builtIn(AppDatabase db, BuiltInMethod m) => (db.select(
  db.brewMethods,
)..where((t) => t.builtInKey.equals(m.name))).getSingle();

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Finder _chip<T extends Widget>(String label) => find.widgetWithText(T, label);

bool _chipLocked(WidgetTester tester, String label) =>
    tester.widget<FilterChip>(_chip<FilterChip>(label)).onSelected == null;

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  group('settings navigation', () {
    testWidgets('equipment rows and every coffee list open their screen', (
      tester,
    ) async {
      await _open(tester);
      await tapNavDestination(tester, 'Settings');
      expect(find.text('Equipment'), findsOneWidget);
      expect(find.text('Coffee lists'), findsOneWidget);

      for (final (row, title) in [
        ('Brew methods', 'Brew methods'),
        ('Grinders', 'Grinders'),
        ('Recipes', 'Recipes'),
        ('Origins', 'Origins'),
        ('Processes', 'Processes'),
        ('Roast levels', 'Roast levels'),
        ('Varieties', 'Varieties'),
        ('Flavor notes', 'Flavor notes'),
      ]) {
        await tapText(tester, row);
        expect(
          find.descendant(of: find.byType(AppBar), matching: find.text(title)),
          findsOneWidget,
          reason: row,
        );
        await goBack(tester);
        expect(tester.takeException(), isNull, reason: row);
      }
    });
  });

  group('methods list', () {
    testWidgets('lists the 9 built-ins in order, then customs A-Z', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).method(name: 'Zeta');
      await Fixtures(db).method(name: 'alpha');
      await _open(tester, db: db, route: AppRoutes.methods);

      final names = [
        for (final m in BuiltInMethod.values) _en.brewMethodName(m.name),
        'alpha',
        'Zeta',
      ];
      final tops = [for (final n in names) _top(tester, n)];
      expect(tops, orderedEquals([...tops]..sort()));
      for (final n in names) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('No recipes'), findsNWidgets(11));
    });

    testWidgets('hide Siphon moves it to Hidden, show brings it back', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      expect(find.text('Hidden'), findsNothing);

      await rowAction(tester, 'Siphon', 'Hide');
      expect(find.text('Hidden'), findsOneWidget);
      expect(_top(tester, 'Siphon'), greaterThan(_top(tester, 'Hidden')));
      expect((await _builtIn(db, BuiltInMethod.siphon)).archived, isTrue);

      await rowAction(tester, 'Siphon', 'Show');
      expect(find.text('Hidden'), findsNothing);
      expect((await _builtIn(db, BuiltInMethod.siphon)).archived, isFalse);
    });
  });

  group('built-in method form', () {
    testWidgets('has no name field, locks dose, saves icon and fields', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'V60');

      expect(fieldOf('Name'), findsNothing);
      expect(_chipLocked(tester, 'Dose'), isTrue);
      expect(
        tester.widget<FilterChip>(_chip<FilterChip>('Dose')).selected,
        isTrue,
      );
      expect(_chip<FilterChip>('Pours'), findsOneWidget);

      await tapAndSettle(tester, _chip<FilterChip>('Pours'));
      await tapAndSettle(tester, _chip<FilterChip>('Yield'));
      await tapAndSettle(tester, find.byTooltip('Kettle'));
      await tapSave(tester);

      final saved = await _builtIn(db, BuiltInMethod.v60);
      expect(saved.name, isNull);
      expect(saved.icon, 'kettle');
      expect(saved.fields, contains(BrewField.beverage));
      expect(saved.fields, isNot(contains(BrewField.pours)));
      expect(saved.fields, contains(BrewField.dose));
      expect(find.text('Brew methods'), findsWidgets);
    });

    testWidgets('reset to defaults restores pours after confirm', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await tapAndSettle(tester, _chip<FilterChip>('Pours'));
      await tapSave(tester);
      expect(
        (await _builtIn(db, BuiltInMethod.v60)).fields,
        isNot(contains(BrewField.pours)),
      );

      // Cancelling the confirm keeps the edit.
      await rowAction(tester, 'V60', 'Reset to defaults');
      expect(find.text('Reset this method?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(
        (await _builtIn(db, BuiltInMethod.v60)).fields,
        isNot(contains(BrewField.pours)),
      );

      await rowAction(tester, 'V60', 'Reset to defaults');
      await tapAndSettle(tester, _inDialog('Reset to defaults'));
      final reset = await _builtIn(db, BuiltInMethod.v60);
      expect(reset.fields, BuiltInMethod.v60.fields);
      expect(reset.icon, BuiltInMethod.v60.icon.name);
      expect(tester.takeException(), isNull);
    });
  });

  group('custom method', () {
    testWidgets('a blank name is rejected', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methodNew);
      await tapSave(tester);
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New method'), findsOneWidget);
      expect(
        await (db.select(
          db.brewMethods,
        )..where((t) => t.name.isNotNull())).get(),
        isEmpty,
      );
    });

    testWidgets('delete with 2 recipes confirms the count and cascades', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final id = await fx.method(name: 'Kalita');
      await fx.recipe(id, name: 'One');
      await fx.recipe(id, name: 'Two');
      final other = await fx.method(name: 'Other');
      await fx.recipe(other, name: 'Keep');
      await _open(tester, db: db, route: AppRoutes.methods);
      expect(find.text('2 recipes'), findsOneWidget);

      await rowAction(tester, 'Kalita', 'Delete');
      expect(find.text('Delete this method?'), findsOneWidget);
      expect(
        find.text('This method and its 2 recipes will be deleted.'),
        findsOneWidget,
      );
      await tapText(tester, 'Cancel');
      expect(find.text('Kalita'), findsOneWidget);

      await rowAction(tester, 'Kalita', 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(find.text('Kalita'), findsNothing);
      final recipes = await db.select(db.recipes).get();
      expect([for (final r in recipes) r.name], ['Keep']);
    });
  });

  group('grinders', () {
    testWidgets('empty state, then add, edit, archive, unarchive', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.grinders);
      expect(find.text('No grinders yet'), findsOneWidget);

      await tapText(tester, 'Add grinder');
      expect(find.text('New grinder'), findsOneWidget);
      await typeInto(tester, 'Name', ' Niche Zero ');
      await typeInto(tester, 'Notes', 'Zero retention\nsecond line');
      await tapSave(tester);

      expect(find.text('Niche Zero'), findsOneWidget);
      expect(find.text('Zero retention'), findsOneWidget);
      var rows = await db.select(db.grinders).get();
      expect(rows.single.name, 'Niche Zero');
      expect(rows.single.notes, 'Zero retention\nsecond line');

      await tapText(tester, 'Niche Zero');
      expect(find.text('Edit grinder'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(fieldOf('Name')).controller?.text,
        'Niche Zero',
      );
      await typeInto(tester, 'Name', 'Niche');
      await typeInto(tester, 'Notes', '');
      await tapSave(tester);
      expect(find.text('Niche'), findsOneWidget);
      expect(find.text('Zero retention'), findsNothing);
      rows = await db.select(db.grinders).get();
      expect(rows.single.name, 'Niche');
      expect(rows.single.notes, isNull);

      await rowAction(tester, 'Niche', 'Archive');
      expect(find.text('Archived'), findsOneWidget);
      expect((await db.select(db.grinders).get()).single.archived, isTrue);

      await rowAction(tester, 'Niche', 'Unarchive');
      expect(find.text('Archived'), findsNothing);
      expect((await db.select(db.grinders).get()).single.archived, isFalse);
    });

    testWidgets('delete of a grinder used by a recipe shows the in-use text', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final g = await fx.grinder(name: 'Niche');
      await fx.recipe(await fx.method(), grinderId: g);
      await _open(tester, db: db, route: AppRoutes.grinders);

      await rowAction(tester, 'Niche', 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(
        find.text('Recipes or brews use it. Archive it instead.'),
        findsOneWidget,
      );
      expect(find.text('Niche'), findsOneWidget);
      expect(await db.select(db.grinders).get(), hasLength(1));
    });
  });

  group('recipes', () {
    testWidgets('empty state then new espresso recipe with a new grinder', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.recipes);
      expect(find.text('No recipes yet'), findsOneWidget);

      await tapText(tester, 'Add recipe');
      expect(find.text('New recipe'), findsOneWidget);
      // First active method in order is V60: it has water and no yield.
      expect(fieldOf('Water'), findsOneWidget);
      expect(fieldOf('Yield'), findsNothing);

      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Espresso'),
      );
      expect(fieldOf('Water'), findsNothing);
      expect(fieldOf('Yield'), findsOneWidget);

      await typeInto(tester, 'Name', 'Morning shot');
      await typeInto(tester, 'Dose', '18');
      await typeInto(tester, 'Yield', '36');
      await typeInto(tester, 'Water temperature', '93');
      await typeInto(tester, 'Grind setting', '15');
      await tapPicker(tester, 'Grinder');
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        'Niche',
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'Add “Niche”');
      expect(find.text('Niche'), findsOneWidget); // picker value

      await tapSave(tester);
      expect(find.text('Morning shot'), findsOneWidget);
      expect(find.text('18 g · 36 g · 1:2 · 93 °C · Niche 15'), findsOneWidget);
      expect(find.text('Espresso'), findsOneWidget); // section header

      final grinder = (await db.select(db.grinders).get()).single;
      final recipe = (await db.select(db.recipes).get()).single;
      expect(recipe.grinderId, grinder.id);
      expect(recipe.waterGrams, isNull);
      expect(recipe.beverageGrams, 36);
      expect(recipe.waterTempC, 93);
    });

    testWidgets('name and dose are required', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.recipeNew());
      await tapSave(tester);
      expect(find.text('Required'), findsWidgets);
      expect(find.text('New recipe'), findsOneWidget);
      expect(await db.select(db.recipes).get(), isEmpty);

      await typeInto(tester, 'Name', 'Only name');
      await tapSave(tester);
      expect(find.text('New recipe'), findsOneWidget, reason: 'dose missing');
      expect(await db.select(db.recipes).get(), isEmpty);
    });

    testWidgets('delete asks first and removes the recipe', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final m = await _builtIn(db, BuiltInMethod.v60);
      await fx.recipe(m.id, name: 'Gone');
      await fx.recipe(m.id, name: 'Stays');
      await _open(tester, db: db, route: AppRoutes.recipes);

      await rowAction(tester, 'Gone', 'Delete');
      expect(find.text('Delete this recipe?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(find.text('Gone'), findsOneWidget);

      await rowAction(tester, 'Gone', 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(find.text('Gone'), findsNothing);
      expect(find.text('Stays'), findsOneWidget);
      expect(await db.select(db.recipes).get(), hasLength(1));
    });
  });

  group('discard guard', () {
    Future<void> expectGuard(WidgetTester tester, Finder form) async {
      await goBack(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tapText(tester, 'Keep editing');
      expect(form, findsOneWidget, reason: 'keep editing must stay');
      await goBack(tester);
      await tapAndSettle(tester, _inDialog('Discard'));
      expect(form, findsNothing);
    }

    testWidgets('method form: icon change alone', (tester) async {
      await _open(tester, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await tapAndSettle(tester, find.byTooltip('Cold'));
      await expectGuard(tester, find.text('Values to log'));
    });

    testWidgets('recipe form: method change alone', (tester) async {
      await _open(tester, route: AppRoutes.recipeNew());
      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Espresso'),
      );
      await expectGuard(tester, find.text('New recipe'));
    });
  });

  group('catalog values', () {
    Future<AppDatabase> openProcesses(
      WidgetTester tester, {
      AppDatabase? db,
      AppSettings settings = const AppSettings(),
    }) => _open(
      tester,
      db: db,
      settings: settings,
      route: AppRoutes.catalogValues(CatalogKind.process),
    );

    testWidgets('adding "lavato" is rejected in Italian', (tester) async {
      final db = createTestDb();
      await openProcesses(tester, db: db, settings: _it);
      await tapText(tester, 'Aggiungi valore');
      await typeInto(tester, 'Processo', 'lavato');
      await tapSave(tester, label: 'Salva');
      expect(find.text('Esiste già'), findsOneWidget);
      expect(
        await (db.select(
          db.catalogItems,
        )..where((t) => t.builtInKey.isNull())).get(),
        isEmpty,
      );
    });

    Future<(AppDatabase, String, String, String)> usedValue() async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final custom = await CatalogRepository(db)
          .createCustom(CatalogKind.process, 'Lactic');
      final a = await fx.coffee(name: 'Alpha coffee');
      final b = await fx.coffee(name: 'Beta coffee');
      await fx.lot(a);
      await fx.lot(b);
      await fx.link(a, custom.id);
      await fx.link(b, custom.id);
      return (db, custom.id, a, b);
    }

    testWidgets('replace with Washed: coffees are relinked and show it', (
      tester,
    ) async {
      final (db, id, a, b) = await usedValue();
      final fx = Fixtures(db);
      final washed = CatalogRepository.builtInId(CatalogKind.process, 'washed');
      await fx.link(b, washed); // already has the target: no PK clash
      final before = (await fx.readCoffee(a)).updatedAt;

      await openProcesses(tester, db: db);
      await rowAction(tester, 'Lactic', 'Delete');
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Washed'),
        ),
      );

      expect(find.text('Lactic'), findsNothing);
      expect(await fx.linksOf(a), {washed});
      expect(await fx.linksOf(b), {washed});
      expect((await fx.readCoffee(a)).updatedAt.isAfter(before), isTrue);
      expect(
        await (db.select(db.catalogItems)..where((t) => t.id.equals(id))).get(),
        isEmpty,
      );

      // The coffee detail now shows "Washed".
      await goBack(tester); // settings tab
      await tapNavDestination(tester, 'Stock');
      await tapAndSettle(tester, find.text('Alpha coffee'));
      expect(find.text('Process: Washed', findRichText: true), findsOneWidget);
      expect(find.textContaining('Lactic', findRichText: true), findsNothing);
    });

    testWidgets('an unknown kind redirects to Settings', (tester) async {
      await _open(tester, route: '/catalog/bogus');
      expect(find.text('Coffee lists'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('themes and handedness', () {
    for (final route in [AppRoutes.methods, AppRoutes.recipeNew()]) {
      testWidgets('dark theme renders $route without exceptions', (
        tester,
      ) async {
        final db = createTestDb();
        final fx = Fixtures(db);
        final g = await fx.grinder(name: 'Niche', archived: true);
        final m = await fx.method(name: 'Kalita', archived: true);
        await fx.recipe(m, name: 'R', grinderId: g, water: 250);
        await CatalogRepository(db).createCustom(CatalogKind.origin, 'Mine');
        await _open(
          tester,
          db: db,
          settings: const AppSettings(themeMode: ThemeMode.dark),
          route: route,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
