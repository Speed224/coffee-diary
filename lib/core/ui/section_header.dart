import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Small caption introducing a group of rows, with an optional [trailing]
/// action (e.g. an edit icon button) at the end of the same row.
class SectionHeader extends StatelessWidget {
  /// Creates a header with [title].
  const SectionHeader(this.title, {this.trailing, super.key});

  /// Header text.
  final String title;

  /// Action at the end of the row; null for none.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Semantics(
      header: true,
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.secondary,
        ),
      ),
    );
    final action = trailing;
    if (action == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.m,
            Spacing.l,
            Spacing.m,
            Spacing.xs,
          ),
          child: text,
        ),
      );
    }
    // The action's own touch padding replaces the bottom and end spacing.
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Spacing.m,
        Spacing.s,
        Spacing.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(child: text),
          action,
        ],
      ),
    );
  }
}
