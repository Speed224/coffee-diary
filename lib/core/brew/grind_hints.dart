import 'brew_timing.dart';
import 'brews_repository.dart';

/// A grind used before with a coffee and grinder (BT39).
typedef GrindHint = ({
  String? setting,
  double? clicks,
  int? rpm,
  double? averageScore,
  DateTime lastAt,
});

/// The grinds used before with the coffees [coffeeIds] (any bags; the same
/// set of coffees, BL22) on [grinderId], at most
/// [max]: rated ones first by average score, then newest, then the unrated by
/// newest. Brews are grouped by their stored setting, clicks and RPM; brews
/// with none of them are skipped, and so is [excludeBrewId] (the brew being
/// edited).
List<GrindHint> grindHints(
  List<BrewEntry> diary, {
  required Set<String> coffeeIds,
  required String grinderId,
  String? excludeBrewId,
  int max = 4,
}) {
  if (coffeeIds.isEmpty) return const [];
  final groups = <(String?, double?, int?), List<BrewEntry>>{};
  for (final e in diary) {
    final v = e.brew.values;
    final setting = v.grindSetting?.trim();
    final key = (
      setting == null || setting.isEmpty ? null : setting,
      v.grindClicks,
      v.grindRpm,
    );
    if (e.brew.id == excludeBrewId ||
        !_sameSet(e.coffeeIds, coffeeIds) ||
        v.grinderId != grinderId ||
        (key.$1 == null && key.$2 == null && key.$3 == null)) {
      continue;
    }
    (groups[key] ??= []).add(e);
  }
  final hints = <GrindHint>[
    for (final MapEntry(:key, :value) in groups.entries)
      (
        setting: key.$1,
        clicks: key.$2,
        rpm: key.$3,
        averageScore: _average([
          for (final e in value)
            if (e.rating != null) e.rating!.overall,
        ]),
        lastAt: value
            .map((e) => e.brew.brewedAt)
            .reduce((a, b) => a.isAfter(b) ? a : b),
      ),
  ];
  hints.sort((a, b) {
    final x = a.averageScore;
    final y = b.averageScore;
    if (x != null && y != null && x != y) return y.compareTo(x);
    if ((x == null) != (y == null)) return x == null ? 1 : -1;
    return b.lastAt.compareTo(a.lastAt);
  });
  return hints.take(max).toList();
}

double? _average(List<int> scores) =>
    scores.isEmpty ? null : scores.reduce((a, b) => a + b) / scores.length;

bool _sameSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);
