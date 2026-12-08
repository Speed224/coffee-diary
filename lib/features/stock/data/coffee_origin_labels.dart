import '../../../core/brew/blend.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/coffee_origins.dart';
import 'coffees_repository.dart';

/// The name of origin [index] (0-based) of a coffee: its country, else its
/// region, else "Origin N" (RB9).
String originName(AppLocalizations l10n, CoffeeOriginView o, int index) {
  final country = o.items[CatalogKind.origin]?.firstOrNull;
  if (country != null) {
    final label = catalogLabel(l10n, country).trim();
    if (label.isNotEmpty) return label;
  }
  final region = o.origin.region?.trim();
  if (region != null && region.isNotEmpty) return region;
  return l10n.coffeeOriginTitle(index + 1);
}

/// The split bar parts of a blend: one per origin sized by its effective
/// share (RB9).
List<({String label, double value})> originBarParts(
  AppLocalizations l10n,
  CoffeeView view,
) {
  final shares = view.shares;
  return [
    for (final (i, o) in view.origins.indexed)
      (label: originName(l10n, o, i), value: shares[i]),
  ];
}

/// The spoken form of a blend's bar, `Origins: Brazil 70 %, Ethiopia 30 %`.
String originsSemantics(
  AppLocalizations l10n,
  List<({String label, double value})> parts,
) {
  final percents = blendPercents([for (final p in parts) p.value]);
  return l10n.coffeeOriginsSemantics(
    [
      for (final (i, p) in parts.indexed)
        l10n.brewBlendShare(p.label, percents[i]),
    ].join(', '),
  );
}

/// The species mix of a coffee, `Arabica 70 % · Robusta 30 %` (RB10); a single
/// origin shows just its species; null when no origin has a species.
String? speciesMixText(AppLocalizations l10n, CoffeeView view) {
  String? species(CoffeeOriginView o) {
    final item = o.items[CatalogKind.species]?.firstOrNull;
    return item == null ? null : catalogLabel(l10n, item);
  }

  if (!view.isBlend) {
    final o = view.origins.firstOrNull;
    return o == null ? null : species(o);
  }
  final ids = {
    for (final o in view.origins)
      if (o.items[CatalogKind.species]?.firstOrNull case final CatalogItem i)
        i.id: i,
  };
  final mix = speciesMix([
    for (final o in view.origins)
      (
        speciesId: o.items[CatalogKind.species]?.firstOrNull?.id,
        percent: o.origin.percent,
      ),
  ]);
  if (mix.isEmpty) return null;
  return [
    for (final m in mix)
      l10n.brewBlendShare(
        m.speciesId == null
            ? l10n.coffeeSpeciesUnknown
            : catalogLabel(l10n, ids[m.speciesId]!),
        m.percent,
      ),
  ].join(' · ');
}
