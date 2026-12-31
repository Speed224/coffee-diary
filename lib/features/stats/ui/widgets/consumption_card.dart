import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/charts/bar_chart.dart';
import '../../../../core/ui/chips_field.dart';
import '../../../../core/utils/mass_format.dart';
import '../../data/stats_models.dart';
import '../../data/stats_period.dart';
import '../../data/stats_providers.dart';
import '../keep_last.dart';
import '../stats_format.dart';
import 'stats_card.dart';

/// Consumption per bucket as a bar chart, with a Grams / Brews switch; the
/// selected bar (the latest at first) is described under the title (ST5).
class ConsumptionCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const ConsumptionCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<ConsumptionCard> createState() => _ConsumptionCardState();
}

class _ConsumptionCardState extends ConsumerState<ConsumptionCard> {
  int? _selected;
  final _buckets = KeepLast<List<BucketStat>, StatsQuery>();

  @override
  void didUpdateWidget(ConsumptionCard old) {
    super.didUpdateWidget(old);
    if (old.query.range != widget.query.range) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metric = ref.watch(statsMetricProvider);
    final locale = Localizations.localeOf(context).toString();
    final buckets = _buckets(
      ref.watch(consumptionProvider(widget.query)),
      widget.query,
    );
    // The kept buckets belong to the range they were loaded for.
    final range = (_buckets.key ?? widget.query).range;
    final title = l10n.statsConsumption;
    final switcher = ChipsField<StatsMetric>(
      label: l10n.statsShow,
      options: StatsMetric.values,
      selected: {metric},
      labelOf: (m) => l10n.statsMetric(m.name),
      onChanged: (s) => ref.read(statsMetricProvider.notifier).select(s.first),
    );
    if (buckets == null || buckets.isEmpty) {
      return StatsCard(title: title, header: switcher, child: const SizedBox());
    }
    String describe(int i) => l10n.statsBarValue(
      bucketLabel(l10n, locale, range.bucket, range.edges[i]),
      formatMass(l10n, buckets[i].grams),
      l10n.statsBrewCount(buckets[i].brews),
    );
    final selected = (_selected ?? buckets.length - 1).clamp(
      0,
      buckets.length - 1,
    );
    final grams = metric == StatsMetric.grams;
    return StatsCard(
      title: title,
      subtitle: describe(selected),
      header: switcher,
      child: BarChart(
        values: [for (final b in buckets) grams ? b.grams : b.brews.toDouble()],
        axisLabels: [
          for (var i = 0; i < buckets.length; i++)
            bucketAxisLabel(locale, range.bucket, range.edges[i]),
        ],
        semanticLabels: [for (var i = 0; i < buckets.length; i++) describe(i)],
        selected: selected,
        onSelect: (i) => setState(() => _selected = i),
        integer: !grams,
        formatValue: (v) =>
            grams ? formatMass(l10n, v) : formatCount(locale, v.round()),
      ),
    );
  }
}
