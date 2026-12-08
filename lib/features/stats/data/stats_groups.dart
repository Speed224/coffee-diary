/// What the average-score card groups by (ST6); the order is the UI order.
///
/// The SQL fragments are data used by the one grouped query.
enum StatsGroup {
  /// Per coffee (via the bags of the brew's parts); brews without a bag have
  /// a null key.
  coffee(key: 'c.id', label: 'c.name', detail: 'c.roaster', opensCoffee: true),

  /// Per brew method. The unary `+` keeps the range on `brews_brewed_at`
  /// (the planner would scan `brews_method` to order the groups).
  method(key: '+b.method_id'),

  /// Per origin value of the coffee.
  origin(key: 'o.item_id', joinsOrigin: true),

  /// Per roaster, ignoring case. SQLite `LOWER()` folds ASCII letters only, so
  /// "É" and "é" stay different roasters.
  roaster(key: 'LOWER(c.roaster)', label: 'MIN(c.roaster)');

  const StatsGroup({
    required this.key,
    this.label,
    this.detail,
    this.joinsOrigin = false,
    this.opensCoffee = false,
  });

  /// SQL of the group key.
  final String key;

  /// SQL of the label, when the row carries it.
  final String? label;

  /// SQL of the second line, when the row carries it.
  final String? detail;

  /// Whether the query needs the coffee-origin link.
  final bool joinsOrigin;

  /// Whether a row's key is a coffee id, so the row can open that coffee.
  final bool opensCoffee;
}

/// The effective share (0-1) of origin `co` of its coffee, in SQL: the set
/// percentage, else the rest split equally; 1 for a coffee without origin.
/// The twin of `originShares` (needs the `os` join of `_groups`).
const String originShareSql =
    '(CASE WHEN co.id IS NULL THEN 1.0 '
    'WHEN co.percent IS NOT NULL THEN co.percent / 100.0 '
    'ELSE (100.0 - os.s) / os.m / 100.0 END)';
