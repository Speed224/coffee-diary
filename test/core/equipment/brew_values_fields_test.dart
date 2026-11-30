import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/brew_values_fields.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<BrewMethod> _builtIn(AppDatabase db, String key) => (db.select(
  db.brewMethods,
)..where((t) => t.id.equals('method:$key'))).getSingle();

Future<AppDatabase> _pump(
  WidgetTester tester,
  AppDatabase db,
  BrewMethod method,
  BrewValuesController controller, {
  String? locale,
}) => pumpApp(
  tester,
  Scaffold(
    body: SingleChildScrollView(
      child: BrewValuesFields(method: method, controller: controller),
    ),
  ),
  locale: locale == null ? null : Locale(locale),
  db: db,
);

Finder _text(String label) => find.widgetWithText(TextFormField, label);

double _top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

void main() {
  group('fields follow the method config', () {
    testWidgets('espresso: enum order, yield, no water', (tester) async {
      useTallView(tester);
      final db = createTestDb();
      final c = BrewValuesController(locale: 'en');
      await _pump(tester, db, await _builtIn(db, 'espresso'), c);
      expect(_text('Dose'), findsOneWidget);
      expect(_text('Yield'), findsOneWidget);
      expect(_text('Water temperature'), findsOneWidget);
      expect(find.widgetWithText(InputDecorator, 'Grinder'), findsOneWidget);
      expect(_text('Grind setting'), findsOneWidget);
      expect(_text('Water'), findsNothing);
      final tops = [
        _top(tester, _text('Dose')),
        _top(tester, _text('Yield')),
        _top(tester, _text('Water temperature')),
        _top(tester, find.widgetWithText(InputDecorator, 'Grinder')),
        _top(tester, _text('Grind setting')),
      ];
      expect(tops, [...tops]..sort());
      expect(tops.toSet(), hasLength(5));
    });

    testWidgets('v60: water, no yield, no timer fields', (tester) async {
      useTallView(tester);
      final db = createTestDb();
      final c = BrewValuesController(locale: 'en');
      await _pump(tester, db, await _builtIn(db, 'v60'), c);
      expect(_text('Water'), findsOneWidget);
      expect(_text('Yield'), findsNothing);
      expect(find.text('Bloom'), findsNothing);
      expect(find.text('Pours'), findsNothing);
    });
  });

  group('ratio line', () {
    testWidgets('updates while the user types', (tester) async {
      useTallView(tester);
      final db = createTestDb();
      final c = BrewValuesController(locale: 'en');
      await _pump(tester, db, await _builtIn(db, 'v60'), c);
      expect(find.textContaining('Ratio'), findsNothing);
      await tester.enterText(_text('Dose'), '15');
      await tester.enterText(_text('Water'), '250');
      await tester.pump();
      expect(find.text('Ratio 1:16.7'), findsOneWidget);
      await tester.enterText(_text('Water'), '225');
      await tester.pump();
      expect(find.text('Ratio 1:15'), findsOneWidget);
      await tester.enterText(_text('Water'), '');
      await tester.pump();
      expect(find.textContaining('Ratio'), findsNothing);
    });
  });

  group('BrewValuesController', () {
    test('Italian load writes 15,5 and toValues round-trips', () {
      final c = BrewValuesController(locale: 'it');
      c.load(
        const BrewValues(
          doseGrams: 15.5,
          waterGrams: 250,
          beverageGrams: 36.5,
          waterTempC: 93,
          grinderId: 'g1',
          grindSetting: '  12 clicks ',
        ),
      );
      expect(c.textOf(BrewField.dose).text, '15,5');
      expect(c.textOf(BrewField.water).text, '250');
      expect(c.textOf(BrewField.beverage).text, '36,5');
      expect(c.textOf(BrewField.temperature).text, '93');
      final v = c.toValues();
      expect(v.doseGrams, 15.5);
      expect(v.waterGrams, 250);
      expect(v.beverageGrams, 36.5);
      expect(v.waterTempC, 93);
      expect(v.grinderId, 'g1');
      expect(v.grindSetting, '12 clicks');
    });

    test('empty and unparsable inputs become null', () {
      final c = BrewValuesController(locale: 'en');
      expect(c.toValues().doseGrams, isNull);
      c.textOf(BrewField.dose).text = 'abc';
      c.textOf(BrewField.grindSetting).text = '   ';
      final v = c.toValues();
      expect(v.doseGrams, isNull);
      expect(v.grindSetting, isNull);
    });
  });

  group('grinder inside the fields', () {
    Future<void> openGrinderSheet(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(InputDecorator, 'Grinder'));
      await tester.pumpAndSettle();
    }

    testWidgets('picking sets the controller and toValues', (tester) async {
      useTallView(tester);
      final db = createTestDb();
      final id = await Fixtures(db).grinder(name: 'Niche');
      final c = BrewValuesController(locale: 'en');
      await _pump(tester, db, await _builtIn(db, 'espresso'), c);
      await openGrinderSheet(tester);
      await tester.tap(find.widgetWithText(RadioListTile<Grinder?>, 'Niche'));
      await tester.pumpAndSettle();
      expect(c.grinderId, id);
      expect(c.toValues().grinderId, id);
      expect(find.text('Niche'), findsOneWidget);
    });
  });
}
