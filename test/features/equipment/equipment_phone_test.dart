import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/method_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Phone-size (360x640, never the tall view) tests for the equipment and
/// catalog-value screens: long forms, scrolled-out fields, handed buttons.

const _it = AppSettings(locale: Locale('it'));

Finder _scrollable() => find.byType(Scrollable).first;

Future<void> _scrollTop(WidgetTester tester) async {
  await tester.drag(_scrollable(), const Offset(0, 5000));
  await tester.pumpAndSettle();
}

Future<void> _scrollBottom(WidgetTester tester) async {
  await tester.drag(_scrollable(), const Offset(0, -5000));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.dragUntilVisible(finder, _scrollable(), const Offset(0, -200));
  await tester.pumpAndSettle();
}

/// Opens the real app at phone size and pushes [route].
Future<AppDatabase> _open(
  WidgetTester tester,
  String route, {
  AppDatabase? db,
  AppSettings settings = const AppSettings(),
}) async {
  usePhoneView(tester);
  final database = await pumpCoffeeDiary(tester, db: db, settings: settings);
  await goTo(tester, route);
  return database;
}

/// Taps Save from the top of the form, with a field focused so the keyboard
/// state is realistic, after a scroll-out, then returns to the top.
Future<void> _saveFromTop(WidgetTester tester, Finder focus) async {
  await _scrollTop(tester);
  expect(tester.takeException(), isNull, reason: 'scrolling back crashed');
  expect(focus, findsOneWidget, reason: 'field not rebuilt on top');
  await tester.showKeyboard(focus);
  await tapSave(tester);
  expect(tester.takeException(), isNull, reason: 'save crashed');
}

Finder _chip(String label) => find.widgetWithText(FilterChip, label);

void main() {
  group('method form at phone size', () {
    testWidgets('chips of alwaysOnFields are locked and selected', (
      tester,
    ) async {
      await _open(tester, AppRoutes.methodNew);
      final en = lookupAppLocalizations(const Locale('en'));
      expect(BrewField.alwaysOnFields, isNotEmpty);
      for (final f in BrewField.values) {
        final chip = tester.widget<FilterChip>(
          find.widgetWithText(FilterChip, brewFieldLabel(en, f)),
        );
        final always = BrewField.alwaysOnFields.contains(f);
        expect(chip.onSelected == null, always, reason: f.name);
        if (always) expect(chip.selected, isTrue, reason: f.name);
      }
    });

    testWidgets('a blank name scrolled out of view is reported', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.methodNew, db: db);
      await _scrollBottom(tester);
      await tapSave(tester); // Save is a bottom bar: always reachable
      await _scrollTop(tester);

      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New method'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
      expect(
        await (db.select(
          db.brewMethods,
        )..where((t) => t.name.isNotNull())).get(),
        isEmpty,
      );

      // Fix it from the same form and save.
      await typeInto(tester, 'Name', 'Kalita');
      await _saveFromTop(tester, fieldOf('Name'));
      expect(
        await (db.select(
          db.brewMethods,
        )..where((t) => t.name.isNotNull())).get(),
        hasLength(1),
      );
    });

    testWidgets('every chip is reachable and togglable', (tester) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.methodNew, db: db);
      await typeInto(tester, 'Name', 'Everything');
      for (final label in [
        'Water',
        'Yield',
        'Water temperature',
        'Grinder',
        'Grind setting',
        'Bloom',
        'Pours',
      ]) {
        await _reveal(tester, _chip(label));
        await tapAndSettle(tester, _chip(label));
      }
      // Water was on and is now off; yield, bloom and pours came on.
      await _scrollTop(tester);
      await tester.showKeyboard(fieldOf('Name'));
      await tapSave(tester);

      final m = await (db.select(
        db.brewMethods,
      )..where((t) => t.name.equals('Everything'))).getSingle();
      expect(m.fields, {
        BrewField.dose,
        BrewField.beverage,
        BrewField.bloom,
        BrewField.pours,
      });
      expect(m.ratioBasis, RatioBasis.beverage);
    });

    testWidgets('icon chips are reachable and one is saved', (tester) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.methods, db: db);
      await tapText(tester, 'V60');
      for (final tooltip in [
        'Cup',
        'Pour-over',
        'Machine',
        'Press',
        'Siphon',
        'Kettle',
        'Drop',
        'Cold',
      ]) {
        await _reveal(tester, find.byTooltip(tooltip));
        expect(find.byTooltip(tooltip), findsOneWidget);
      }
      await tapAndSettle(tester, find.byTooltip('Drop'));
      await tapSave(tester);
      final v60 = await (db.select(
        db.brewMethods,
      )..where((t) => t.builtInKey.equals('v60'))).getSingle();
      expect(v60.icon, 'drop');
    });

    testWidgets('built-in ratio chip appears and is reachable', (tester) async {
      await _open(tester, AppRoutes.methods);
      await tapText(tester, 'V60');
      await _reveal(tester, _chip('Yield'));
      await tapAndSettle(tester, _chip('Yield'));
      final basis = find.widgetWithText(ChoiceChip, 'Yield');
      await _reveal(tester, basis);
      await tapAndSettle(tester, basis);
      expect(tester.takeException(), isNull);
      expect(tester.widget<ChoiceChip>(basis).selected, isTrue);
    });
  });

  group('grinder form at phone size', () {
    testWidgets('a blank name is reported, then the fixed form saves', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.grinderNew, db: db);
      await typeInto(tester, 'Notes', 'Some notes');
      await _saveFromTop(tester, fieldOf('Name'));

      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New grinder'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
      expect((await db.select(db.grinders).get()).length, 0);

      await typeInto(tester, 'Name', 'Niche');
      await tapSave(tester);
      expect((await db.select(db.grinders).get()).length, 1);
    });
  });

  group('recipe form at phone size', () {
    testWidgets('unknown methodId falls back to the first active method', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.recipeNew(methodId: 'ghost'), db: db);
      expect(find.text('New recipe'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await typeInto(tester, 'Name', 'Fallback');
      await typeInto(tester, 'Dose', '18');
      await tapSave(tester);
      expect(tester.takeException(), isNull, reason: 'save crashed');

      final methods = await db.select(db.brewMethods).get();
      final first = sortMethods(
        methods,
        lookupAppLocalizations(const Locale('en')),
      ).firstWhere((m) => !m.archived);
      final r = (await db.select(db.recipes).get()).single;
      expect(r.methodId, first.id);
    });

    testWidgets('Back after an unknown methodId does not throw', (
      tester,
    ) async {
      await _open(tester, AppRoutes.recipeNew(methodId: 'ghost'));
      await goBack(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('New recipe'), findsNothing);
    });

    testWidgets('temperature 150 off screen blocks the save, no exception', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.recipeNew(), db: db);
      await typeInto(tester, 'Name', 'Hot');
      await typeInto(tester, 'Dose', '18');
      await _reveal(tester, fieldOf('Water temperature'));
      await tester.enterText(fieldOf('Water temperature'), '150');
      await tester.pump();
      await _saveFromTop(tester, fieldOf('Name'));

      expect(find.text('New recipe'), findsOneWidget);
      expect(find.text('Enter a value from 0 to 100'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
      expect((await db.select(db.recipes).get()).length, 0);

      await _reveal(tester, fieldOf('Water temperature'));
      await tester.enterText(fieldOf('Water temperature'), '93');
      await tester.pump();
      await _saveFromTop(tester, fieldOf('Name'));
      expect((await db.select(db.recipes).get()).length, 1);
    });

    testWidgets('a blank required name and an invalid value show together', (
      tester,
    ) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.recipeNew(), db: db);
      await _reveal(tester, fieldOf('Water temperature'));
      await tester.enterText(fieldOf('Water temperature'), '101');
      await tester.pump();
      await _saveFromTop(tester, fieldOf('Name'));
      expect(find.text('Required'), findsWidgets);
      expect(find.text('Enter a value from 0 to 100'), findsOneWidget);
      expect((await db.select(db.recipes).get()).length, 0);
    });

    testWidgets('full create flow with the grinder picker at phone size', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).grinder(name: 'Niche');
      await _open(tester, AppRoutes.recipeNew(), db: db);
      await typeInto(tester, 'Name', 'Phone');
      await typeInto(tester, 'Dose', '18');
      await typeInto(tester, 'Water', '300');
      await _reveal(tester, find.text('Grinder'));
      await tapPicker(tester, 'Grinder');
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<Grinder?>, 'Niche'),
      );
      await _reveal(tester, fieldOf('Notes'));
      await tester.enterText(fieldOf('Notes'), 'ok');
      await tester.pump();
      await _saveFromTop(tester, fieldOf('Name'));
      final r = (await db.select(db.recipes).get()).single;
      expect(r.grinderId, isNotNull);
      expect(r.notes, 'ok');
      expect(r.waterGrams, 300);
    });

    testWidgets('the method sheet is usable on a small screen', (tester) async {
      await _open(tester, AppRoutes.recipeNew());
      await tapPicker(tester, 'Method');
      // 9 built-ins do not fit: scroll the sheet to the last one.
      await tester.dragUntilVisible(
        find.widgetWithText(RadioListTile<BrewMethod>, 'Cold brew'),
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(SingleChildScrollView),
        ),
        const Offset(0, -100),
      );
      await tapAndSettle(
        tester,
        find.widgetWithText(RadioListTile<BrewMethod>, 'Cold brew'),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('catalog value form at phone size', () {
    testWidgets('a blank name and a duplicate are reported', (tester) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.catalogValueNew(CatalogKind.process));
      await _scrollBottom(tester);
      await tapSave(tester);
      await _scrollTop(tester);
      expect(find.text('Required'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);

      await typeInto(tester, 'Process', 'washed');
      await _saveFromTop(tester, fieldOf('Process'));
      expect(find.text('Already exists'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
      expect(
        await (db.select(
          db.catalogItems,
        )..where((t) => t.builtInKey.isNull())).get(),
        isEmpty,
      );
    });

    testWidgets('a valid value saves and lists', (tester) async {
      final db = createTestDb();
      await _open(tester, AppRoutes.catalogValues(CatalogKind.process), db: db);
      await tapText(tester, 'Add value');
      await typeInto(tester, 'Process', 'Thermal shock');
      await tapSave(tester);
      expect(find.text('Thermal shock'), findsOneWidget);
    });
  });

  group('lists at phone size', () {
    testWidgets('the last method row menu is tappable above the FAB', (
      tester,
    ) async {
      final db = createTestDb();
      await Fixtures(db).method(name: 'Zeta');
      await _open(tester, AppRoutes.methods, db: db);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      await rowAction(tester, 'Zeta', 'Hide');
      expect(find.text('Hidden'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the last catalog row menu is tappable above the FAB', (
      tester,
    ) async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      for (var i = 0; i < 12; i++) {
        await repo.createCustom(CatalogKind.flavor, 'Value ${i + 10}');
      }
      await _open(tester, AppRoutes.catalogValues(CatalogKind.flavor), db: db);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      await rowAction(tester, 'Value 21', 'Delete');
      expect(find.text('Delete this value?'), findsOneWidget);
    });

    final lists = <String, String Function(AppDatabase)>{
      'methods': (_) => AppRoutes.methods,
      'grinders': (_) => AppRoutes.grinders,
      'recipes': (_) => AppRoutes.recipes,
      'catalog values': (_) => AppRoutes.catalogValues(CatalogKind.process),
    };
    for (final h in Handedness.values) {
      for (final entry in lists.entries) {
        testWidgets('${entry.key}: add button is ${h.name}', (tester) async {
          final db = createTestDb();
          final fx = Fixtures(db);
          final g = await fx.grinder(name: 'Niche');
          final m = await fx.method(name: 'Kalita');
          await fx.recipe(m, grinderId: g);
          await CatalogRepository(db).createCustom(CatalogKind.process, 'Mine');
          await _open(
            tester,
            entry.value(db),
            db: db,
            settings: AppSettings(handedness: h),
          );
          final fab = tester.getRect(find.byType(FloatingActionButton));
          switch (h) {
            case Handedness.left:
              expect(fab.left, closeTo(16, 0.01));
            case Handedness.right:
              expect(fab.right, closeTo(360 - 16, 0.01));
            case Handedness.center:
              expect(fab.center.dx, closeTo(180, 0.01));
          }
        });
      }
    }
  });

  group('Italian at phone size renders without overflow', () {
    final screens = <String, String>{
      'methods': AppRoutes.methods,
      'method new': AppRoutes.methodNew,
      'grinders': AppRoutes.grinders,
      'grinder new': AppRoutes.grinderNew,
      'recipes': AppRoutes.recipes,
      'recipe new': AppRoutes.recipeNew(),
      'catalog values': '/catalog/process',
      'catalog value new': '/catalog/process/new',
    };
    for (final entry in screens.entries) {
      testWidgets(entry.key, (tester) async {
        final db = createTestDb();
        final fx = Fixtures(db);
        final g = await fx.grinder(
          name: 'Macinino con un nome molto molto lungo',
          notes: 'Una nota piuttosto lunga che potrebbe non entrare in riga',
          archived: true,
        );
        final m = await fx.method(
          name: 'Metodo personalizzato dal nome lunghissimo',
          archived: true,
        );
        await fx.recipe(m, name: 'Ricetta', grinderId: g, water: 250);
        await CatalogRepository(db)
            .createCustom(CatalogKind.process, 'Processo con nome molto lungo');
        await _open(tester, entry.value, db: db, settings: _it);
        expect(tester.takeException(), isNull);
        // The form's last element stays reachable.
        if (find.byType(SingleChildScrollView).evaluate().isNotEmpty) {
          await _scrollBottom(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Salva'), findsOneWidget);
        }
      });
    }

    testWidgets('built-in method form in Italian, all chips', (tester) async {
      await _open(tester, AppRoutes.methods, settings: _it);
      await tapText(tester, 'Espresso');
      await _scrollBottom(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Fasi del timer'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Dose'))
            .onSelected,
        isNull,
      );
      expect(BuiltInMethod.espresso.fields, contains(BrewField.beverage));
    });
  });
}
