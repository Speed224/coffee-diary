import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';

/// The green line of a "Brew again" form: where the values came from.
class BrewCopiedLine extends StatelessWidget {
  /// Creates the line for the source brew's [title].
  const BrewCopiedLine({required this.title, this.change, super.key});

  /// Title of the brew the values were copied from.
  final String title;

  /// The suggested change applied to the values, in words (R22); null for
  /// a plain Brew again.
  final String? change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_outline, size: Sizes.icon, color: color),
        const SizedBox(width: Spacing.s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.brewAgainCopied(title),
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
              if (change case final change?)
                Text(
                  context.l10n.brewAgainChange(change),
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
