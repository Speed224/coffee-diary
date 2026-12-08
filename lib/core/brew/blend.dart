import 'dart:math' as math;

import '../equipment/brew_field.dart';

/// Most bags in one brew (BL3).
const int maxBlendParts = 5;

/// One bag of a brew as the form and the repository pass it; [grams] is
/// ignored for a single bag (it takes the dose).
typedef BlendPartDraft = ({String lotId, double? grams});

/// Checks one part's [grams]: finite, 1-1000, at most 1 decimal.
void checkPartGrams(double grams, [String name = 'grams']) {
  if (!grams.isFinite) throw ArgumentError.value(grams, name, 'not finite');
  const dose = BrewField.dose;
  if (grams < dose.min! || grams > dose.max!) {
    throw RangeError.value(grams, name, 'out of ${dose.min}-${dose.max}');
  }
  final scaled = grams * math.pow(10, dose.decimals);
  if ((scaled - scaled.round()).abs() > 1e-6) {
    throw ArgumentError.value(
      grams,
      name,
      'more than ${dose.decimals} decimals',
    );
  }
}

/// Checks [parts] and returns the brew's dose: [dose] for 0 or 1 part, else
/// the sum of the parts rounded to 0.1 g (BL4-BL5).
///
/// Throws [ArgumentError] / [RangeError]: more than [maxBlendParts] parts, a
/// bag twice, a blend part without grams, grams out of 1-1000 or with more
/// than one decimal, a sum out of the dose limits.
double checkBlend(List<BlendPartDraft> parts, double dose) {
  if (parts.length > maxBlendParts) {
    throw ArgumentError.value(parts.length, 'parts', 'too many');
  }
  if (parts.map((p) => p.lotId).toSet().length != parts.length) {
    throw ArgumentError.value(parts, 'parts', 'a bag twice');
  }
  if (parts.length < 2) return dose;
  var sum = 0.0;
  for (final p in parts) {
    final grams = p.grams;
    if (grams == null) throw ArgumentError.notNull('grams');
    checkPartGrams(grams);
    sum += grams;
  }
  final total = (sum * 10).roundToDouble() / 10;
  checkPartGrams(total, 'dose');
  return total;
}

/// Whole percentages of [grams] adding up to 100 (largest remainder; ties go
/// to the earlier part); all zeros when the total is 0 (BL12).
List<int> blendPercents(List<double> grams) {
  final total = grams.fold<double>(0, (a, b) => a + b);
  if (total <= 0) return List.filled(grams.length, 0);
  final exact = [for (final g in grams) g * 100 / total];
  final result = [for (final e in exact) e.floor()];
  final order = List.generate(grams.length, (i) => i)
    ..sort((a, b) {
      final byRemainder = (exact[b] - result[b]).compareTo(
        exact[a] - result[a],
      );
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });
  var left = 100 - result.fold<int>(0, (a, b) => a + b);
  for (final i in order) {
    if (left <= 0) break;
    result[i]++;
    left--;
  }
  return result;
}

/// Grams per coffee in first-appearance order (bags of one coffee add up):
/// what the bar and the legend draw. A missing grams counts 0.
List<({String coffeeId, String name, double grams})> blendByCoffee(
  List<({String coffeeId, String name, double? grams})> parts,
) {
  final order = <String>[];
  final names = <String, String>{};
  final grams = <String, double>{};
  for (final p in parts) {
    if (!grams.containsKey(p.coffeeId)) {
      order.add(p.coffeeId);
      names[p.coffeeId] = p.name;
    }
    grams[p.coffeeId] = (grams[p.coffeeId] ?? 0) + (p.grams ?? 0);
  }
  return [
    for (final id in order) (coffeeId: id, name: names[id]!, grams: grams[id]!),
  ];
}
