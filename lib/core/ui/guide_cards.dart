import 'package:material_ui/material_ui.dart';

import 'status_chip.dart';
import 'tokens.dart';

/// The highlighted "now" card of a guided brew (ADR-0049): a small [title]
/// ("Now · pour 1 of 2"), the big [main] instruction ("Pour 105 g"), the end
/// of the phase ([until], "until 1:05"), an optional progress bar and the
/// moving estimate lines.
///
/// Screen readers get one live node (title and main line, [semanticsLabel])
/// that changes only when the step changes; [estimate], [total] and the bar
/// move every second and stay separate, readable on focus. Text wraps, so
/// large text scales never clip it.
class GuideNowCard extends StatelessWidget {
  /// Creates the card; every part but [title] and [main] is optional.
  const GuideNowCard({
    required this.title,
    required this.main,
    this.until,
    this.progress,
    this.estimate,
    this.total,
    this.semanticsLabel,
    super.key,
  });

  /// Small heading, e.g. "Now · pour 1 of 2".
  final String title;

  /// The instruction, e.g. "Pour 105 g", "Wait".
  final String main;

  /// End of the phase, e.g. "until 1:05".
  final String? until;

  /// 0-1 along the phase; no bar when null.
  final double? progress;

  /// Live estimate, e.g. "≈ 37 g poured".
  final String? estimate;

  /// Small secondary line, e.g. "total ≈ 82 / 250 g".
  final String? total;

  /// The live-region text; [title] and [main] when null.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    const figures = [FontFeature.tabularFigures()];
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: scheme.primary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.s,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              label: semanticsLabel ?? '$title. $main',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Spacing.xs,
                children: [
                  Text(
                    title,
                    style: text.labelLarge?.copyWith(color: scheme.primary),
                  ),
                  Text(
                    main,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (until != null)
              Text(
                until!,
                style: text.titleMedium?.copyWith(fontFeatures: figures),
              ),
            if (progress != null)
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Spacing.xs),
                  child: LinearProgressIndicator(
                    value: progress!.clamp(0.0, 1.0),
                    minHeight: Spacing.s,
                    backgroundColor: scheme.surface,
                  ),
                ),
              ),
            if (estimate != null)
              Text(
                estimate!,
                style: text.titleLarge?.copyWith(fontFeatures: figures),
              ),
            if (total != null)
              Text(
                total!,
                style: text.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: figures,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The "next" pill under the now card: what comes after, e.g. "Wait until 1:15
/// · then pour 2 · 100 g". A neutral [StatusChip] that wraps to two lines.
class GuideNextPill extends StatelessWidget {
  /// Creates the pill.
  const GuideNextPill({required this.label, super.key});

  /// The whole sentence, already localized.
  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: StatusChip(
      label: label,
      tone: StatusTone.neutral,
      icon: Icons.skip_next,
      maxLines: 2,
    ),
  );
}
