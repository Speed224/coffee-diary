import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'tokens.dart';

/// One row of the recipe "Steps" block (ADR-0049): `icon · time or window ·
/// label · grams`, then the Delete icon. Tapping the row calls [onTap] (the
/// step sheet). [error] shows a red line under the row (a cross-step rule
/// such as an overlap).
///
/// Everything is preformatted by the caller; the row is one merged screen
/// reader node ([semanticsLabel], e.g. "Pour 1, 0:45 to 1:05, 105 grams") and
/// the Delete icon is its own button.
class StepRow extends StatelessWidget {
  /// Creates the row.
  const StepRow({
    required this.icon,
    required this.time,
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
    required this.onDelete,
    this.grams,
    this.error,
    this.leading,
    super.key,
  });

  /// The kind's glyph.
  final IconData icon;

  /// A time ("0:10") or a window ("0:45–1:05").
  final String time;

  /// The kind's name, or a note's text; one line with an ellipsis.
  final String label;

  /// Planned grams with the unit; omitted when null.
  final String? grams;

  /// Rule violation shown under the row.
  final String? error;

  /// Merged screen reader text of the row.
  final String semanticsLabel;

  /// Shown before the icon (the drag handle of a reorderable list).
  final Widget? leading;

  /// Opens the step sheet.
  final VoidCallback onTap;

  /// Removes the step.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final figures = text.bodyLarge?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ?leading,
            Expanded(
              child: Semantics(
                button: true,
                label: semanticsLabel,
                excludeSemantics: true,
                onTap: onTap,
                child: InkWell(
                  borderRadius: BorderRadius.circular(Spacing.s),
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Sizes.minTouch,
                    ),
                    child: Row(
                      spacing: Spacing.s,
                      children: [
                        Icon(icon, size: 20, color: scheme.primary),
                        Text(time, style: figures),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyLarge,
                          ),
                        ),
                        if (grams != null)
                          Text(
                            grams!,
                            style: figures?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.l10n.commonDelete,
              constraints: const BoxConstraints(
                minWidth: Sizes.minTouch,
                minHeight: Sizes.minTouch,
              ),
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: onDelete,
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: Spacing.xl),
            child: Text(
              error!,
              style: text.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
      ],
    );
  }
}
