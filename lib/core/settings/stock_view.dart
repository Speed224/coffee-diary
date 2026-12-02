/// Which coffees the stock list shows, by the state of their bags.
enum StockFilter {
  /// Only coffees with at least one active (non-archived) bag.
  inStock,

  /// Every coffee.
  all,

  /// Coffees with archived bags and no active one.
  archived,
}

/// What the stock list is sorted by (ARB `stockSortKey` cases).
enum StockSort {
  /// Coffee name, then roaster.
  name,

  /// Roaster, then name (the default).
  roaster,

  /// Purchase date of the bags.
  purchaseDate,

  /// Roast date of the bags.
  roastDate,

  /// Grams left in the active bags.
  gramsLeft,
}

const Object _keep = Object();

/// The Stock tab's filters and sort, kept in `AppSettings.stockView` (so it is
/// saved, exported and imported like every setting). Its JSON keys are flat
/// and start with `stock` (`stockSort`, `stockStatus`, ...).
class StockView {
  /// Creates a view; the default is "in stock, by roaster, ascending".
  const StockView({
    this.status = StockFilter.inStock,
    this.originId,
    this.roaster,
    this.processId,
    this.roastLevelId,
    this.lowStockOnly = false,
    this.sort = StockSort.roaster,
    this.descending = false,
  });

  /// Reads the view from the flat settings JSON; missing, unknown or
  /// wrong-type values fall back to the defaults.
  factory StockView.fromJson(Map<String, Object?> raw) {
    const d = StockView();
    String? text(String key) =>
        raw[key] is String && (raw[key] as String).trim().isNotEmpty
        ? raw[key] as String
        : null;
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.where((v) => v.name == raw[key]).firstOrNull ?? fallback;
    return StockView(
      status: pick(StockFilter.values, 'stockStatus', d.status),
      originId: text('stockOriginId'),
      roaster: text('stockRoaster'),
      processId: text('stockProcessId'),
      roastLevelId: text('stockRoastLevelId'),
      lowStockOnly: raw['stockLowStockOnly'] == true,
      sort: pick(StockSort.values, 'stockSort', d.sort),
      descending: raw['stockDescending'] == true,
    );
  }

  /// Bag state filter.
  final StockFilter status;

  /// Only coffees from this origin (catalog item id).
  final String? originId;

  /// Only coffees from this roaster (as typed on the coffee).
  final String? roaster;

  /// Only coffees with this process (catalog item id).
  final String? processId;

  /// Only coffees with this roast level (catalog item id).
  final String? roastLevelId;

  /// Only coffees with an active bag below its low-stock threshold.
  final bool lowStockOnly;

  /// Sort key.
  final StockSort sort;

  /// Sort direction.
  final bool descending;

  /// How many filters differ from the default (sort excluded).
  int get filterCount => [
    status != StockFilter.inStock,
    originId != null,
    roaster != null,
    processId != null,
    roastLevelId != null,
    lowStockOnly,
  ].where((on) => on).length;

  /// The same sort with the default filters.
  StockView get withoutFilters => StockView(sort: sort, descending: descending);

  /// Returns a copy with the given fields replaced (pass null to clear an id).
  StockView copyWith({
    StockFilter? status,
    Object? originId = _keep,
    Object? roaster = _keep,
    Object? processId = _keep,
    Object? roastLevelId = _keep,
    bool? lowStockOnly,
    StockSort? sort,
    bool? descending,
  }) {
    T? keep<T>(Object? next, T? current) =>
        identical(next, _keep) ? current : next as T?;
    return StockView(
      status: status ?? this.status,
      originId: keep(originId, this.originId),
      roaster: keep(roaster, this.roaster),
      processId: keep(processId, this.processId),
      roastLevelId: keep(roastLevelId, this.roastLevelId),
      lowStockOnly: lowStockOnly ?? this.lowStockOnly,
      sort: sort ?? this.sort,
      descending: descending ?? this.descending,
    );
  }

  /// Flat JSON entries of the settings map (enums by name).
  Map<String, Object?> toJson() => {
    'stockStatus': status.name,
    'stockOriginId': originId,
    'stockRoaster': roaster,
    'stockProcessId': processId,
    'stockRoastLevelId': roastLevelId,
    'stockLowStockOnly': lowStockOnly,
    'stockSort': sort.name,
    'stockDescending': descending,
  };

  @override
  bool operator ==(Object other) =>
      other is StockView &&
      other.status == status &&
      other.originId == originId &&
      other.roaster == roaster &&
      other.processId == processId &&
      other.roastLevelId == roastLevelId &&
      other.lowStockOnly == lowStockOnly &&
      other.sort == sort &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(
    status,
    originId,
    roaster,
    processId,
    roastLevelId,
    lowStockOnly,
    sort,
    descending,
  );
}
