import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/favorite_star.dart';
import '../ui/marquee_text.dart';
import '../ui/status_chip.dart';
import '../ui/tokens.dart';

/// A bag as the brew form's picker shows it, in the sheet and in the closed
/// field (owner R18): the coffee name, a line of chips, the notes.
///
/// It takes plain values so it does not depend on the stock model; the picker
/// builds [semanticLabel] (the full sentence a screen reader reads).
class LotChoiceRow extends StatelessWidget {
  /// Creates the row; missing values ([roaster], dates, [notes]) show nothing.
  const LotChoiceRow({
    required this.name,
    required this.gramsLeft,
    required this.semanticLabel,
    this.roaster,
    this.low = false,
    this.favorite = false,
    this.roastDate,
    this.openedDate,
    this.notes,
    this.animate = false,
    super.key,
  });

  /// Coffee name (line 1).
  final String name;

  /// Roaster chip text; no chip when null or blank.
  final String? roaster;

  /// Grams left, shown as is ("0 g", "-12 g").
  final double gramsLeft;

  /// Low, finished or overdrawn: adds a warning icon to the grams chip.
  final bool low;

  /// The coffee is a favourite: a small star follows the name; it never
  /// scrolls with a long name.
  final bool favorite;

  /// Roast date chip; none when null.
  final DateTime? roastDate;

  /// Effective opened date chip; none when null.
  final DateTime? openedDate;

  /// Free notes (line 3); no line when null or blank.
  final String? notes;

  /// Whether lines 1 and 3 may scroll when too long.
  final bool animate;

  /// Read by screen readers instead of the visible texts.
  final String semanticLabel;

  /// Day and short month; the year too outside the current year.
  static String _date(DateTime d, String locale) =>
      (d.year == DateTime.now().year
              ? DateFormat.MMMd(locale)
              : DateFormat.yMMMd(locale))
          .format(d);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final roaster = this.roaster?.trim() ?? '';
    final notes = this.notes?.trim() ?? '';
    final roast = roastDate;
    final opened = openedDate;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: Spacing.xs,
        children: [
          if (favorite)
            Row(
              spacing: Spacing.xs,
              children: [
                Expanded(child: MarqueeText(name, animate: animate)),
                const FavoriteStar(),
              ],
            )
          else
            MarqueeText(name, animate: animate),
          Wrap(
            spacing: Spacing.xs,
            runSpacing: Spacing.xs,
            children: [
              if (roaster.isNotEmpty)
                StatusChip(
                  label: roaster,
                  tone: StatusTone.secondary,
                  compact: true,
                ),
              StatusChip(
                label: l10n.unitGramsDecimal(gramsLeft),
                tone: StatusTone.positive,
                compact: true,
                icon: low ? Icons.warning_amber_rounded : null,
              ),
              if (roast != null)
                StatusChip(
                  label: l10n.lotRowRoasted(_date(roast, locale)),
                  tone: StatusTone.primary,
                  compact: true,
                ),
              if (opened != null)
                StatusChip(
                  label: l10n.lotRowOpened(_date(opened, locale)),
                  tone: StatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          if (notes.isNotEmpty)
            MarqueeText(
              notes,
              animate: animate,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
