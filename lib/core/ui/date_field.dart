import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/dates.dart';
import 'picker_field.dart';

/// A date-only picker field; values are `DateTime.utc(y, m, d)` and never shifted.
class DateField extends StatelessWidget {
  /// Opens a date picker (no future dates) and reports the chosen calendar date.
  const DateField({
    required this.label,
    required this.onChanged,
    this.value,
    this.hintText,
    this.helperText,
    super.key,
  });

  /// Field label.
  final String label;

  /// Current calendar date (UTC midnight), or null.
  final DateTime? value;

  /// Shown inside the empty field.
  final String? hintText;

  /// Helper line under the field.
  final String? helperText;

  /// Called with the new date, or null when cleared.
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = value;
    final locale = Localizations.localeOf(context).toString();
    return PickerField(
      label: label,
      hintText: hintText,
      helperText: helperText,
      value: current == null ? null : DateFormat.yMMMd(locale).format(current),
      onClear: () => onChanged(null),
      onTap: () async {
        final today = calendarDateUtc(DateTime.now());
        final initial = current == null || current.isAfter(today)
            ? today
            : current;
        // Imported dates may predate 2000: never assert, never clamp.
        final floor = DateTime(2000);
        final first = current != null && current.year < 2000
            ? DateTime(current.year, current.month, current.day)
            : floor;
        final picked = await showDatePicker(
          context: context,
          initialDate: DateTime(initial.year, initial.month, initial.day),
          firstDate: first,
          lastDate: DateTime(today.year, today.month, today.day),
        );
        if (picked != null) onChanged(calendarDateUtc(picked));
      },
    );
  }
}
