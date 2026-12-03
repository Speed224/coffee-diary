import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/equipment/equipment_providers.dart';
import '../../../../core/equipment/method_icon.dart';
import '../../../../core/equipment/method_icon_view.dart';
import '../../../../core/equipment/method_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../../data/stats_models.dart';
import '../charts/chart_style.dart';
import '../charts/range_bar.dart';
import '../keep_last.dart';
import '../stats_providers.dart';
import 'stats_card.dart';

String _time(int ms) => formatBrewDuration(Duration(milliseconds: ms));

/// Brew time per method: median, middle half and a min-max range bar, most
/// timed brews first (ST7). Each row has its own scale.
class BrewTimeCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const BrewTimeCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<BrewTimeCard> createState() => _BrewTimeCardState();
}

class _BrewTimeCardState extends ConsumerState<BrewTimeCard> {
  final _stats = KeepLast<List<TimeStat>, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider).value;
    final times = ref.watch(brewTimesProvider(query));
    if (times.hasError || ref.watch(brewMethodsProvider).hasError) {
      return StatsCard(
        title: l10n.statsBrewTimeTitle,
        emptyHint: l10n.commonLoadError,
        child: const SizedBox(),
      );
    }
    final stats = _stats(times, query);
    if (methods == null || stats == null) {
      return StatsCard(title: l10n.statsBrewTimeTitle, child: const SizedBox());
    }
    final rows = <Widget>[];
    // The query already orders by timed brews, then method id.
    for (final s in stats) {
      final method = methods.where((m) => m.id == s.methodId).firstOrNull;
      if (method == null) continue;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: Spacing.m));
      rows.add(_Row(stat: s, method: method));
    }
    return StatsCard(
      title: l10n.statsBrewTimeTitle,
      emptyHint: rows.isEmpty ? l10n.statsNoTimes : null,
      child: Column(children: rows),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.stat, required this.method});

  final TimeStat stat;
  final BrewMethod method;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final name = methodLabel(l10n, method);
    final from = _time(stat.p25Ms);
    final to = _time(stat.p75Ms);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: l10n.statsTimeRowSemantics(
        name,
        _time(stat.medianMs),
        from,
        to,
        stat.count,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MethodIconView(
                MethodIconValue.parse(method.icon),
                size: Sizes.minTouch / 2,
              ),
              const SizedBox(width: Spacing.s),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              Text(
                _time(stat.medianMs),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFeatures: ChartStyle.of(context).label.fontFeatures,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Text(l10n.statsMedian, style: muted),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          RangeBar(
            min: stat.minMs,
            p25: stat.p25Ms,
            median: stat.medianMs,
            p75: stat.p75Ms,
            max: stat.maxMs,
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            '${l10n.statsMiddleHalf(from, to)} · '
            '${l10n.statsBrewCount(stat.count)}',
            style: muted,
          ),
        ],
      ),
    );
  }
}
