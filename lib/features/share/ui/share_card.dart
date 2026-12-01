import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/coffee_mark.dart';
import '../../../core/ui/fit_text_height.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/theme.dart';
import '../../../core/ui/tokens.dart';
import '../data/share_card_data.dart';

/// Logical size of the card (4:5).
const Size shareCardSize = Size(360, 450);

/// Capture scale: 360 x 450 logical px become a 1080 x 1350 px image.
const double shareCardPixelRatio = 3;

/// The image card of a brew or a coffee (ADR-0030).
///
/// A fixed [shareCardSize] box with its own theme and no text scaling, so the
/// captured image never depends on the device. Content that is too tall shrinks
/// instead of overflowing.
class ShareCard extends StatelessWidget {
  /// Creates a card; [photo] is shown only when [ShareCardOptions.photo] is on.
  const ShareCard({
    required this.data,
    required this.options,
    this.photo,
    this.onSettled,
    super.key,
  });

  /// What the card shows.
  final ShareCardData data;

  /// Theme variant and the photo and notes switches.
  final ShareCardOptions options;

  /// Decoded photo provider, or null for a card without photo band.
  final ImageProvider? photo;

  /// Whether the text fit has settled, after every frame (see
  /// [FitTextHeight.onSettled]); a capture waits for true.
  final ValueChanged<bool>? onSettled;

  /// The background every pixel of the card's padding has, for [options].
  static Color backgroundOf(ShareCardOptions options) =>
      _themeOf(options).colorScheme.surface;

  static ThemeData _themeOf(ShareCardOptions options) =>
      options.brightness == Brightness.dark
      ? AppTheme.dark()
      : AppTheme.light();

  @override
  Widget build(BuildContext context) {
    final theme = _themeOf(options);
    final showPhoto = options.photo && photo != null;
    return Theme(
      data: theme,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: shareCardSize,
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(Spacing.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showPhoto) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.card),
                      child: SizedBox(
                        height: Sizes.shareCardPhoto,
                        child: Image(
                          image: photo!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: Spacing.s),
                  ],
                  Expanded(
                    child: FitTextHeight(
                      onSettled: onSettled,
                      child: _Body(
                        data: data,
                        showIcon: !showPhoto,
                        showNotes: options.notes,
                        compact: showPhoto,
                        notesLines: showPhoto ? 2 : 4,
                      ),
                    ),
                  ),
                  const _Footer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.data,
    required this.showIcon,
    required this.showNotes,
    required this.notesLines,
    required this.compact,
  });

  final ShareCardData data;
  final bool showIcon;
  final bool showNotes;
  final int notesLines;

  /// Photo cards: less vertical room, so a smaller score and tighter rows.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final eyebrow = data.eyebrow;
    final subtitle = data.subtitle;
    final tasteLine = data.tasteLine;
    final notes = data.notes;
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
                child: Icon(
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
        if (data.recipe.isNotEmpty)
          _Chips(labels: data.recipe, tone: StatusTone.neutral),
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

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: Spacing.m, thickness: 1, color: scheme.outlineVariant),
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
