import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'tokens.dart';

/// The times of one brew as ONE bounded block: an outlined card headed
/// "Times", the bloom first, a single "Pours" group with numbered rows, a
/// divider, then the emphasized total.
///
/// The slots take widgets so the same block holds read-only [TimesRow]s (brew
/// detail) and editable fields (edit-times page, the grams of the pours on the
/// brew and recipe forms, ADR-0047). Every slot is optional; [title] and
/// [icon] default to "Times" with a timer, and [poursLabel] (default true)
/// shows the "Pours" caption over the pours.
class TimesBlock extends StatelessWidget {
  /// Creates the block.
  const TimesBlock({
    this.bloom,
    this.pours = const [],
    this.poursFooter,
    this.total,
    this.title,
    this.icon = Icons.timer_outlined,
    this.poursLabel = true,
    super.key,
  });

  /// Heading; "Times" when null.
  final String? title;

  /// Icon before the heading.
  final IconData icon;

  /// Whether the "Pours" caption heads the pours group.
  final bool poursLabel;

  /// First row (bloom).
  final Widget? bloom;

  /// Rows of the pours group, labelled 1, 2, 3...
  final List<Widget> pours;

  /// Shown under the pours (e.g. the add button); also opens the group.
  final Widget? poursFooter;

  /// Last row; drawn on a filled band so it reads as the total.
  final Widget? total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final showPours = pours.isNotEmpty || poursFooter != null;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.s,
          children: [
            Row(
              spacing: Spacing.s,
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                Text(
                  title ?? l10n.brewTimesBlockTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            ?bloom,
            if (showPours && poursLabel)
              Text(
                l10n.brewPours,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ...pours,
            ?poursFooter,
            if (total != null) ...[
              const Divider(height: Spacing.m),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(Spacing.s),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.s),
                  child: total,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One read-only row of a [TimesBlock]: label, time and the split after the
/// previous mark. [emphasized] makes it bold (the total); [tint] and [icon]
/// give the bloom its green.
class TimesRow extends StatelessWidget {
  /// Creates the row.
  const TimesRow({
    required this.label,
    required this.time,
    this.split,
    this.icon,
    this.tint,
    this.emphasized = false,
    super.key,
  });

  /// Row label: "Blooming", a pour number, "Total".
  final String label;

  /// The time, already formatted.
  final String time;

  /// Text under the label (e.g. `+0:30`); omitted when null.
  final String? split;

  /// Optional leading icon.
  final IconData? icon;

  /// Color of icon and label; the default text colors when null.
  final Color? tint;

  /// Bold label and larger time.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final labelStyle = (emphasized ? text.titleMedium : text.bodyLarge)
        ?.copyWith(
          color: tint,
          fontWeight: emphasized ? FontWeight.w700 : null,
        );
    final timeStyle = (emphasized ? text.titleLarge : text.bodyLarge)?.copyWith(
      fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        spacing: Spacing.s,
        children: [
          if (icon != null) Icon(icon, size: 20, color: tint),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                if (split != null)
                  Text(
                    split!,
                    style: text.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          Text(time, style: timeStyle),
        ],
      ),
    );
  }
}
