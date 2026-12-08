/// Most origins of one coffee (RB1): the colours of the split bar.
const int maxCoffeeOrigins = 5;

/// Checks the percentages of a coffee's origins (RB5), one entry per origin
/// (null = not set).
///
/// Throws [ArgumentError] / [RangeError]: more than [maxCoffeeOrigins]
/// origins, a percentage outside 1-100, a percentage with a single origin,
/// all set but not adding up to 100, or some set adding up to 100 or more.
void checkOriginPercents(List<int?> percents) {
  if (percents.length > maxCoffeeOrigins) {
    throw ArgumentError.value(percents.length, 'origins', 'too many');
  }
  for (final p in percents) {
    if (p != null && (p < 1 || p > 100)) {
      throw RangeError.value(p, 'percent', 'out of 1-100');
    }
  }
  final set = percents.nonNulls.toList();
  if (set.isEmpty) return;
  if (percents.length < 2) {
    throw ArgumentError.value(percents, 'percents', 'single origin');
  }
  final sum = set.fold<int>(0, (a, b) => a + b);
  if (set.length == percents.length) {
    if (sum != 100) {
      throw ArgumentError.value(sum, 'percents', 'must add up to 100');
    }
  } else if (sum >= 100) {
    throw ArgumentError.value(sum, 'percents', 'leave no share to the rest');
  }
}

/// The effective share (0-1, adding up to 1) of each origin (RB5): the set
/// percentages as given, the rest split equally; all equal when none is set;
/// empty for no origin. Expects percentages that pass [checkOriginPercents].
List<double> originShares(List<int?> percents) {
  if (percents.isEmpty) return const [];
  final set = percents.nonNulls.fold<int>(0, (a, b) => a + b);
  final unset = percents.where((p) => p == null).length;
  return [
    for (final p in percents) p != null ? p / 100 : (100 - set) / unset / 100,
  ];
}

/// The species mix (RB10): whole percentages per species id in
/// first-appearance order (null id = not set), summing to 100; empty when no
/// origin has a species.
List<({String? speciesId, int percent})> speciesMix(
  List<({String? speciesId, int? percent})> origins,
) {
  if (origins.every((o) => o.speciesId == null)) return const [];
  final shares = originShares([for (final o in origins) o.percent]);
  final order = <String?>[];
  final sum = <String?, double>{};
  for (var i = 0; i < origins.length; i++) {
    final id = origins[i].speciesId;
    if (!sum.containsKey(id)) order.add(id);
    sum[id] = (sum[id] ?? 0) + shares[i];
  }
  final parts = [for (final id in order) sum[id]!];
  final whole = _largestRemainder(parts);
  return [
    for (var i = 0; i < order.length; i++)
      (speciesId: order[i], percent: whole[i]),
  ];
}

/// Whole percentages of [shares] (summing to about 1) adding up to 100.
List<int> _largestRemainder(List<double> shares) {
  final exact = [for (final s in shares) s * 100];
  final result = [for (final e in exact) e.floor()];
  final order = List.generate(shares.length, (i) => i)
    ..sort((a, b) {
      final r = (exact[b] - result[b]).compareTo(exact[a] - result[a]);
      return r != 0 ? r : a.compareTo(b);
    });
  var left = 100 - result.fold<int>(0, (a, b) => a + b);
  for (final i in order) {
    if (left <= 0) break;
    result[i]++;
    left--;
  }
  return result;
}
