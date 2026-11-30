import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Phone-size (360x640, no tall view) tests: a field that is scrolled out of
/// view must not break validation or saving.

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _scrollable() => find.byType(Scrollable).first;

Future<void> _scrollTop(WidgetTester tester) async {
  await tester.drag(_scrollable(), const Offset(0, 5000));
  await tester.pumpAndSettle();
}

bool _saveEnabled(WidgetTester tester) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
    .enabled;

/// Types [value] into the off-screen [label] field, then returns to the top
/// with Name focused and taps Save.
Future<void> _saveWithInvalid(
  WidgetTester tester,
  String label,
  String value,
) async {
  await _tap(tester, find.text('Add coffee'));
  await tester.enterText(_field('Name'), 'Phone coffee');
  await tester.dragUntilVisible(
    _field(label),
    _scrollable(),
    const Offset(0, -200),
  );
  await tester.enterText(_field(label), value);
  await tester.pump();
  // Scroll back first so Name is built again (a lazy list would drop it).
  await _scrollTop(tester);
  expect(tester.takeException(), isNull, reason: 'scrolling back crashed');
  expect(_field('Name'), findsOneWidget, reason: 'Name not rebuilt on top');
  await tester.showKeyboard(_field('Name'));
  await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
}

void main() {
  group('coffee form at phone size', () {
    testWidgets('first-bag weight 0 shows an error, no exception', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpCoffeeDiary(tester);
      await tapNavDestination(tester, 'Stock');
      await _saveWithInvalid(tester, 'Weight', '0');

      expect(tester.takeException(), isNull);
      expect(find.text('New coffee'), findsOneWidget); // still on the form
      expect(find.text('Enter a value from 1 to 100,000'), findsOneWidget);
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('threshold above 5000 shows an error, Save usable again', (
      tester,
    ) async {
      final db = createTestDb();
      usePhoneView(tester);
      await pumpCoffeeDiary(tester, db: db);
      await tapNavDestination(tester, 'Stock');
      await _saveWithInvalid(tester, 'Low-stock alert', '5001');

      expect(tester.takeException(), isNull);
      expect(find.text('New coffee'), findsOneWidget);
      expect(find.text('Enter a value from 0 to 5,000'), findsOneWidget);
      expect(_saveEnabled(tester), isTrue);
      expect(await db.select(db.coffees).get(), isEmpty);

      // Fixing the value lets the same form save.
      await tester.enterText(_field('Low-stock alert'), '500');
      await tester.pump();
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(tester.takeException(), isNull);
      expect(await db.select(db.coffees).get(), hasLength(1));
    });

    testWidgets('full add-coffee flow with a first bag', (tester) async {
      final db = createTestDb();
      usePhoneView(tester);
      await pumpCoffeeDiary(tester, db: db);
      await tapNavDestination(tester, 'Stock');
      await _tap(tester, find.text('Add coffee'));

      await tester.enterText(_field('Name'), 'Yirgacheffe');
      await tester.dragUntilVisible(
        find.widgetWithText(PickerField, 'Origin'),
        _scrollable(),
        const Offset(0, -200),
      );
      await _tap(tester, find.widgetWithText(PickerField, 'Origin'));
      // The list is taller than the sheet: narrow it with the search field.
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        'Ethiop',
      );
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(RadioListTile<CatalogItem?>, 'Ethiopia'),
      );
      await tester.dragUntilVisible(
        _field('Weight'),
        _scrollable(),
        const Offset(0, -200),
      );
      await tester.enterText(_field('Weight'), '250');
      await tester.pump();
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

      expect(tester.takeException(), isNull);
      expect(find.text('Yirgacheffe'), findsOneWidget);
      expect(find.text('250 of 250 g left'), findsOneWidget);
      expect(await db.select(db.lots).get(), hasLength(1));
    });
  });

  group('bag form at phone size', () {
    testWidgets('invalid price off screen blocks save without exception', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final coffee = await fx.coffee(name: 'Kenya AA');
      await fx.lot(coffee);
      usePhoneView(tester);
      await pumpCoffeeDiary(tester, db: db);
      await tapNavDestination(tester, 'Stock');
      await _tap(tester, find.byType(Card).first);
      await _tap(tester, find.text('Add bag'));

      await tester.enterText(_field('Weight'), '250');
      await tester.dragUntilVisible(
        _field('Price'),
        _scrollable(),
        const Offset(0, -200),
      );
      await tester.enterText(_field('Price'), '1000001');
      await tester.pump();
      await _scrollTop(tester);
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

      expect(tester.takeException(), isNull);
      expect(find.text('Enter a value from 0 to 1,000,000'), findsOneWidget);
      expect(_saveEnabled(tester), isTrue);
      expect(await db.select(db.lots).get(), hasLength(1));
    });
  });
}
