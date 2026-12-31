import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/app/routes.dart';
import 'package:coffee_diary/core/catalog/catalog_providers.dart';
import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/features/stock/data/coffee_link_import.dart';
import 'package:coffee_diary/features/stock/data/coffees_providers.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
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
  List<Override> overrides = const [],
}) async {
  final database = await pumpCoffeeDiary(
    tester,
    settings: settings,
    db: db,
    overrides: overrides,
  );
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

  testWidgets('a failing import keeps the preview and brings the + back', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    await _open(
      tester,
      _link,
      db: db,
      overrides: [
        coffeeLinkImporterProvider.overrideWith(
          (ref) => _FailingImporter(db, ref),
        ),
      ],
    );
    await tester.tap(find.byTooltip('Import coffee'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load this. Try again.'), findsOneWidget);
    expect(find.byType(CoffeeDetailScreen), findsNothing);
    expect(find.byTooltip('Import coffee'), findsOneWidget);
    expect(await db.select(db.coffees).get(), isEmpty);
  });

  testWidgets('a rich coffee fits 360 x 640 at text scale 2', (tester) async {
    usePhoneView(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rich = encodeCoffeeLink(
      const CoffeeLink(
        name: 'A very long coffee name that wraps over several lines',
        roaster: 'An equally long roaster name',
        origin: CoffeeLinkValue.builtIn('ET'),
        region: 'Guji Hambela',
        farm: 'Hambela Wamena',
        altitude: Altitude(1900, 2200),
        varieties: [CoffeeLinkValue.custom('Geisha 1931 selection')],
        flavors: [
          CoffeeLinkValue.builtIn('peach'),
          CoffeeLinkValue.custom('Toasted something'),
        ],
        labelColor: LabelColor.terracotta,
      ),
    ).url;
    await _open(tester, rich);
    expect(find.byTooltip('Import coffee'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the label thumbnail does not leak its texts to screen readers', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    final id = await Fixtures(db).coffee(name: 'Yirgacheffe Washed');
    await Fixtures(db).lot(id);
    final handle = tester.ensureSemantics();
    await pumpCoffeeDiary(tester, db: db);
    await tapNavDestination(tester, 'Stock');
    expect(find.text('Yirgacheffe Washed'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'\bYW\b')), findsNothing);
    handle.dispose();
  });
}

class _FailingImporter extends CoffeeLinkImporter {
  _FailingImporter(AppDatabase db, Ref ref)
    : super(
        db,
        ref.read(coffeesRepositoryProvider),
        ref.read(catalogRepositoryProvider),
        const {},
      );

  @override
  Future<String> apply(CoffeeLink coffee) =>
      Future.error(Exception('disk full'));
}
