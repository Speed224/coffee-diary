import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

final _link = encodeCoffeeLink(
  const CoffeeLink(
    name: 'Guji Hambela',
    roaster: 'Tim',
    origin: CoffeeLinkValue.builtIn('ET'),
    process: CoffeeLinkValue.custom('Double fermented'),
    flavors: [CoffeeLinkValue.builtIn('peach')],
  ),
).url;

Future<AppDatabase> _open(
  WidgetTester tester,
  String link, {
  AppSettings settings = const AppSettings(),
  AppDatabase? db,
}) async {
  final database = await pumpCoffeeDiary(tester, settings: settings, db: db);
  ProviderScope.containerOf(tester.element(find.byType(CoffeeDiaryApp)))
      .read(routerProvider)
      .push(AppRoutes.coffeeImport, extra: link)
      .ignore();
  await tester.pumpAndSettle();
  return database;
}

void main() {
  testWidgets('a tap imports the coffee and opens it', (tester) async {
    usePhoneView(tester);
    final db = await _open(tester, _link);
    expect(find.text('Guji Hambela'), findsWidgets);
    expect(find.text('Roaster: Tim', findRichText: true), findsOneWidget);
    expect(find.text('New in your lists: Double fermented'), findsOneWidget);
    expect(await db.select(db.coffees).get(), isEmpty);

    await tester.tap(find.byTooltip('Import coffee'));
    await tester.pumpAndSettle();

    expect(find.byType(CoffeeDetailScreen), findsOneWidget);
    expect(find.text('Coffee imported'), findsOneWidget);
    expect((await db.select(db.coffees).getSingle()).name, 'Guji Hambela');
  });

  testWidgets('a coffee you have offers Open yours', (tester) async {
    usePhoneView(tester);
    final db = createTestDb();
    await db
        .into(db.coffees)
        .insert(
          CoffeesCompanion.insert(
            id: 'c1',
            name: 'guji hambela',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
            roaster: const Value('TIM'),
          ),
        );
    await _open(tester, _link, db: db);
    expect(find.text('You already have Guji Hambela.'), findsOneWidget);

    await tester.tap(find.text('Open yours'));
    await tester.pumpAndSettle();
    expect(find.byType(CoffeeDetailScreen), findsOneWidget);
    expect(await db.select(db.coffees).get(), hasLength(1));
  });

  testWidgets('invalid and too new links explain themselves', (tester) async {
    usePhoneView(tester);
    await _open(tester, 'https://example.com/nope');
    expect(find.text('This link isn’t a Coffee Diary coffee.'), findsOneWidget);
    expect(find.byTooltip('Import coffee'), findsNothing);
  });

  testWidgets('too new', (tester) async {
    usePhoneView(tester);
    await _open(tester, '$coffeeLinkBase#2~Name');
    expect(
      find.text('This coffee needs a newer version of Coffee Diary.'),
      findsOneWidget,
    );
  });

  for (final hand in Handedness.values) {
    testWidgets('the + sits at the ${hand.name} side', (tester) async {
      usePhoneView(tester);
      await _open(tester, _link, settings: AppSettings(handedness: hand));
      final x = tester.getCenter(find.byTooltip('Import coffee')).dx;
      expect(hand.leftSide ? x < 180 : x > 180, isTrue);
    });
  }
}
