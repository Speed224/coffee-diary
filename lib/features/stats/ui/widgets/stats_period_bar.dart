import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../data/stats_period.dart';
import '../stats_providers.dart';
import 'period_bar.dart';

/// The [PeriodBar] bound to [statsPeriodProvider]; shared by the Stats tab
/// and the origins map.
class StatsPeriodBar extends ConsumerWidget {
  /// Creates the bar.
  const StatsPeriodBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PeriodBar<StatsPeriod>(
      values: StatsPeriod.values,
      selected: ref.watch(statsPeriodProvider),
      labelOf: (p) => l10n.statsPeriod(p.name),
      onChanged: ref.read(statsPeriodProvider.notifier).select,
    );
  }
}
