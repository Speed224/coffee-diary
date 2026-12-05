import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/settings/stock_view.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/utils/fold.dart';
import 'coffees_repository.dart';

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

/// Groups bags under [coffees]: one entry per coffee, in [coffees] order.
List<CoffeeStock> groupStock({
  required List<CoffeeView> coffees,
  required List<LotStock> lots,
}) {
  final byCoffee = <String, List<LotStock>>{};
  for (final stock in lots) {
    (byCoffee[stock.lot.coffeeId] ??= []).add(stock);
  }
  return [
    for (final view in coffees)
      CoffeeStock(
        view: view,
        active: _split(byCoffee[view.coffee.id], archived: false),
        archived: _split(byCoffee[view.coffee.id], archived: true),
      ),
  ];
}

List<LotStock> _split(List<LotStock>? lots, {required bool archived}) =>
    (lots ?? const <LotStock>[])
        .where((s) => s.lot.archived == archived)
        .toList()
      ..sort(_byUseOrder);

/// Groups bags under coffees, then filters, searches and sorts them as [view]
/// says.
///
/// [query] matches roaster, name or origin label (case-insensitive contains);
/// [labelOf] gives the localized label of a catalog item;
/// [defaultThreshold] is the settings low-stock default in grams.
List<CoffeeStock> buildStockOverview({
  required List<CoffeeView> coffees,
  required List<LotStock> lots,
  required StockView view,
  required String query,
  required String Function(CatalogItem) labelOf,
  required int defaultThreshold,
}) {
  final needle = foldForSearch(query.trim());
  final result = [
    for (final stock in groupStock(coffees: coffees, lots: lots))
      if (_passes(stock, view, defaultThreshold) &&
          (needle.isEmpty || _matches(stock.view, needle, labelOf)))
        stock,
  ];
  return result..sort(_comparator(view));
}

bool _passes(CoffeeStock stock, StockView view, int defaultThreshold) {
  final ok = switch (view.status) {
    StockFilter.inStock => stock.active.isNotEmpty,
    StockFilter.all => true,
    StockFilter.archived => stock.active.isEmpty && stock.archived.isNotEmpty,
  };
  if (!ok) return false;
  final items = stock.view.items;
  bool has(CatalogKind kind, String? id) =>
      id == null || (items[kind] ?? const []).any((i) => i.id == id);
  if (!has(CatalogKind.origin, view.originId) ||
      !has(CatalogKind.process, view.processId) ||
      !has(CatalogKind.roastLevel, view.roastLevelId)) {
    return false;
  }
  if (view.roaster != null && stock.view.coffee.roaster != view.roaster) {
    return false;
  }
  if (view.favoritesOnly && !stock.view.coffee.favorite) return false;
  return !view.lowStockOnly ||
      stock.active.any((s) => s.statusWith(defaultThreshold) != StockStatus.ok);
}

/// The order of [view]. Coffees whose bags differ are compared by the bag
/// that matters for the direction: ascending dates use the oldest bag date,
/// descending the newest (so each direction surfaces the extreme bag), and
/// "grams left" sums the active bags. Dates come from the active bags, or the
/// archived ones when none is active. Coffees without the value go last in
/// both directions; ties fall back to roaster, then name.
Comparator<CoffeeStock> _comparator(StockView view) {
  final sign = view.descending ? -1 : 1;
  DateTime? date(CoffeeStock s, DateTime? Function(Lot) of) {
    final bags = s.active.isNotEmpty ? s.active : s.archived;
    final dates = bags.map((b) => of(b.lot)).nonNulls.toList()..sort();
    if (dates.isEmpty) return null;
    return view.descending ? dates.last : dates.first;
  }

  int byValue(Comparable<Object>? a, Comparable<Object>? b) {
    if (a == b) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return sign * a.compareTo(b);
  }

  String? roaster(CoffeeStock s) {
    final r = s.view.coffee.roaster;
    return r == null ? null : foldForSearch(r);
  }

  String name(CoffeeStock s) => foldForSearch(s.view.coffee.name);

  return (a, b) {
    final first = switch (view.sort) {
      StockSort.name => byValue(name(a), name(b)),
      StockSort.roaster => byValue(roaster(a), roaster(b)),
      StockSort.purchaseDate => byValue(
        date(a, (l) => l.purchaseDate),
        date(b, (l) => l.purchaseDate),
      ),
      StockSort.roastDate => byValue(
        date(a, (l) => l.roastDate),
        date(b, (l) => l.roastDate),
      ),
      StockSort.gramsLeft => byValue(_gramsLeft(a), _gramsLeft(b)),
    };
    if (first != 0) return first;
    return view.sort == StockSort.roaster
        ? byValue(name(a), name(b))
        : _byRoasterThenName(a.view.coffee, b.view.coffee);
  };
}

double _gramsLeft(CoffeeStock s) =>
    s.active.fold(0, (sum, b) => sum + b.remainingGrams);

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
  ].any((text) => text != null && foldedContains(text, needle));
}

int _byRoasterThenName(Coffee a, Coffee b) {
  final ra = a.roaster;
  final rb = b.roaster;
  if (ra == null || rb == null) {
    if (ra != rb) return ra == null ? 1 : -1;
  } else {
    final byRoaster = compareFolded(ra, rb);
    if (byRoaster != 0) return byRoaster;
  }
  return compareFolded(a.name, b.name);
}

/// [bags] sorted as [view]'s bag sort says. Bags without the value (no
/// date, no price) go last in both directions; ties keep the use order.
List<LotStock> sortBags(List<LotStock> bags, StockView view) {
  final sign = view.bagDescending ? -1 : 1;
  Comparable<Object>? valueOf(LotStock s) => switch (view.bagSort) {
    BagSort.roastDate => s.lot.roastDate,
    BagSort.purchaseDate => s.lot.purchaseDate,
    BagSort.gramsLeft => s.remainingGrams,
    BagSort.pricePerKg => pricePerKg(s.lot.price, s.lot.weightGrams),
  };
  int compare(LotStock a, LotStock b) {
    final va = valueOf(a);
    final vb = valueOf(b);
    if (va != vb) {
      if (va == null) return 1;
      if (vb == null) return -1;
      final c = sign * va.compareTo(vb);
      if (c != 0) return c;
    }
    return _byUseOrder(a, b);
  }

  return [...bags]..sort(compare);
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
