import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A labelled group of chips: single choice or multiple choice.
///
/// Single mode uses `ChoiceChip`s, [multiple] uses `FilterChip`s. [locked]
/// chips are selected and cannot be toggled. With [iconOnly] each chip shows
/// just its icon, and [labelOf] becomes its tooltip and semantic label.
/// With [scroll] the chips stay on one row that scrolls sideways, opening on
/// the selected chip (compact choices such as the stats periods).
class ChipsField<T> extends StatelessWidget {
  /// Creates the field; [iconOnly] needs an [iconOf].
  const ChipsField({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.labelOf,
    this.iconOf,
    this.semanticOf,
    this.multiple = false,
    this.allowNone = false,
    this.iconOnly = false,
    this.locked = const {},
    this.helperText,
    this.scroll = false,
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

  /// Optional icon of an option; may return null for a chip without avatar
  /// (it then shows the checkmark when selected).
  final IconData? Function(T)? iconOf;

  /// Optional full semantic label of an option (e.g. a prefix for chips that
  /// are only marked by an icon); null keeps the plain text.
  final String? Function(T)? semanticOf;

  /// Several chips can be on.
  final bool multiple;

  /// Single mode: tapping the selected chip clears the selection
  /// (`onChanged({})`).
  final bool allowNone;

  /// Show icons only (tooltip and semantics carry the text).
  final bool iconOnly;

  /// Options that are always on and disabled.
  final Set<T> locked;

  /// Optional line under the chips.
  final String? helperText;

  /// One row that scrolls sideways instead of wrapping.
  final bool scroll;

  void _toggle(T option, bool on) {
    if (multiple) {
      onChanged(on ? {...selected, option} : ({...selected}..remove(option)));
    } else if (on) {
      onChanged({option});
    } else if (allowNone) {
      onChanged({});
    }
  }

  Widget _chip(T option) {
    final text = labelOf(option);
    final data = iconOf?.call(option);
    final icon = data == null ? null : Icon(data);
    final isOn = selected.contains(option) || locked.contains(option);
    final void Function(bool)? onSelected = locked.contains(option)
        ? null
        : (on) => _toggle(option, on);
    final Widget content = iconOnly
        ? Icon(data, semanticLabel: text)
        : Text(text);
    final extra = semanticOf?.call(option);
    final Widget labelled = extra == null
        ? content
        : Semantics(label: extra, excludeSemantics: true, child: content);
    final avatar = iconOnly ? null : icon;
    return multiple
        ? FilterChip(
            label: labelled,
            avatar: avatar,
            tooltip: iconOnly ? text : null,
            selected: isOn,
            showCheckmark: icon == null,
            onSelected: onSelected,
          )
        : ChoiceChip(
            label: labelled,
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
        if (scroll)
          _ChipRow(
            chips: [for (final o in options) _chip(o)],
            selected: options.indexWhere(selected.contains),
          )
        else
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

/// One sideways-scrolling row of [chips] that shows chip [selected] (-1 for
/// none) when it opens.
class _ChipRow extends StatefulWidget {
  const _ChipRow({required this.chips, required this.selected});

  final List<Widget> chips;
  final int selected;

  @override
  State<_ChipRow> createState() => _ChipRowState();
}

class _ChipRowState extends State<_ChipRow> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedKey.currentContext;
      if (mounted && chip != null) {
        Scrollable.ensureVisible(chip, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: Spacing.s,
      children: [
        for (var i = 0; i < widget.chips.length; i++)
          i == widget.selected
              ? KeyedSubtree(key: _selectedKey, child: widget.chips[i])
              : widget.chips[i],
      ],
    ),
  );
}
