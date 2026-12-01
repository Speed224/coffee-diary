import 'package:coffee_diary/app/router.dart';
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
  });

  group('recipe form at phone size', () {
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

  group('catalog value form at phone size', () {});

  group('lists at phone size', () {});
}
