import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/numbers.dart';
import '../stats_providers.dart';
import 'stats_card.dart';

/// "Your year": the latest reviewable year with its brews and kilograms and a
/// Share button; a tap anywhere opens the year card preview (BT28). Nothing
/// is shown without a reviewable year, while loading or on an error.
class YearReviewCard extends ConsumerWidget {
  /// Creates the card.
  const YearReviewCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final year = ref.watch(reviewYearsProvider).value?.firstOrNull;
    if (year == null) return const SizedBox.shrink();
    final review = ref.watch(yearReviewProvider(year)).value;
    if (review == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final kg = formatFieldDecimal(
      locale,
      (review.totals.grams / 100).round() / 10,
    );
    void open() => context.push(AppRoutes.statsYear(year));
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.m),
      child: StatsCard(
        title: l10n.yearCardTileTitle('$year'),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.yearCardTileLine(review.totals.brews, kg),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            HandedAlign(
              child: TextButton(
                onPressed: open,
                child: Text(l10n.yearCardShare),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
