import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/stock/stock_math.dart';
import 'coffees_repository.dart';

/// Which coffees the stock list shows.
enum StockFilter {
  /// Only coffees with at least one active (non-archived) bag.
  inStock,

  /// Every coffee.
  all,
}

/// A coffee with its bags split into active and archived.
class CoffeeStock {
  /// Creates the grouping.
  const CoffeeStock({
    required this.view,
    required this.active,
    required this.archived,
  });

  /// The coffee and its catalog values.
  final CoffeeView view;

  /// Active bags, oldest roast first (use first).
  final List<LotStock> active;

  /// Archived bags, in the same order.
  final List<LotStock> archived;
}

/// Groups bags under coffees, then filters, searches and sorts them.
///
/// [query] matches roaster, name or origin label (case-insensitive contains);
/// [labelOf] gives the localized label of a catalog item.
List<CoffeeStock> buildStockOverview({
  required List<CoffeeView> coffees,
  required List<LotStock> lots,
  required StockFilter filter,
  required String query,
  required String Function(CatalogItem) labelOf,
}) {
  final byCoffee = <String, List<LotStock>>{};
  for (final stock in lots) {
    (byCoffee[stock.lot.coffeeId] ??= []).add(stock);
  }
  final needle = query.trim().toLowerCase();
  final result = <CoffeeStock>[];
  for (final view in coffees) {
    final mine = byCoffee[view.coffee.id] ?? const <LotStock>[];
    final active = mine.where((s) => !s.lot.archived).toList()
      ..sort(_byUseOrder);
    final archived = mine.where((s) => s.lot.archived).toList()
      ..sort(_byUseOrder);
    if (filter == StockFilter.inStock && active.isEmpty) continue;
    if (needle.isNotEmpty && !_matches(view, needle, labelOf)) continue;
    result.add(CoffeeStock(view: view, active: active, archived: archived));
  }
  result.sort((a, b) => _byRoasterThenName(a.view.coffee, b.view.coffee));
  return result;
}

bool _matches(
  CoffeeView view,
  String needle,
  String Function(CatalogItem) labelOf,
) {
  final origins = view.items[CatalogKind.origin] ?? const <CatalogItem>[];
  return [
    view.coffee.roaster,
    view.coffee.name,
    for (final item in origins) labelOf(item),
  ].any((text) => text != null && text.toLowerCase().contains(needle));
}

int _byRoasterThenName(Coffee a, Coffee b) {
  final ra = a.roaster?.toLowerCase();
  final rb = b.roaster?.toLowerCase();
  if (ra != rb) {
    if (ra == null) return 1;
    if (rb == null) return -1;
    return ra.compareTo(rb);
  }
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}

/// Oldest first: roast date, then purchase date, then creation; unknown
/// dates go last.
int _byUseOrder(LotStock a, LotStock b) {
  final byRoast = _oldestFirst(a.lot.roastDate, b.lot.roastDate);
  if (byRoast != 0) return byRoast;
  final byPurchase = _oldestFirst(a.lot.purchaseDate, b.lot.purchaseDate);
  if (byPurchase != 0) return byPurchase;
  return a.lot.createdAt.compareTo(b.lot.createdAt);
}

int _oldestFirst(DateTime? a, DateTime? b) {
  if (a == b) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}
