import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/reorder_handle.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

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
      await tapAndSettle(tester, _chip<FilterChip>('Coffee in cup'));
      // The icon sheet: tapping a library icon picks it and closes (R11).
      await tapPicker(tester, 'Icon');
      expect(find.text('Choose icon'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Kettle'));
      expect(find.text('Choose icon'), findsNothing);
      expect(find.widgetWithText(PickerField, 'Kettle'), findsOneWidget);
      await tapSave(tester);

      final saved = await _builtIn(db, BuiltInMethod.v60);
      expect(saved.name, isNull);
      expect(saved.icon, 'kettle');
      expect(saved.fields, isNot(contains(BrewField.beverage)));
      expect(saved.fields, isNot(contains(BrewField.pours)));
      expect(saved.fields, contains(BrewField.dose));
      expect(find.text('Brew methods'), findsWidgets);
    });
  });

  group('custom method', () {
    testWidgets('picks one emoji as its icon; two are refused inline', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.methodNew);
      await typeInto(tester, 'Name', 'Kalita');
      await tapPicker(tester, 'Icon');
      final emoji = find.widgetWithText(TextField, 'Emoji');

      await tester.enterText(emoji, '☕☕');
      await tester.pump();
      expect(find.text('Use a single emoji'), findsOneWidget);

      await tester.enterText(emoji, '👩‍🍳');
      await tester.pump();
      expect(find.text('Use a single emoji'), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Choose icon'), findsNothing);
      // The field shows the emoji (as text, untinted) and says "Emoji".
      expect(find.widgetWithText(PickerField, 'Emoji'), findsOneWidget);
      expect(find.text('👩‍🍳'), findsOneWidget);
      await tapSave(tester);

      final saved = await (db.select(
        db.brewMethods,
      )..where((t) => t.name.equals('Kalita'))).getSingle();
      expect(saved.icon, 'emoji:👩‍🍳');
      // The methods list draws it with the same view.
      await goTo(tester, AppRoutes.methods);
      expect(find.text('Kalita'), findsOneWidget);
      expect(find.text('👩‍🍳'), findsOneWidget);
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

  group('recipes', () {
    testWidgets('empty state then new espresso recipe with a new grinder', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, db: db, route: AppRoutes.recipes);
      expect(find.text('No recipes yet'), findsOneWidget);

      await tapAndSettle(tester, find.byTooltip('Add recipe'));
      expect(find.text('New recipe'), findsOneWidget);
      // First active method in order is V60: water and the yield (R10).
      expect(fieldOf('Water grams'), findsOneWidget);
      expect(fieldOf('Coffee in cup'), findsOneWidget);

      await tapPicker(tester, 'Method');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Espresso'),
      );
      expect(fieldOf('Water grams'), findsNothing);
      expect(fieldOf('Coffee in cup'), findsOneWidget);

      await typeInto(tester, 'Name', 'Morning shot');
      await typeInto(tester, 'Dose', '18');
      await typeInto(tester, 'Coffee in cup', '36');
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
  });

  testWidgets('V60 recipe plans the bloom water and ordered pours with the '
      'total (ADR-0047)', (tester) async {
    final db = await _open(tester, route: AppRoutes.recipes);
    await tapAndSettle(tester, find.byTooltip('Add recipe'));
    await typeInto(tester, 'Name', 'Three pours');
    await typeInto(tester, 'Dose', '15');
    await typeInto(tester, 'Blooming water', '40');
    final add = find.byTooltip('Add pour');
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(add);
      await tapAndSettle(tester, add);
    }
    await typeInto(tester, 'Pour 1', '100');
    await typeInto(tester, 'Pour 2', '50');
    await typeInto(tester, 'Pour 3', '110');
    expect(find.text('300 g'), findsOneWidget); // planned total
    // Remove the 50 g pour, then drag the last one to the top.
    await tester.ensureVisible(find.byTooltip('Delete').at(1));
    await tapAndSettle(tester, find.byTooltip('Delete').at(1));
    expect(find.text('250 g'), findsOneWidget);
    final handle = find.byIcon(Icons.drag_handle);
    await tester.timedDrag(
      handle.at(1),
      Offset(0, -tester.getSize(handle.first).height * 2),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();

    await tapSave(tester);
    final recipe = (await db.select(db.recipes).get()).single;
    expect(recipe.plan.bloomGrams, 40);
    expect(recipe.plan.pourGrams, [110, 100]);
  });

  testWidgets('recipe plan: focus is no edit; adding a pour asks before '
      'leaving', (tester) async {
    final db = createTestDb();
    final id = await Fixtures(db)
        .recipe('method:v60', name: 'Plan', plan: legacyRecipePlan(40, [100]));
    await _open(tester, db: db, route: AppRoutes.recipeEdit(id));
    await tester.tap(fieldOf('Pour 1'));
    await tester.pump();
    await goBack(tester);
    expect(find.byType(AlertDialog), findsNothing);

    await goTo(tester, AppRoutes.recipeEdit(id));
    await tester.ensureVisible(find.byTooltip('Add pour'));
    await tapAndSettle(tester, find.byTooltip('Add pour'));
    await goBack(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('recipe plan: screen readers move a pour with Move down', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final db = createTestDb();
    final id = await Fixtures(db).recipe(
      'method:v60',
      name: 'Plan',
      plan: legacyRecipePlan(null, [100, 50]),
    );
    await _open(tester, db: db, route: AppRoutes.recipeEdit(id));
    final handle = find.byType(ReorderHandle);
    final first = tester.getSemantics(handle.first);
    expect(first.label, 'Pour 1');
    expect(
      [for (final a in first.getSemanticsData().customSemanticsActionIds!) a],
      [
        CustomSemanticsAction.getIdentifier(
          const CustomSemanticsAction(label: 'Move down'),
        ),
      ],
      reason: 'the first pour only moves down',
    );
    first.owner!.performAction(
      first.id,
      SemanticsAction.customAction,
      first.getSemanticsData().customSemanticsActionIds!.single,
    );
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect((await db.select(db.recipes).getSingle()).plan.pourGrams, [50, 100]);
    semantics.dispose();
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
  });

  group('themes and handedness', () {
    for (final route in [AppRoutes.recipeNew()]) {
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
