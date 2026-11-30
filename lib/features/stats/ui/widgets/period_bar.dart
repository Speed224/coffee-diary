import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/tokens.dart';

/// The full-width period switch at the bottom of the Stats tab (and the
/// origins map): a [SegmentedButton] on `surfaceContainer` with a top
/// hairline, in the thumb zone just above the navigation bar.
///
/// It is a pure widget: the caller owns the selection and the labels, so it
/// holds no provider. Full width, so handedness does not apply.
class PeriodBar<T> extends StatelessWidget {
  /// Creates a bar with one segment per entry of [values], in order.
  const PeriodBar({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    super.key,
  });

  /// The choices, in display order.
  final List<T> values;

  /// The current choice.
  final T selected;

  /// Localized label of a choice.
  final String Function(T) labelOf;

  /// Called when another segment is tapped.
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.m,
          vertical: Spacing.s,
        ),
        child: SegmentedButton<T>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: [
            for (final v in values)
              ButtonSegment<T>(
                value: v,
                label: Text(labelOf(v), maxLines: 1, softWrap: false),
              ),
          ],
          selected: {selected},
          onSelectionChanged: (s) {
            if (s.first != selected) onChanged(s.first);
          },
        ),
      ),
    );
  }
}
