import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_chips.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/rating/ratings_repository.dart';
import '../../../../core/ui/score_bar.dart';
import '../../../../core/ui/section_header.dart';
import '../../../../core/ui/tokens.dart';

/// The "Rating" block of the brew detail: score, attributes, tags and notes,
/// or a hint when the brew is not rated. A rated brew gets an edit icon next
/// to the header.
class RatingSection extends StatelessWidget {
  /// Shows [rating] (null = not rated yet); [onEdit] opens the rating editor.
  const RatingSection({required this.rating, this.onEdit, super.key});

  /// The rating with its tags, or null.
  final RatingEntry? rating;

  /// Opens the rating editor; shown only when [rating] is not null.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final entry = rating;
    final notes = entry?.rating.notes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          l10n.ratingSection,
          trailing: entry == null || onEdit == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: l10n.ratingEdit,
                  onPressed: onEdit,
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
          child: entry == null
              ? Text(
                  l10n.ratingNotRated,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Spacing.s,
                  children: [
                    Text(
                      l10n.ratingScoreOutOf(entry.rating.overall),
                      style: theme.textTheme.headlineMedium,
                    ),
                    for (final MapEntry(:key, :value) in entry.scores.entries)
                      _Attribute(
                        label: l10n.ratingAttribute(key.name),
                        value: value,
                      ),
                    if (entry.flavors.isNotEmpty)
                      CatalogChips(items: entry.flavors),
                    if (notes != null) Text(notes),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Attribute extends StatelessWidget {
  const _Attribute({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Spacing.xs,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      ScoreBar(
        value: value,
        semanticLabel: label,
        height: Sizes.scoreBarCompact,
      ),
    ],
  );
}
