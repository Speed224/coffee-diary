import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';

/// The green line of a "Brew again" form: where the values came from.
class BrewCopiedLine extends StatelessWidget {
  /// Creates the line for the source brew's [title].
  const BrewCopiedLine({required this.title, super.key});

  /// Title of the brew the values were copied from.
  final String title;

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
          child: Text(
            context.l10n.brewAgainCopied(title),
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
