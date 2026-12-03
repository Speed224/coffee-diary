import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/brew/pour_grams.dart';
import '../../../../core/brew/pour_grams_controller.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/pour_grams_field.dart';
import '../../../../core/ui/times_block.dart';
import '../../../../core/utils/durations.dart';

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
