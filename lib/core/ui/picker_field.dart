import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A read-only field with the text-field look that runs [onTap] (a sheet, a date picker).
class PickerField extends StatelessWidget {
  /// Shows [value], or just the floating [label] when [value] is null.
  const PickerField({
    required this.label,
    required this.onTap,
    this.value,
    this.onClear,
    this.helperText,
    this.enabled = true,
    super.key,
  });

  /// Field label.
  final String label;

  /// Current text; null means empty.
  final String? value;

  /// Opens the picker.
  final VoidCallback onTap;

  /// When set and [value] is not null, shows a clear button.
  final VoidCallback? onClear;

  /// Optional helper line under the field.
  final String? helperText;

  /// When false the field looks disabled and ignores taps (and the clear button is hidden).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null;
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
          suffixIcon: clear
              ? IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                  onPressed: onClear,
                )
              : const Icon(Icons.arrow_drop_down),
        ),
        child: Text(value ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
