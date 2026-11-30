import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A labelled group of chips: single choice or multiple choice.
///
/// Single mode uses `ChoiceChip`s, [multiple] uses `FilterChip`s. [locked]
/// chips are selected and cannot be toggled. With [iconOnly] each chip shows
/// just its icon, and [labelOf] becomes its tooltip and semantic label.
class ChipsField<T> extends StatelessWidget {
  /// Creates the field; [iconOnly] needs an [iconOf].
  const ChipsField({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.labelOf,
    this.iconOf,
    this.multiple = false,
    this.iconOnly = false,
    this.locked = const {},
    this.helperText,
    super.key,
  }) : assert(!iconOnly || iconOf != null, 'iconOnly needs an iconOf');

  /// Caption above the chips.
  final String label;

  /// All chips, in display order.
  final List<T> options;

  /// The selected options.
  final Set<T> selected;

  /// Called with the new selection (single mode: just the tapped option).
  final ValueChanged<Set<T>> onChanged;

  /// Text of an option.
  final String Function(T) labelOf;

  /// Optional icon of an option.
  final IconData Function(T)? iconOf;

  /// Several chips can be on.
  final bool multiple;

  /// Show icons only (tooltip and semantics carry the text).
  final bool iconOnly;

  /// Options that are always on and disabled.
  final Set<T> locked;

  /// Optional line under the chips.
  final String? helperText;

  void _toggle(T option, bool on) {
    if (multiple) {
      onChanged(on ? {...selected, option} : ({...selected}..remove(option)));
    } else if (on) {
      onChanged({option});
    }
  }

  Widget _chip(T option) {
    final text = labelOf(option);
    final icon = iconOf == null ? null : Icon(iconOf!(option));
    final isOn = selected.contains(option) || locked.contains(option);
    final void Function(bool)? onSelected = locked.contains(option)
        ? null
        : (on) => _toggle(option, on);
    final Widget content = iconOnly
        ? Icon(iconOf!(option), semanticLabel: text)
        : Text(text);
    final avatar = iconOnly ? null : icon;
    return multiple
        ? FilterChip(
            label: content,
            avatar: avatar,
            tooltip: iconOnly ? text : null,
            selected: isOn,
            showCheckmark: icon == null,
            onSelected: onSelected,
          )
        : ChoiceChip(
            label: content,
            avatar: avatar,
            tooltip: iconOnly ? text : null,
            selected: isOn,
            showCheckmark: icon == null,
            onSelected: onSelected,
          );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelLarge?.copyWith(color: muted)),
        const SizedBox(height: Spacing.s),
        Wrap(
          spacing: Spacing.s,
          runSpacing: Spacing.s,
          children: [for (final o in options) _chip(o)],
        ),
        if (helperText != null) ...[
          const SizedBox(height: Spacing.xs),
          Text(
            helperText!,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ],
      ],
    );
  }
}
