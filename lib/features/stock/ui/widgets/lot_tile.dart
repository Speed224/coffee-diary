import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/stock_math.dart';
import '../../../../core/ui/status_chip.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/numbers.dart';
import '../../../../core/utils/text.dart';

/// One bag: grams left with a progress bar, roast age and a status chip.
class LotTile extends StatelessWidget {
  /// [threshold] is the effective low-stock threshold in grams.
  const LotTile({
    required this.stock,
    required this.threshold,
    this.compact = false,
    this.onTap,
    this.trailing,
    super.key,
  });

  /// The bag and its used grams.
  final LotStock stock;

  /// Effective low-stock threshold in grams.
  final int threshold;

  /// Denser layout for lists inside cards; also hides the overdrawn hint.
  final bool compact;

  /// Called when the tile is tapped.
  final VoidCallback? onTap;

  /// Widget after the chip, e.g. a menu button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final lot = stock.lot;
    final remaining = stock.remainingGrams;
    final status = stockStatusOf(remaining, threshold);
    final chip = lot.archived
        ? (l10n.stockStatusArchived, StatusTone.neutral)
        : switch (status) {
            StockStatus.ok => null,
            StockStatus.low => (l10n.stockStatusLow, StatusTone.warning),
            StockStatus.finished => (
              l10n.stockStatusFinished,
              StatusTone.neutral,
            ),
            StockStatus.overdrawn => (
              l10n.stockStatusOverdrawn,
              StatusTone.danger,
            ),
          };
    final progress = (remaining / lot.weightGrams).clamp(0.0, 1.0);
    final subtle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final age = _ageText(context);

    return ListTile(
      dense: compact,
      onTap: onTap,
      title: Row(
        children: [
          Expanded(
            child: Text(
              l10n.stockRemaining(
                formatFieldDecimal(
                  Localizations.localeOf(context).toString(),
                  remaining,
                ),
                lot.weightGrams,
              ),
            ),
          ),
          if (chip != null) StatusChip(label: chip.$1, tone: chip.$2),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Spacing.xs,
        children: [
          LinearProgressIndicator(
            value: progress,
            color: theme.colorScheme.tertiary,
          ),
          if (age != null) Text(age, style: subtle),
          if (!compact && !lot.archived && status == StockStatus.overdrawn)
            Text(
              l10n.stockOverdrawnHint,
              style: subtle?.copyWith(color: theme.colorScheme.error),
            ),
        ],
      ),
      trailing: trailing,
    );
  }

  /// Roast date and age, or the purchase date when there is no roast date.
  String? _ageText(BuildContext context) {
    final lot = stock.lot;
    final format = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    final roast = lot.roastDate;
    final bought = lot.purchaseDate;
    final opened = stock.effectiveOpenedDate;
    final status = stockStatusOf(stock.remainingGrams, threshold);
    final showOpened =
        opened != null &&
        !lot.archived &&
        (status == StockStatus.ok || status == StockStatus.low);
    return blankToNull(
      [
        if (roast != null)
          '${format.format(roast)} · '
              '${context.l10n.stockDaysOffRoast(daysSince(roast))}'
        else if (bought != null)
          format.format(bought),
        if (showOpened) context.l10n.stockOpenedDays(daysSince(opened)),
      ].join(' · '),
    );
  }
}
