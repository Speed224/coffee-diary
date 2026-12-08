import 'package:material_ui/material_ui.dart';

import 'choice_sheet.dart';
import 'tokens.dart';

/// A read-only field with the text-field look that runs [onTap] (a sheet, a date picker).
class PickerField extends StatelessWidget {
  /// Shows [value], or just the floating [label] when [value] is null.
  const PickerField({
    required this.label,
    required this.onTap,
    this.value,
    this.content,
    this.hintText,
    this.onClear,
    this.clearTooltip,
    this.helperText,
    this.prefix,
    this.enabled = true,
    super.key,
  });

  /// Field label.
  final String label;

  /// Current text; null means empty.
  final String? value;

  /// Shown instead of the text of [value]; with it the field counts as filled
  /// (a rich row, e.g. a bag).
  final Widget? content;

  /// Shown inside the empty field; the label then always floats.
  final String? hintText;

  /// Opens the picker.
  final VoidCallback onTap;

  /// When set and [value] is not null, shows a clear button.
  final VoidCallback? onClear;

  /// Tooltip and screen reader text of the clear button; the Material
  /// "Clear" when null.
  final String? clearTooltip;

  /// Optional helper line under the field.
  final String? helperText;

  /// Optional widget before the value (the chosen method icon).
  final Widget? prefix;

  /// When false the field looks disabled and ignores taps (and the clear button is hidden).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null || content != null;
    final clear = enabled && hasValue && onClear != null;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(Radii.field),
      child: InputDecorator(
        isEmpty: !hasValue,
        decoration: InputDecoration(
          enabled: enabled,
          labelText: label,
          helperText: helperText,
          hintText: hintText,
          floatingLabelBehavior: hintText == null
              ? null
              : FloatingLabelBehavior.always,
          // The icon slot is at least 48x48 and would stretch the prefix:
          // centre it at its own size instead.
          prefixIcon: prefix == null
              ? null
              : Center(widthFactor: 1, heightFactor: 1, child: prefix),
          suffixIcon: clear
              ? IconButton(
                  icon: const Icon(Icons.close),
                  tooltip:
                      clearTooltip ??
                      MaterialLocalizations.of(context).clearButtonTooltip,
                  onPressed: onClear,
                )
              : const Icon(Icons.arrow_drop_down),
        ),
        child:
            content ??
            Text(value ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// A [PickerField] showing [selected] that picks one of [options] in a
/// [showChoiceSheet] titled [label] (filter sheets).
class ChoicePickerField<T> extends StatelessWidget {
  /// Creates the field; [searchable] adds a search box to the sheet.
  const ChoicePickerField({
    required this.label,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.searchable = false,
    super.key,
  });

  /// Field label and sheet title.
  final String label;

  /// The choices, in display order.
  final List<T> options;

  /// The current choice.
  final T selected;

  /// Text of a choice.
  final String Function(T) labelOf;

  /// Called with the picked choice.
  final ValueChanged<T> onChanged;

  /// Whether the sheet has a search box.
  final bool searchable;

  @override
  Widget build(BuildContext context) => PickerField(
    label: label,
    value: labelOf(selected),
    onTap: () async {
      final picked = await showChoiceSheet<T>(
        context: context,
        title: label,
        options: options,
        selected: selected,
        labelOf: labelOf,
        searchable: searchable,
      );
      if (picked != null) onChanged(picked.value);
    },
  );
}
