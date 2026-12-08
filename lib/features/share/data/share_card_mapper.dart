import 'package:intl/intl.dart';

import '../../../core/brew/blend.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/country_flag.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/method_icon.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/ratings_repository.dart';
import '../../../core/stock/altitude_label.dart';
import '../../../core/stock/coffee_label.dart';
import '../../../core/ui/coffee_label_art.dart';
import '../../../core/utils/durations.dart';
import '../../../core/utils/text.dart';
import '../../stock/data/coffee_origin_labels.dart';
import '../../stock/data/coffees_repository.dart';
import 'coffee_link_mapper.dart';
import 'share_card_data.dart';

/// Most recipe chips on a card.
const int maxCardRecipe = 6;

/// Most flavor chips on a card before the `+N` chip.
const int maxCardFlavors = 6;

/// Most info lines on a card.
const int maxCardLines = 3;

/// Card of a brew; [coffees] are the views of its coffees in part order (empty
/// for a bag-less brew) and [rating] the rating with its tags (null when
/// unrated). A blend lists one line per coffee with its grams and share
/// (BL23); the photo and label are the first coffee's.
ShareCardData brewCardData(
  AppLocalizations l10n,
  String locale,
  BrewEntry brew,
  RatingEntry? rating,
  List<CoffeeView> coffees,
) {
  final coffee = coffees.firstOrNull;
  final method = methodLabel(l10n, brew.method);
  final date = DateFormat.yMMMd(locale).format(brew.brew.brewedAt.toLocal());
  final total = brew.brew.totalTimeMs;
  final recipe = [
    ...brewValuesParts(
      l10n,
      brew.brew.values,
      basis: effectiveRatioBasis(brew.method.fields, brew.method.ratioBasis),
      grinderLabel: brew.grinder?.name,
    ),
    if (total != null) formatBrewDuration(Duration(milliseconds: total)),
  ];
  final scores = rating?.scores.entries ?? const [];
  return ShareCardData(
    icon: brew.method.methodIcon,
    eyebrow: coffee == null ? date : '$method · $date',
    title: brewTitle(l10n, brew),
    subtitle: brew.isBlend
        ? blankToNull(
            {for (final c in coffees) ?blankToNull(c.coffee.roaster)}
                .join(' · '),
          )
        : blankToNull(coffee?.coffee.roaster),
    lines: brew.isBlend
        ? _blendLines(l10n, brew, coffees)
        : _lines(l10n, coffee, farm: false),
    recipe: recipe.take(maxCardRecipe).toList(),
    score: rating?.rating.overall,
    tasteLine: scores.isEmpty
        ? null
        : scores
              .map((e) => '${l10n.ratingAttribute(e.key.name)} ${e.value}')
              .join(' · '),
    flavors: _flavors(l10n, rating?.flavors ?? const []),
    notes: blankToNull(rating?.rating.notes),
    photoPath: coffee?.coffee.photoPath,
    label: coffee == null ? null : _label(l10n, coffee),
    water: switch (brew.water) {
      final w? => waterLine(l10n, locale, w),
      null => null,
    },
  );
}

/// One line per coffee of a blend, `🇪🇹 Ethiopia · 10 g (67 %)`; with more
/// coffees than [maxCardLines] the last line is `+N`.
List<String> _blendLines(
  AppLocalizations l10n,
  BrewEntry brew,
  List<CoffeeView> coffees,
) {
  final byCoffee = blendByCoffee([
    for (final p in brew.parts)
      (coffeeId: p.coffee.id, name: p.coffee.name, grams: p.grams),
  ]);
  final percents = blendPercents([for (final c in byCoffee) c.grams]);
  String line(int i) {
    final c = byCoffee[i];
    final origin = coffees
        .where((v) => v.coffee.id == c.coffeeId)
        .firstOrNull
        ?.origins
        .firstOrNull
        ?.items[CatalogKind.origin]
        ?.firstOrNull;
    final flag = origin == null ? null : countryFlag(origin.builtInKey);
    return l10n.shareCardBlendLine(
      flag == null ? c.name : '$flag ${c.name}',
      l10n.unitGramsDecimal(c.grams),
      percents[i],
    );
  }

  if (byCoffee.length <= maxCardLines) {
    return [for (var i = 0; i < byCoffee.length; i++) line(i)];
  }
  return [
    for (var i = 0; i < maxCardLines - 1; i++) line(i),
    l10n.shareCardMoreCoffees(byCoffee.length - (maxCardLines - 1)),
  ];
}

/// Card of a coffee.
ShareCardData coffeeCardData(
  AppLocalizations l10n,
  String locale,
  CoffeeView coffee,
) {
  final row = coffee.coffee;
  final link = coffeeLinkUrl(l10n, coffee);
  return ShareCardData(
    icon: MethodIcon.mug,
    eyebrow: blankToNull(row.roaster),
    title: row.name,
    lines: _lines(l10n, coffee, farm: true),
    flavors: _flavors(l10n, coffee.items[CatalogKind.flavor] ?? const []),
    notes: blankToNull(row.notes),
    photoPath: row.photoPath,
    label: _label(l10n, coffee),
    link: link.url,
    linkShortened: link.shortened,
  );
}

CoffeeLabelData _label(AppLocalizations l10n, CoffeeView view) =>
    coffeeLabelData(
      l10n,
      view.coffee,
      origin: view.origins.firstOrNull?.items[CatalogKind.origin]?.firstOrNull,
    );

/// Info lines of a coffee, at most [maxCardLines], blanks skipped.
///
/// Single origin (RB17): country (flag, region, farm); species, process and
/// roast; varieties and altitude. A blend: the countries with their shares,
/// the species mix, the roast level.
List<String> _lines(
  AppLocalizations l10n,
  CoffeeView? view, {
  required bool farm,
}) {
  if (view == null) return const [];
  String? label(CatalogItem? item) =>
      item == null ? null : blankToNull(catalogLabel(l10n, item));
  String join(Iterable<String?> parts, [String sep = ' · ']) =>
      parts.whereType<String>().join(sep);
  final roast = label(view.items[CatalogKind.roastLevel]?.firstOrNull);

  if (view.isBlend) {
    final percents = blendPercents(view.shares);
    return [
      join([
        for (final (i, o) in view.origins.indexed)
          join([
            if (o.items[CatalogKind.origin]?.firstOrNull case final c?)
              countryFlag(c.builtInKey),
            l10n.brewBlendShare(originName(l10n, o, i), percents[i]),
          ], ' '),
      ]),
      join([speciesMixText(l10n, view)]),
      join([roast]),
    ].where((s) => s.isNotEmpty).take(maxCardLines).toList();
  }

  final o = view.origins.firstOrNull;
  CatalogItem? first(CatalogKind kind) => o?.items[kind]?.firstOrNull;
  final origin = first(CatalogKind.origin);
  final name = label(origin);
  final flag = name == null ? null : countryFlag(origin?.builtInKey);
  final varieties = sortCatalog(
    o?.items[CatalogKind.variety] ?? const [],
    l10n,
  ).map(label).whereType<String>().join(', ');
  final altitude = o?.altitude;
  return [
    join([
      join([flag, name], ' '),
      blankToNull(o?.origin.region),
      if (farm) blankToNull(view.coffee.farm),
    ]),
    join([
      label(first(CatalogKind.species)),
      label(first(CatalogKind.process)),
      roast,
    ]),
    join([
      blankToNull(varieties),
      if (altitude != null) altitudeLabel(l10n, altitude),
    ]),
  ].where((s) => s.isNotEmpty).take(maxCardLines).toList();
}

/// Flavor labels in wheel order, capped with a final `+N`.
List<String> _flavors(AppLocalizations l10n, List<CatalogItem> items) {
  final labels = [
    for (final i in sortCatalog(items, l10n))
      ?blankToNull(catalogLabel(l10n, i)),
  ];
  if (labels.length <= maxCardFlavors) return labels;
  return [
    ...labels.take(maxCardFlavors),
    l10n.shareCardMore(labels.length - maxCardFlavors),
  ];
}
