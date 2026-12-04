import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/coffee_link/coffee_link.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/altitude.dart';
import '../../../core/stock/label_color.dart';
import '../../stock/data/coffees_repository.dart';

/// The link of [view] and whether something was left out to fit.
({String url, bool shortened}) coffeeLinkUrl(
  AppLocalizations l10n,
  CoffeeView view,
) => encodeCoffeeLink(coffeeLinkOf(l10n, view));

/// What [view] shares: built-ins as keys (language-neutral), custom and synced
/// values as labels, lists in display order (IM2, IM6). Never bags, ratings,
/// notes or the photo.
CoffeeLink coffeeLinkOf(AppLocalizations l10n, CoffeeView view) {
  CoffeeLinkValue valueOf(CatalogItem item) => item.builtInKey != null
      ? CoffeeLinkValue.builtIn(item.builtInKey!)
      : CoffeeLinkValue.custom(item.label ?? '');
  CoffeeLinkValue? single(CatalogKind kind) {
    final item = view.items[kind]?.firstOrNull;
    return item == null ? null : valueOf(item);
  }

  List<CoffeeLinkValue> many(CatalogKind kind) => [
    for (final item in sortCatalog(view.items[kind] ?? const [], l10n))
      valueOf(item),
  ];

  final coffee = view.coffee;
  return CoffeeLink(
    name: coffee.name,
    roaster: coffee.roaster,
    origin: single(CatalogKind.origin),
    region: coffee.region,
    farm: coffee.farm,
    altitude: Altitude.of(coffee.altitudeMinM, coffee.altitudeMaxM),
    process: single(CatalogKind.process),
    roastLevel: single(CatalogKind.roastLevel),
    varieties: many(CatalogKind.variety),
    flavors: many(CatalogKind.flavor),
    labelColor: LabelColor.tryParse(coffee.labelColor),
  );
}
