part of 'share_card.dart';

class _Body extends StatelessWidget {
  const _Body({
    required this.data,
    required this.showIcon,
    required this.showNotes,
    required this.showWater,
    required this.notesLines,
    required this.compact,
  });

  final ShareCardData data;
  final bool showIcon;
  final bool showNotes;
  final bool showWater;
  final int notesLines;

  /// Photo cards: less vertical room, so a smaller score, tighter rows, the
  /// subtitle on the eyebrow line and the recipe as one line, not chips.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    // Compact: the subtitle joins the eyebrow line to save a row.
    final top = [?data.eyebrow, if (compact) ?data.subtitle];
    final eyebrow = top.isEmpty ? null : top.join(' · ');
    final subtitle = compact ? null : data.subtitle;
    final tasteLine = data.tasteLine;
    final notes = data.notes;
    final water = showWater ? data.water : null;
    final score = data.score;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: compact ? Spacing.xs : Spacing.s,
      children: [
        Row(
          spacing: Spacing.s,
          children: [
            if (showIcon)
              Container(
                width: Sizes.shareCardIcon,
                height: Sizes.shareCardIcon,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: MethodIconView(
                  data.icon,
                  size: Sizes.shareCardGlyph,
                  color: scheme.secondary,
                ),
              ),
            if (eyebrow != null)
              Expanded(
                child: Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge?.merge(muted),
                ),
              ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Spacing.s,
          children: [
            Expanded(
              child: Text(
                data.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (score != null)
              Text.rich(
                TextSpan(
                  text: '$score',
                  style: (compact ? text.displaySmall : text.displayMedium)
                      ?.copyWith(
                        color: scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                  children: [
                    TextSpan(
                      text: context.l10n.shareCardOutOf,
                      style: text.titleMedium?.merge(muted),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (subtitle != null)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.merge(muted),
          ),
        for (final (i, line) in data.lines.indexed)
          Text(
            line,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // The origin line starts with a flag emoji: a size up keeps it legible.
            style: i == 0 ? text.bodyLarge : text.bodyMedium,
          ),
        if (data.recipe.isNotEmpty && compact)
          Text(
            data.recipe.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall,
          )
        else if (data.recipe.isNotEmpty)
          _Chips(labels: data.recipe, tone: StatusTone.neutral),
        if (water != null)
          Row(
            spacing: Spacing.xs,
            children: [
              Icon(
                waterIcon,
                size: Sizes.shareCardGlyph,
                color: scheme.tertiary,
              ),
              Expanded(
                child: Text(
                  water,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall,
                ),
              ),
            ],
          ),
        if (tasteLine != null)
          Text(
            tasteLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.merge(muted),
          ),
        if (data.flavors.isNotEmpty)
          _Chips(labels: data.flavors, tone: StatusTone.positive),
        if (showNotes && notes != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Spacing.xs,
            children: [
              Icon(
                Icons.format_quote,
                size: Sizes.shareCardGlyph,
                color: scheme.tertiary,
              ),
              Expanded(
                child: Text(
                  notes,
                  maxLines: notesLines,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.labels, required this.tone});

  final List<String> labels;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Spacing.xs,
    children: [
      for (final l in labels) StatusChip(label: l, tone: tone, dense: true),
    ],
  );
}

/// Divider and app mark at the foot of every image card.
class ShareCardFooter extends StatelessWidget {
  const ShareCardFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: Spacing.s, thickness: 1, color: scheme.outlineVariant),
        Row(
          spacing: Spacing.xs,
          children: [
            const CoffeeMark(size: Sizes.shareCardMark),
            Text(
              context.l10n.appTitle,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }
}
