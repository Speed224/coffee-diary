import '../db/app_database.dart';
import '../equipment/brew_values.dart';
import '../stock/stock_math.dart';
import '../utils/numbers.dart';
import 'brew_timing.dart';
import 'brews_repository.dart';

/// What a new brew starts with (B2).
class BrewDefaults {
  /// Creates the defaults.
  const BrewDefaults({
    required this.methodId,
    required this.lotId,
    this.waterId,
  });

  /// The method preselected.
  final String methodId;

  /// The bag preselected, or null.
  final String? lotId;

  /// The water preselected, or null (WA9).
  final String? waterId;
}

/// Picks the starting method and bag of a new brew.
///
/// [sortedMethods] must be non-empty and in picker order: the first method
/// that is not archived wins (the first one when all are). [lastLotId] is the
/// bag of the latest brew; it is kept only while it exists and is not archived.
/// [lastWaterId] is the water of the latest brew, kept by the same rule
/// against [waters].
BrewDefaults chooseBrewDefaults({
  required List<BrewMethod> sortedMethods,
  required String? lastLotId,
  required List<LotChoice> choices,
  required String? lastWaterId,
  required List<Water> waters,
}) {
  final method =
      sortedMethods.where((m) => !m.archived).firstOrNull ??
      sortedMethods.first;
  final usable = choices.any(
    (c) => c.stock.lot.id == lastLotId && !c.stock.lot.archived,
  );
  final water = waters.any((w) => w.id == lastWaterId && !w.archived);
  return BrewDefaults(
    methodId: method.id,
    lotId: usable ? lastLotId : null,
    waterId: water ? lastWaterId : null,
  );
}

/// What "Brew again" starts from (BT2-BT5, BL21); [bagSwitched] = the newest
/// bag of a coffee replaced a finished one.
typedef BrewAgainStart = ({
  String methodId,
  List<({String lotId, double grams})> parts,
  String? recipeId,
  BrewValues values,
  String? waterId,
  bool bagSwitched,
});

/// The values a new brew copies from [source]: its method, bags with their
/// grams (BT3 per part, BL21), recipe (BT5), numbers and water. Rating,
/// notes, time and TDS stay out.
///
/// Parts that land on the same bag merge (grams added, first position kept).
BrewAgainStart brewAgainStart(
  BrewEntry source,
  List<LotChoice> choices,
  List<Recipe> recipes,
) {
  final brew = source.brew;
  final parts = <({String lotId, double grams})>[];
  var switched = false;
  for (final part in source.parts) {
    final lotId = part.lot.id;
    final own = choices.where((c) => c.stock.lot.id == lotId).firstOrNull;
    var chosen = lotId;
    if (own != null && !_hasCoffee(own)) {
      final newest = _newestActive(choices, own.coffee.id);
      if (newest != null) {
        chosen = newest.stock.lot.id;
        switched = true;
      }
    }
    final at = parts.indexWhere((p) => p.lotId == chosen);
    if (at < 0) {
      parts.add((lotId: chosen, grams: part.grams));
    } else {
      parts[at] = (
        lotId: chosen,
        grams: roundGrams(parts[at].grams + part.grams),
      );
    }
  }
  return (
    methodId: brew.methodId,
    parts: parts,
    recipeId: recipes.any((r) => r.id == brew.recipeId) ? brew.recipeId : null,
    values: brew.values,
    waterId: brew.waterId,
    bagSwitched: switched,
  );
}

bool _hasCoffee(LotChoice c) =>
    !c.stock.lot.archived && c.stock.remainingGrams > 0;

/// The newest active bag of [coffeeId] with grams left: roast date, then
/// purchase date, then creation, newest first; missing dates last.
LotChoice? _newestActive(List<LotChoice> choices, String coffeeId) {
  final bags = [
    for (final c in choices)
      if (c.coffee.id == coffeeId && _hasCoffee(c)) c,
  ];
  int byDate(DateTime? a, DateTime? b) => switch ((a, b)) {
    (null, null) => 0,
    (null, _) => 1,
    (_, null) => -1,
    (final x?, final y?) => y.compareTo(x),
  };
  bags.sort((a, b) {
    final x = a.stock.lot;
    final y = b.stock.lot;
    var r = byDate(x.roastDate, y.roastDate);
    if (r == 0) r = byDate(x.purchaseDate, y.purchaseDate);
    return r != 0 ? r : y.createdAt.compareTo(x.createdAt);
  });
  return bags.firstOrNull;
}
