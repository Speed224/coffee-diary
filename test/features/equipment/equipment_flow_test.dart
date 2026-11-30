import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_method_config.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

const _it = AppSettings(locale: Locale('it'));

final _en = lookupAppLocalizations(const Locale('en'));
final _itL10n = lookupAppLocalizations(const Locale('it'));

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

Future<BrewMethod> _methodNamed(AppDatabase db, String name) =>
    (db.select(db.brewMethods)..where((t) => t.name.equals(name))).getSingle();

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

    testWidgets('Italian Settings rows are localized', (tester) async {
      await _open(tester, settings: _it);
      await tapNavDestination(tester, 'Impostazioni');
      expect(find.text('Attrezzatura'), findsOneWidget);
      expect(find.text('Elenchi del caffè'), findsOneWidget);
      await tapText(tester, 'Metodi di estrazione');
      expect(find.text('Metodi di estrazione'), findsWidgets);
      await goBack(tester);
      await tapText(tester, 'Processi');
      expect(find.text('Ancora nessun valore personalizzato'), findsOneWidget);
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

    testWidgets('Italian names and subtitles', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db).method(name: 'Kalita');
      await Fixtures(db).recipe(id);
      await _open(tester, db: db, settings: _it, route: AppRoutes.methods);

      for (final m in BuiltInMethod.values) {
        expect(find.text(_itL10n.brewMethodName(m.name)), findsOneWidget);
      }
      expect(find.text('1 ricetta'), findsOneWidget);
      expect(find.text('Nessuna ricetta'), findsNWidgets(9));
      expect(find.text('Aggiungi metodo'), findsOneWidget);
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

    testWidgets('a hidden custom method can be shown again', (tester) async {
      final db = createTestDb();
      await Fixtures(db).method(name: 'Kalita', archived: true);
      await _open(tester, db: db, route: AppRoutes.methods);
      expect(find.text('Hidden'), findsOneWidget);
      await rowAction(tester, 'Kalita', 'Show');
      expect(find.text('Hidden'), findsNothing);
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

    testWidgets('tapping the locked dose chip changes nothing', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await tester.tap(_chip<FilterChip>('Dose'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(
        (await _builtIn(db, BuiltInMethod.v60)).fields,
        contains(BrewField.dose),
      );
    });

    testWidgets('ratio chips show only when water and yield are both on', (
      tester,
    ) async {
      await _open(tester, route: AppRoutes.methods);
      await tapText(tester, 'V60'); // water, no yield
      expect(find.text('Ratio based on'), findsNothing);

      await tapAndSettle(tester, _chip<FilterChip>('Yield'));
      expect(find.text('Ratio based on'), findsOneWidget);
      expect(_chip<ChoiceChip>('Water'), findsOneWidget);
      expect(_chip<ChoiceChip>('Yield'), findsOneWidget);

      await tapAndSettle(tester, _chip<FilterChip>('Water'));
      expect(find.text('Ratio based on'), findsNothing);
    });

    testWidgets('picking the yield basis is saved', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await tapAndSettle(tester, _chip<FilterChip>('Yield'));
      await tapAndSettle(tester, _chip<ChoiceChip>('Yield'));
      await tapSave(tester);
      expect(
        (await _builtIn(db, BuiltInMethod.v60)).ratioBasis,
        RatioBasis.beverage,
      );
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

    testWidgets('reset keeps the hidden state', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await rowAction(tester, 'Moka pot', 'Hide');
      await rowAction(tester, 'Moka pot', 'Reset to defaults');
      await tapAndSettle(tester, _inDialog('Reset to defaults'));
      expect((await _builtIn(db, BuiltInMethod.moka)).archived, isTrue);
      expect(find.text('Hidden'), findsOneWidget);
    });

    testWidgets('built-ins offer no delete action', (tester) async {
      await _open(tester, route: AppRoutes.methods);
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.widgetWithText(ListTile, 'V60'),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Hide'), findsOneWidget);
      expect(find.text('Reset to defaults'), findsOneWidget);
    });

    testWidgets('Italian form renders with Italian labels', (tester) async {
      await _open(tester, settings: _it, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      expect(find.text('Valori da registrare'), findsOneWidget);
      expect(find.text('Fasi del timer'), findsOneWidget);
      expect(find.text('Icona'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('custom method', () {
    testWidgets('create "Kalita" with bloom', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'Add method');
      expect(find.text('New method'), findsOneWidget);
      // Defaults (P7): dose, water, temperature, grinder, grind setting.
      expect(_chipLocked(tester, 'Dose'), isTrue);
      expect(
        tester.widget<FilterChip>(_chip<FilterChip>('Bloom')).selected,
        isFalse,
      );
      expect(find.text('Ratio based on'), findsNothing);

      await typeInto(tester, 'Name', '  Kalita ');
      await tapAndSettle(tester, _chip<FilterChip>('Bloom'));
      await tapSave(tester);

      final method = await _methodNamed(db, 'Kalita');
      expect(method.builtInKey, isNull);
      expect(method.hasBloom, isTrue);
      expect(method.icon, 'cup');
      expect(find.text('Kalita'), findsOneWidget);
      expect(find.text('No recipes'), findsWidgets);
    });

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

    testWidgets('edit renames and changes fields', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db).method(name: 'Kalita');
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'Kalita');
      expect(find.text('Kalita'), findsWidgets);
      await typeInto(tester, 'Name', 'Kalita Wave');
      await tapAndSettle(tester, _chip<FilterChip>('Pours'));
      await tapSave(tester);

      expect(find.text('Kalita Wave'), findsOneWidget);
      final row = await (db.select(
        db.brewMethods,
      )..where((t) => t.id.equals(id))).getSingle();
      expect(row.name, 'Kalita Wave');
      expect(row.hasPours, isTrue);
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

    testWidgets('deleting a method without recipes says so', (tester) async {
      final db = createTestDb();
      await Fixtures(db).method(name: 'Kalita');
      await _open(tester, db: db, route: AppRoutes.methods);
      await rowAction(tester, 'Kalita', 'Delete');
      expect(find.text('This method will be deleted.'), findsOneWidget);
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

    testWidgets('a blank name is rejected', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.grinderNew);
      await tapSave(tester);
      expect(find.text('Required'), findsOneWidget);
      expect(await db.select(db.grinders).get(), isEmpty);
    });

    testWidgets('delete of an unused grinder asks and removes it', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).grinder(name: 'Old');
      await _open(tester, db: db, route: AppRoutes.grinders);
      await rowAction(tester, 'Old', 'Delete');
      expect(find.text('Delete this grinder?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(find.text('Old'), findsOneWidget);

      await rowAction(tester, 'Old', 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(find.text('Old'), findsNothing);
      expect(await db.select(db.grinders).get(), isEmpty);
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

    testWidgets('archived grinders are sorted by name in their section', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await fx.grinder(name: 'Zed');
      await fx.grinder(name: 'bravo', archived: true);
      await fx.grinder(name: 'alpha', archived: true);
      await _open(tester, db: db, route: AppRoutes.grinders);
      expect(_top(tester, 'Zed'), lessThan(_top(tester, 'Archived')));
      expect(_top(tester, 'alpha'), lessThan(_top(tester, 'bravo')));
      expect(_top(tester, 'Archived'), lessThan(_top(tester, 'alpha')));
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

    testWidgets('changing the method keeps values; hidden ones drop on save', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.recipeNew());
      await typeInto(tester, 'Name', 'Switcher');
      await typeInto(tester, 'Dose', '18');
      await typeInto(tester, 'Water', '300');
      await typeInto(tester, 'Water temperature', '92');

      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Espresso'),
      );
      // Dose and temperature stay typed; water is hidden but not lost yet.
      expect(find.text('18'), findsOneWidget);
      expect(find.text('92'), findsOneWidget);
      expect(find.text('300'), findsNothing);

      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'V60'),
      );
      expect(find.text('300'), findsOneWidget, reason: 'value was lost');

      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Espresso'),
      );
      await typeInto(tester, 'Yield', '36');
      await tapSave(tester);

      final r = (await db.select(db.recipes).get()).single;
      expect(r.doseGrams, 18);
      expect(r.beverageGrams, 36);
      expect(r.waterTempC, 92);
      expect(r.waterGrams, isNull, reason: 'hidden value must be dropped');
    });

    testWidgets('ratio line follows typing', (tester) async {
      await _open(tester, route: AppRoutes.recipeNew());
      expect(find.textContaining('Ratio'), findsNothing);
      await typeInto(tester, 'Dose', '20');
      await typeInto(tester, 'Water', '300');
      expect(find.text('Ratio 1:15'), findsOneWidget);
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

    testWidgets('an out-of-range temperature blocks the save', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.recipeNew());
      await typeInto(tester, 'Name', 'Hot');
      await typeInto(tester, 'Dose', '18');
      await typeInto(tester, 'Water temperature', '150');
      await tapSave(tester);
      expect(find.text('New recipe'), findsOneWidget);
      expect(await db.select(db.recipes).get(), isEmpty);
      expect(saveEnabled(tester), isTrue);
    });

    testWidgets('recipeNew with a methodId starts on that method', (
      tester,
    ) async {
      final db = createTestDb();
      final espresso = await _builtIn(db, BuiltInMethod.espresso);
      await _open(
        tester,
        db: db,
        route: AppRoutes.recipeNew(methodId: espresso.id),
      );
      expect(
        tester
            .widget<PickerField>(find.widgetWithText(PickerField, 'Method'))
            .value,
        'Espresso',
      );
      expect(fieldOf('Yield'), findsOneWidget);
      expect(fieldOf('Water'), findsNothing);
    });

    testWidgets('a hidden first method is skipped for the default', (
      tester,
    ) async {
      final db = createTestDb();
      await MethodsRepository(db)
          .setArchived(MethodsRepository.builtInId(BuiltInMethod.v60), true);
      await _open(tester, db: db, route: AppRoutes.recipeNew());
      expect(
        tester
            .widget<PickerField>(find.widgetWithText(PickerField, 'Method'))
            .value,
        'Chemex',
      );
    });

    testWidgets('edit shows stored values and saves changes', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final g = await fx.grinder(name: 'Niche');
      final m = await _builtIn(db, BuiltInMethod.v60);
      final id = await fx.recipe(
        m.id,
        name: 'Daily',
        dose: 15,
        water: 250,
        tempC: 94,
        grinderId: g,
        grindSetting: '20',
      );
      await _open(tester, db: db, route: AppRoutes.recipes);
      expect(
        find.text('15 g · 250 g · 1:16.7 · 94 °C · Niche 20'),
        findsOneWidget,
      );

      await tapText(tester, 'Daily');
      expect(find.text('Edit recipe'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('250'), findsOneWidget);
      expect(find.text('Niche'), findsOneWidget);

      await typeInto(tester, 'Name', 'Weekend');
      await typeInto(tester, 'Dose', '16.5');
      await tapSave(tester);

      expect(find.text('Weekend'), findsOneWidget);
      final r = await (db.select(
        db.recipes,
      )..where((t) => t.id.equals(id))).getSingle();
      expect(r.name, 'Weekend');
      expect(r.doseGrams, 16.5);
      expect(r.waterGrams, 250);
      expect(r.grinderId, g);
    });

    testWidgets('Italian edit round-trips decimals with a comma', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final m = await _builtIn(db, BuiltInMethod.v60);
      await fx.recipe(m.id, name: 'Daily', dose: 15.5, water: 250);
      await _open(tester, db: db, settings: _it, route: AppRoutes.recipes);
      expect(find.text('15,5 g · 250 g · 1:16,1'), findsOneWidget);
      await tapText(tester, 'Daily');
      expect(find.text('15,5'), findsOneWidget);
      await tapSave(tester, label: 'Salva');
      final r = (await db.select(db.recipes).get()).single;
      expect(r.doseGrams, 15.5);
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

    testWidgets('sections follow method order, rows sort by name', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final espresso = await _builtIn(db, BuiltInMethod.espresso);
      final v60 = await _builtIn(db, BuiltInMethod.v60);
      final custom = await fx.method(name: 'Kalita');
      await fx.recipe(custom, name: 'K1');
      await fx.recipe(espresso.id, name: 'E1', beverage: 36);
      await fx.recipe(v60.id, name: 'b');
      await fx.recipe(v60.id, name: 'A');
      await _open(tester, db: db, route: AppRoutes.recipes);
      final order = [
        _top(tester, 'V60'),
        _top(tester, 'A'),
        _top(tester, 'b'),
        _top(tester, 'Espresso'),
        _top(tester, 'E1'),
        _top(tester, 'Kalita'),
        _top(tester, 'K1'),
      ];
      expect(order, orderedEquals([...order]..sort()));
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

    testWidgets('method form: chip change alone', (tester) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await goBack(tester); // untouched: leaves at once
      expect(find.text('Discard changes?'), findsNothing);

      await tapText(tester, 'V60');
      await tapAndSettle(tester, _chip<FilterChip>('Pours'));
      await expectGuard(tester, find.text('Values to log'));
      expect(
        (await _builtIn(db, BuiltInMethod.v60)).fields,
        contains(BrewField.pours),
      );
    });

    testWidgets('method form: icon change alone', (tester) async {
      await _open(tester, route: AppRoutes.methods);
      await tapText(tester, 'V60');
      await tapAndSettle(tester, find.byTooltip('Cold'));
      await expectGuard(tester, find.text('Values to log'));
    });

    testWidgets('new custom method form: typed name', (tester) async {
      await _open(tester, route: AppRoutes.methodNew);
      await typeInto(tester, 'Name', 'Draft');
      await expectGuard(tester, find.text('New method'));
    });

    testWidgets('recipe form: typed name', (tester) async {
      await _open(tester, route: AppRoutes.recipeNew());
      await typeInto(tester, 'Name', 'Draft');
      await expectGuard(tester, find.text('New recipe'));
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

    testWidgets('recipe form: grinder pick alone sets the dirty flag', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).grinder(name: 'Niche');
      await _open(tester, db: db, route: AppRoutes.recipeNew());
      await tapPicker(tester, 'Grinder');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<Grinder?>, 'Niche'),
      );
      await expectGuard(tester, find.text('New recipe'));
    });

    testWidgets('recipe form: clearing the grinder on edit is a change', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final g = await fx.grinder(name: 'Niche');
      final m = await _builtIn(db, BuiltInMethod.v60);
      await fx.recipe(m.id, name: 'Daily', grinderId: g);
      await _open(tester, db: db, route: AppRoutes.recipes);
      await tapText(tester, 'Daily');
      await goBack(tester);
      expect(find.text('Discard changes?'), findsNothing);

      await tapText(tester, 'Daily');
      await tapPicker(tester, 'Grinder');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<Grinder?>, 'Not set'),
      );
      await expectGuard(tester, find.text('Edit recipe'));
    });

    testWidgets('grinder form', (tester) async {
      await _open(tester, route: AppRoutes.grinderNew);
      await typeInto(tester, 'Notes', 'x');
      await expectGuard(tester, find.text('New grinder'));
    });

    testWidgets('catalog value form', (tester) async {
      await _open(
        tester,
        route: AppRoutes.catalogValueNew(CatalogKind.process),
      );
      await typeInto(tester, 'Process', 'x');
      await expectGuard(tester, find.text('New value'));
    });

    testWidgets('Italian discard dialog', (tester) async {
      await _open(tester, settings: _it, route: AppRoutes.grinderNew);
      await typeInto(tester, 'Nome', 'x');
      await goBack(tester);
      expect(find.text('Scartare le modifiche?'), findsOneWidget);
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

    testWidgets('empty state, add, rename', (tester) async {
      final db = createTestDb();
      await openProcesses(tester, db: db);
      expect(find.text('No custom values yet'), findsOneWidget);
      expect(
        find.text('Values you add while editing a coffee appear here.'),
        findsOneWidget,
      );

      await tapText(tester, 'Add value');
      expect(find.text('New value'), findsOneWidget);
      await typeInto(tester, 'Process', ' Experimental ');
      await tapSave(tester);
      expect(find.text('Experimental'), findsOneWidget);
      expect(find.text('Not used'), findsOneWidget);
      // Built-ins are never listed.
      expect(find.text('Washed'), findsNothing);

      await tapText(tester, 'Experimental');
      expect(find.text('Edit value'), findsOneWidget);
      await typeInto(tester, 'Process', 'Experimental 2');
      await tapSave(tester);
      expect(find.text('Experimental 2'), findsOneWidget);
      final customs = await (db.select(
        db.catalogItems,
      )..where((t) => t.builtInKey.isNull())).get();
      expect(customs.single.label, 'Experimental 2');
    });

    testWidgets('renaming without change saves; own label is not a duplicate', (
      tester,
    ) async {
      final db = createTestDb();
      await CatalogRepository(db).createCustom(CatalogKind.process, 'Mine');
      await openProcesses(tester, db: db);
      await tapText(tester, 'Mine');
      await typeInto(tester, 'Process', 'MINE');
      await tapSave(tester);
      expect(find.text('Already exists'), findsNothing);
      expect(find.text('MINE'), findsOneWidget);
    });

    for (final dup in ['Washed', 'washed', '  WASHED ']) {
      testWidgets('adding "$dup" is rejected as a built-in duplicate (EN)', (
        tester,
      ) async {
        final db = createTestDb();
        await openProcesses(tester, db: db);
        await tapText(tester, 'Add value');
        await typeInto(tester, 'Process', dup);
        await tapSave(tester);
        expect(find.text('Already exists'), findsOneWidget);
        expect(find.text('New value'), findsOneWidget);
        expect(
          await (db.select(
            db.catalogItems,
          )..where((t) => t.builtInKey.isNull())).get(),
          isEmpty,
        );
      });
    }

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

    testWidgets('the EN built-in label is free in Italian', (tester) async {
      final db = createTestDb();
      await openProcesses(tester, db: db, settings: _it);
      await tapText(tester, 'Aggiungi valore');
      await typeInto(tester, 'Processo', 'Washed');
      await tapSave(tester, label: 'Salva');
      expect(find.text('Esiste già'), findsNothing);
      expect(find.text('Washed'), findsOneWidget);
    });

    testWidgets('a duplicate of another custom value is rejected on rename', (
      tester,
    ) async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      await repo.createCustom(CatalogKind.process, 'Alpha');
      await repo.createCustom(CatalogKind.process, 'Beta');
      await openProcesses(tester, db: db);
      await tapText(tester, 'Beta');
      await typeInto(tester, 'Process', 'alpha');
      await tapSave(tester);
      expect(find.text('Already exists'), findsOneWidget);
      expect(find.text('Edit value'), findsOneWidget);
    });

    testWidgets('a blank name is rejected', (tester) async {
      final db = createTestDb();
      await openProcesses(tester, db: db);
      await tapText(tester, 'Add value');
      await tapSave(tester);
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('delete of an unused value confirms first', (tester) async {
      final db = createTestDb();
      await CatalogRepository(db).createCustom(CatalogKind.process, 'Spare');
      await openProcesses(tester, db: db);

      await rowAction(tester, 'Spare', 'Delete');
      expect(find.text('Delete this value?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(find.text('Spare'), findsOneWidget);

      await rowAction(tester, 'Spare', 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(find.text('Spare'), findsNothing);
      expect(find.text('No custom values yet'), findsOneWidget);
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

    testWidgets('delete of a used value offers a replacement list', (
      tester,
    ) async {
      final (db, _, _, _) = await usedValue();
      await openProcesses(tester, db: db);
      expect(find.text('Used by 2 coffees'), findsOneWidget);

      await rowAction(tester, 'Lactic', 'Delete');
      expect(find.text('Replace “Lactic” in 2 coffees with…'), findsOneWidget);
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Remove from those coffees'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('Washed')),
        findsOneWidget,
      );
      // The value being deleted is not offered as its own replacement.
      expect(
        find.descendant(of: sheet, matching: find.text('Lactic')),
        findsNothing,
      );
    });

    testWidgets('dismissing the replace sheet changes nothing', (tester) async {
      final (db, id, a, _) = await usedValue();
      await openProcesses(tester, db: db);
      await rowAction(tester, 'Lactic', 'Delete');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Lactic'), findsOneWidget);
      expect(await Fixtures(db).linksOf(a), {id});
    });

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

    testWidgets('"Remove from those coffees" unlinks them', (tester) async {
      final (db, _, a, b) = await usedValue();
      await openProcesses(tester, db: db);
      await rowAction(tester, 'Lactic', 'Delete');
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Remove from those coffees'),
        ),
      );
      expect(find.text('Lactic'), findsNothing);
      expect(await Fixtures(db).linksOf(a), isEmpty);
      expect(await Fixtures(db).linksOf(b), isEmpty);
      expect(await db.select(db.coffees).get(), hasLength(2));
    });

    testWidgets('replace with another custom value', (tester) async {
      final (db, _, a, _) = await usedValue();
      final other = await CatalogRepository(db)
          .createCustom(CatalogKind.process, 'Other');
      await openProcesses(tester, db: db);
      await rowAction(tester, 'Lactic', 'Delete');
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Other'),
        ),
      );
      expect(await Fixtures(db).linksOf(a), {other.id});
      expect(find.text('Used by 2 coffees'), findsOneWidget);
    });

    testWidgets('Italian replace sheet and usage text', (tester) async {
      final (db, _, _, _) = await usedValue();
      await openProcesses(tester, db: db, settings: _it);
      expect(find.text('Usato da 2 caffè'), findsOneWidget);
      await rowAction(tester, 'Lactic', 'Elimina');
      expect(find.text('Sostituisci “Lactic” in 2 caffè con…'), findsOneWidget);
      expect(find.text('Rimuovi da quei caffè'), findsOneWidget);
      expect(find.text('Lavato'), findsOneWidget);
    });

    testWidgets('each kind lists only its own values', (tester) async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      await repo.createCustom(CatalogKind.origin, 'Atlantis');
      await repo.createCustom(CatalogKind.flavor, 'Plum jam');
      await _open(
        tester,
        db: db,
        route: AppRoutes.catalogValues(CatalogKind.flavor),
      );
      expect(find.text('Plum jam'), findsOneWidget);
      expect(find.text('Atlantis'), findsNothing);
    });

    testWidgets('an unknown kind redirects to Settings', (tester) async {
      await _open(tester, route: '/catalog/bogus');
      expect(find.text('Coffee lists'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('unknown kind on /new and /edit redirects too', (tester) async {
      await _open(tester, route: '/catalog/bogus/new');
      expect(find.text('Coffee lists'), findsOneWidget);
      await goTo(tester, '/catalog/bogus/abc/edit');
      expect(find.text('Coffee lists'), findsOneWidget);
    });
  });

  group('themes and handedness', () {
    for (final route in [
      AppRoutes.methods,
      AppRoutes.methodNew,
      AppRoutes.grinders,
      AppRoutes.grinderNew,
      AppRoutes.recipes,
      AppRoutes.recipeNew(),
      AppRoutes.catalogValues(CatalogKind.origin),
      AppRoutes.catalogValueNew(CatalogKind.origin),
    ]) {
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
