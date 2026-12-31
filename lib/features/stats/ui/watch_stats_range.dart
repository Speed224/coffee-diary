import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/stats_period.dart';
import '../data/stats_providers.dart';

/// Watches [statsRangeProvider] for the locale's first day of the week.
AsyncValue<StatsRange?> watchStatsRange(WidgetRef ref, BuildContext context) {
  final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return ref.watch(statsRangeProvider(index == 0 ? 7 : index));
}
