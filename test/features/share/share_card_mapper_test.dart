import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/export/export_names.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/features/share/data/share_card_mapper.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final _t = DateTime.utc(2026, 11, 30, 12);

CatalogItem _item(CatalogKind kind, {String? key, String? label}) =>
    CatalogItem(
      id: '${kind.name}-${key ?? label}',
      createdAt: _t,
      updatedAt: _t,
      kind: kind,
      builtInKey: key,
      label: label,
    );

CoffeeView _view({
  String? origin = 'ET',
  String? customOrigin,
  String? region = 'Guji',
  String? farm = 'Hambela',
  int flavors = 2,
  int? altitudeMinM,
  int? altitudeMaxM,
}) => CoffeeView(
  coffee: Coffee(
    id: 'c',
    favorite: false,
    createdAt: _t,
    updatedAt: _t,
    roaster: ' Rossi ',
    name: 'Yirgacheffe',
    farm: farm,
    notes: 'Sweet',
    photoPath: 'photos/a.jpg',
  ),
  origins: [
    CoffeeOriginView(
      origin: CoffeeOrigin(
        id: 'o',
        coffeeId: 'c',
        position: 0,
        region: region,
        altitudeMinM: altitudeMinM,
        altitudeMaxM: altitudeMaxM,
      ),
      items: {
        if (origin != null)
          CatalogKind.origin: [_item(CatalogKind.origin, key: origin)],
        if (customOrigin != null)
          CatalogKind.origin: [_item(CatalogKind.origin, label: customOrigin)],
        CatalogKind.process: [_item(CatalogKind.process, key: 'washed')],
        CatalogKind.variety: [
          _item(CatalogKind.variety, key: 'gesha'),
          _item(CatalogKind.variety, key: 'bourbon'),
        ],
      },
    ),
  ],
  items: {
    if (origin != null)
      CatalogKind.origin: [_item(CatalogKind.origin, key: origin)],
    if (customOrigin != null)
      CatalogKind.origin: [_item(CatalogKind.origin, label: customOrigin)],
    CatalogKind.process: [_item(CatalogKind.process, key: 'washed')],
    CatalogKind.roastLevel: [_item(CatalogKind.roastLevel, key: 'light')],
    CatalogKind.variety: [
      _item(CatalogKind.variety, key: 'gesha'),
      _item(CatalogKind.variety, key: 'bourbon'),
    ],
    CatalogKind.flavor: [
      for (final k in [
        'fruity',
        'floral',
        'sweet',
        'nutty',
        'spices',
        'roasted',
        'sour',
      ].take(flavors))
        _item(CatalogKind.flavor, key: k),
    ],
  },
);

BrewEntry _brew({bool bag = true, int? totalMs = 150000}) => BrewEntry(
  brew: Brew(
    id: 'b',
    createdAt: _t,
    updatedAt: _t,
    methodId: 'method:v60',
    doseGrams: 15,
    waterGrams: 250,
    waterTempC: 93,
    totalTimeMs: totalMs,
    pours: const [],
    notes: 'private brew notes',
    brewedAt: _t,
  ),
  method: BrewMethod(
    id: 'method:v60',
    createdAt: _t,
    updatedAt: _t,
    builtInKey: 'v60',
    icon: 'pourOver',
    fields: const {},
    ratioBasis: RatioBasis.water,
    archived: false,
    sortOrder: 0,
  ),
  parts: [
    if (bag)
      BrewPart(
        lot: Lot(
          id: 'lot',
          createdAt: _t,
          updatedAt: _t,
          coffeeId: _view().coffee.id,
          weightGrams: 250,
          archived: false,
        ),
        coffee: _view().coffee,
        grams: 15,
      ),
  ],
);

RatingEntry _rating({int flavors = 0}) => RatingEntry(
  rating: Rating(
    brewId: 'b',
    overall: 8,
    aroma: 8,
    body: 7,
    notes: ' Lovely ',
    createdAt: _t,
    updatedAt: _t,
  ),
  flavors: _view(flavors: flavors).items[CatalogKind.flavor] ?? const [],
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('it');
  });
  final en = lookupAppLocalizations(const Locale('en'));

  test('shareCardFileName uses the export stamp', () {
    expect(
      shareCardFileName(DateTime(2026, 3, 4, 5, 6)),
      'coffee-diary-card-20260304-0506.png',
    );
  });

  test('rated brew with a bag shows every part in order', () {
    final d = brewCardData(en, 'en', _brew(), _rating(flavors: 7), [_view()]);
    expect(d.eyebrow, '${en.brewMethodName('v60')} · Nov 30, 2026');
    expect(d.title, 'Yirgacheffe');
    expect(d.subtitle, 'Rossi');
    expect(d.lines, [
      '\u{1F1EA}\u{1F1F9} Ethiopia · Guji',
      '${en.catalogProcess('washed')} · ${en.catalogRoastLevel('light')}',
      '${en.catalogVariety('bourbon')}, ${en.catalogVariety('gesha')}',
    ]);
    expect(d.recipe.first, '15 g');
    expect(d.recipe.last, '2:30');
    expect(d.score, 8);
    expect(d.tasteLine, 'Aroma 8 · Body 7');
    expect(d.flavors.length, 7);
    expect(d.flavors.last, '+1');
    expect(d.notes, 'Lovely');
    expect(d.photoPath, 'photos/a.jpg');
    expect(d.notes, isNot(contains('private')));
  });

  test('recipe is capped at six chips', () {
    final b = _brew();
    final full = BrewEntry(
      brew: b.brew.copyWith(
        beverageGrams: const Value(36),
        grindSetting: const Value('15'),
      ),
      method: b.method,
      parts: b.parts,
      grinder: Grinder(
        id: 'g',
        createdAt: _t,
        updatedAt: _t,
        name: 'Niche',
        archived: false,
        sortOrder: 0,
        dialReversed: false,
      ),
    );
    final d = brewCardData(en, 'en', full, null, const []);
    expect(d.recipe.length, maxCardRecipe);
    expect(d.recipe.first, '15 g');
  });

  test('unrated brew has no score, taste line or tags', () {
    final d = brewCardData(en, 'en', _brew(), null, [_view()]);
    expect([d.score, d.tasteLine, d.notes], [null, null, null]);
    expect(d.flavors, isEmpty);
  });

  test('bag-less brew is titled by its method with a date-only eyebrow', () {
    final d = brewCardData(
      en,
      'en',
      _brew(bag: false, totalMs: null),
      null,
      const [],
    );
    expect(d.title, en.brewMethodName('v60'));
    expect(d.eyebrow, 'Nov 30, 2026');
    expect(
      brewCardData(en, 'it', _brew(bag: false), null, const []).eyebrow,
      '30 nov 2026',
    );
    expect([d.subtitle, d.photoPath], [null, null]);
    expect(d.lines, isEmpty);
    expect(d.recipe, ['15 g', '250 g', '1:16.7', '93 °C']);
  });

  test('custom origin has no flag', () {
    final d = brewCardData(en, 'en', _brew(), null, [
      _view(origin: null, customOrigin: 'My farm', region: null),
    ]);
    expect(d.lines.first, 'My farm');
  });

  test('coffee card has farm, varieties, flavors and notes', () {
    final d = coffeeCardData(en, 'it', _view());
    expect(d.eyebrow, 'Rossi');
    expect(d.subtitle, isNull);
    expect(d.lines.first, '\u{1F1EA}\u{1F1F9} Ethiopia · Guji · Hambela');
    expect(d.lines.length, 3);
    final high = coffeeCardData(
      en,
      'en',
      _view(altitudeMinM: 1800, altitudeMaxM: 2100),
    );
    expect(
      high.lines.last,
      '${en.catalogVariety('bourbon')}, ${en.catalogVariety('gesha')}'
      ' · 1800–2100 m',
    );
    expect(d.recipe, isEmpty);
    expect(d.flavors.length, 2);
    expect(d.notes, 'Sweet');
    expect(d.score, isNull);
  });
}
