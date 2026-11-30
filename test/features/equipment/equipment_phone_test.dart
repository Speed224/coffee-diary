import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Phone-size (360x640, never the tall view) tests for the equipment and
/// catalog-value screens: long forms, scrolled-out fields, handed buttons.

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

void main() {
  group('method form at phone size', () {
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
  });

  group('recipe form at phone size', () {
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
  });

  group('catalog value form at phone size', () {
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
  });
}
