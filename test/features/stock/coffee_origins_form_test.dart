import 'package:coffee_diary/core/ui/split_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart' show endEditing;
import '../../helpers/pump_app.dart';

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

void main() {
  testWidgets('a second origin: the split bar and species mix appear, save '
      'keeps both origins (R20)', (tester) async {
    useTallView(tester);
    final db = await pumpCoffeeDiary(tester);
    await tapNavDestination(tester, 'Stock');
    await tester.tap(find.byTooltip('Add coffee'));
    await _settle(tester);

    // A single origin: no percentage, no bar, no remove button.
    expect(find.byType(SplitBar), findsNothing);
    expect(find.text('Share'), findsNothing);
    expect(find.byTooltip('Remove origin'), findsNothing);

    await tester.enterText(_field('Name'), 'House');
    await endEditing(tester);
    await tester.ensureVisible(find.text('Add an origin'));
    await tester.tap(find.text('Add an origin'));
    await _settle(tester);
    expect(find.text('Share'), findsNWidgets(2));
    expect(find.byTooltip('Remove origin'), findsNWidgets(2));

    // Species for both blocks.
    for (final (i, species) in ['Arabica', 'Robusta'].indexed) {
      final add = find.text('+ Species').first;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await _settle(tester);
      await tester.tap(find.text(species).last);
      await _settle(tester);
      expect(i, lessThan(2));
    }

    // 70 on the first; the second gets the rest.
    await tester.ensureVisible(_field('Share').first);
    await tester.enterText(_field('Share').first, '70');
    await endEditing(tester);
    await _settle(tester);
    expect(find.byType(SplitBar), findsOneWidget);
    expect(find.text('Arabica 70 % · Robusta 30 %'), findsOneWidget);

    await tester.tap(find.byTooltip('Save'));
    await _settle(tester);

    final origins = await db.select(db.coffeeOrigins).get()
      ..sort((a, b) => a.position.compareTo(b.position));
    expect(origins.map((o) => (o.position, o.percent)), [(0, 70), (1, null)]);
    final items = await db.select(db.coffeeOriginItems).get();
    expect(items.map((l) => l.itemId).toSet(), {
      'species:arabica',
      'species:robusta',
    });
    // The detail shows the blend.
    expect(find.text('Arabica 70 % · Robusta 30 %'), findsOneWidget);
  });

  testWidgets('a blank second origin is dropped on save: one origin, no '
      'percent (R20)', (tester) async {
    useTallView(tester);
    final db = await pumpCoffeeDiary(tester);
    await tapNavDestination(tester, 'Stock');
    await tester.tap(find.byTooltip('Add coffee'));
    await _settle(tester);
    await tester.enterText(_field('Name'), 'Solo');
    await endEditing(tester);
    await tester.ensureVisible(find.text('Add an origin'));
    await tester.tap(find.text('Add an origin'));
    await _settle(tester);

    final add = find.text('+ Species').first;
    await tester.ensureVisible(add);
    await tester.tap(add);
    await _settle(tester);
    await tester.tap(find.text('Arabica').last);
    await _settle(tester);
    await tester.ensureVisible(_field('Share').first);
    await tester.enterText(_field('Share').first, '70');
    await endEditing(tester);
    await _settle(tester);

    await tester.tap(find.byTooltip('Save'));
    await _settle(tester);
    expect(tester.takeException(), isNull);

    final origins = await db.select(db.coffeeOrigins).get();
    expect(origins.map((o) => (o.position, o.percent)), [(0, null)]);
    expect((await db.select(db.coffeeOriginItems).get()).map((l) => l.itemId), [
      'species:arabica',
    ]);
  });
}
