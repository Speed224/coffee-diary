import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// R22: the Suggestions page (ADR-0061, spec section 5.2 and 5.3).
void main() {
  late AppDatabase db;
  late Fixtures fx;
  late String coffee;
  late String lot;

  setUp(() async {
    db = createTestDb();
    fx = Fixtures(db);
    coffee = await fx.coffee(name: 'Kenya');
    lot = await fx.lot(coffee);
  });

  // A V60 brew on a 0-40 click grinder, fast (130 s) and unrated.
  Future<String> sourFast({String method = 'method:v60'}) async {
    final grinder = await fx.grinder(
      name: 'Comandante',
      clickMin: 0,
      clickMax: 40,
      clickStep: 1,
    );
    return fx.brew(
      lot,
      15,
      methodId: method,
      grinderId: grinder,
      water: 250,
      tempC: 93,
      grindClicks: 26,
      totalTimeMs: 130000,
    );
  }

  Future<void> open(WidgetTester tester, String route) async {
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, route);
  }

  final sheet = find.byType(BottomSheet);
  Finder inSheet(String text) =>
      find.descendant(of: sheet, matching: find.text(text));

  testWidgets('"How was it?" opens once; dismissed it saves nothing, the card '
      'button reopens it and a choice sharpens the suggestion', (tester) async {
    usePhoneView(tester);
    final id = await sourFast();
    await open(tester, AppRoutes.suggestions(coffeeIds: {coffee}));

    // Opened by itself, with the one-line explanations.
    expect(inSheet('How was it?'), findsOneWidget);
    expect(inSheet('Sour'), findsOneWidget);
    expect(
      inSheet('Stings like an unripe lemon, little sweetness'),
      findsOneWidget,
    );

    // Dismissed: nothing saved, not asked again, the time alone is read.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.text('Confidence: low'), findsOneWidget);
    expect((await db.select(db.brews).getSingle()).quickTaste, isNull);

    // The card button reopens it; "Sour" saves and the card updates in place.
    await tapAndSettle(tester, find.widgetWithText(TextButton, 'How was it?'));
    await tapAndSettle(tester, inSheet('Sour'));
    expect(sheet, findsNothing);
    expect(find.text('Confidence: high'), findsOneWidget);
    // Words first, the dial values on a smaller second line.
    expect(find.textContaining('Grind a little finer'), findsOneWidget);
    expect(find.textContaining('from 26 to 24'), findsOneWidget);
    expect(
      (await (db.select(
        db.brews,
      )..where((b) => b.id.equals(id))).getSingle()).quickTaste,
      'sour',
    );
  });

  testWidgets('a cup already tasted does not ask, and good is kept', (
    tester,
  ) async {
    useTallView(tester);
    final id = await sourFast();
    await db.customStatement(
      "UPDATE brews SET quick_taste = 'good' WHERE id = '$id'",
    );
    await open(tester, AppRoutes.suggestions(coffeeIds: {coffee}));
    expect(sheet, findsNothing);
    expect(find.text('Brew it the same way'), findsOneWidget);
    expect(find.text('Confidence: medium'), findsOneWidget);
    expect(find.text('Brew it like this'), findsOneWidget);
  });

  testWidgets('the lightbulb on the brew detail opens the page', (
    tester,
  ) async {
    useTallView(tester);
    final id = await sourFast();
    await db.customStatement(
      "UPDATE brews SET quick_taste = 'sour' WHERE id = '$id'",
    );
    await open(tester, AppRoutes.brew(id));
    await tapAndSettle(tester, find.byTooltip('Suggestions'));
    expect(find.text('For your next brew'), findsOneWidget);
    expect(find.text('Trials'), findsOneWidget);
  });

  testWidgets('"Brew it like this" opens the form with the change applied '
      'and says what is different this time', (tester) async {
    useTallView(tester);
    final id = await sourFast();
    await db.customStatement(
      "UPDATE brews SET quick_taste = 'sour' WHERE id = '$id'",
    );
    await open(tester, AppRoutes.suggestions(coffeeIds: {coffee}));
    await tapAndSettle(tester, find.text('Brew it like this'));

    expect(
      find.textContaining('This time: grind a little finer'),
      findsOneWidget,
    );
    await tapSave(tester);
    final brews = await db.select(db.brews).get();
    expect(brews, hasLength(2));
    final again = brews.singleWhere((b) => b.id != id);
    expect(again.grindClicks, 24);
    expect(again.waterGrams, 250);
    expect(again.quickTaste, isNull);
  });

  testWidgets('a method without a style shows the inline block and opens the '
      'method', (tester) async {
    useTallView(tester);
    await fx.brew(lot, 18, methodId: 'method:espresso', beverage: 36);
    await open(tester, AppRoutes.suggestions(coffeeIds: {coffee}));
    expect(find.text('No suggestions for Espresso yet'), findsOneWidget);
    expect(find.text('For your next brew'), findsNothing);
    expect(sheet, findsNothing);

    await tapText(tester, 'Open the method');
    expect(find.text('Suggestions: how it brews'), findsOneWidget);
  });

  testWidgets('a coffee never brewed shows the empty state', (tester) async {
    useTallView(tester);
    await open(tester, AppRoutes.suggestions(coffeeIds: {coffee}));
    expect(find.text('No trials yet'), findsOneWidget);
    expect(find.text('For your next brew'), findsNothing);
  });
}
