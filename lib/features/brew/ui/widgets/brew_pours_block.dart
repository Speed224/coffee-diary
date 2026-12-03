import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/brew/pour_grams.dart';
import '../../../../core/brew/pour_grams_fields.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/times_block.dart';
import '../../../../core/utils/durations.dart';
import '../../../../core/utils/numbers.dart';

/// The water rule of the brew form for [timing] (the timer's marks) with the
/// grams typed in [grams] and the water field's [water] (ADR-0047).
({WaterAdvice advice, double? sum}) brewWaterAdvice(
  BrewTiming timing,
  PourGramsController grams, {
  double? water,
}) {
  final t = grams.applyTo(timing);
  return adviseWater(
    pours: [for (final p in t.pours) p.grams],
    bloom: t.bloomPourGrams,
    hasBloom: t.bloomEndMs != null,
    water: water,
  );
}

/// Links the brew form's water field to the pours' grams (ADR-0047): fills
/// an empty water with the sum once every part has grams, and gives the
/// "Pours add up to" hint otherwise. A water the link filled follows the
/// pours (and is cleared again when they no longer add up); it never
/// overwrites a value the user typed.
class PourWaterLink {
  /// The water text this link filled; while the field holds it, it follows
  /// the pours.
  String? _filled;

  /// Fills [water] from [grams] on [marks] when the rule says so; empties a
  /// water it filled itself when the rule no longer gives a sum.
  void fill(
    BrewTiming marks,
    PourGramsController grams,
    TextEditingController water,
  ) {
    final text = water.text.trim();
    final own = _filled != null && text == _filled;
    if (text.isNotEmpty && !own) return;
    final advice = brewWaterAdvice(marks, grams);
    final sum = advice.sum;
    final next = advice.advice == WaterAdvice.fill && sum != null
        ? formatFieldDecimal(grams.locale, sum)
        : '';
    if (next == text) return;
    _filled = next.isEmpty ? null : next;
    water.text = next;
  }

  /// The hint under the water field when it differs from the sum.
  String? hint(
    AppLocalizations l10n,
    BrewTiming marks,
    PourGramsController grams,
    double? water,
  ) {
    final advice = brewWaterAdvice(marks, grams, water: water);
    final sum = advice.sum;
    if (advice.advice != WaterAdvice.mismatch || sum == null) return null;
    return l10n.brewPoursAddUp(l10n.unitGramsDecimal(sum));
  }
}

/// The "Pours" block of the brew form after the timer (ADR-0047): the bloom
/// and each pour with its time and a grams field, and the total poured when
/// every part has grams. Shows nothing without a bloom or a pour.
class BrewPoursBlock extends StatelessWidget {
  /// Creates the block for [timing] (paused or loaded times).
  const BrewPoursBlock({required this.timing, required this.grams, super.key});

  /// The times the rows show.
  final BrewTiming timing;

  /// Holds the typed grams.
  final PourGramsController grams;

  String _time(int ms) => formatBrewDuration(Duration(milliseconds: ms));

  @override
  Widget build(BuildContext context) {
    final bloom = timing.bloomEndMs;
    if (bloom == null && timing.pours.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final bloomPour = timing.bloomPourEndMs;
    return ListenableBuilder(
      listenable: grams,
      builder: (context, _) {
        final sum = brewWaterAdvice(timing, grams).sum;
        return TimesBlock(
          title: l10n.brewPours,
          icon: Icons.water_drop_outlined,
          poursLabel: false,
          bloom: bloom == null
              ? null
              : PourGramsRow(
                  label: l10n.brewBloom,
                  time: _time(bloom),
                  split: bloomPour == null
                      ? null
                      : l10n.brewBloomWaterUntil(_time(bloomPour)),
                  icon: Icons.local_florist_outlined,
                  tint: Theme.of(context).colorScheme.tertiary,
                  controller: grams.bloom,
                ),
          pours: [
            for (final (i, p) in timing.pours.indexed)
              PourGramsRow(
                key: ValueKey(i),
                label: '${i + 1}',
                time: formatPourInterval(p),
                controller: grams.entry(i).text,
              ),
          ],
          total: sum == null
              ? null
              : TimesRow(
                  label: l10n.brewPouredTotal,
                  time: l10n.unitGramsDecimal(sum),
                  emphasized: true,
                ),
        );
      },
    );
  }
}
