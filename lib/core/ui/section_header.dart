import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Small caption introducing a group of rows.
class SectionHeader extends StatelessWidget {
  /// Creates a header with [title].
  const SectionHeader(this.title, {super.key});

  /// Header text.
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.m,
            Spacing.l,
            Spacing.m,
            Spacing.xs,
          ),
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.secondary,
            ),
          ),
        ),
      ),
    );
  }
}
