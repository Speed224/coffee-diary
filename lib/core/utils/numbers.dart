final RegExp _decimal = RegExp(r'^[+-]?(\d+([.,]\d*)?|[.,]\d+)$');

/// Parses a user-typed decimal; `,` or `.` is the single decimal separator.
///
/// The input is trimmed and no digit grouping is accepted. Returns `null`
/// for blank, malformed (e.g. `1.2,3`, `x`) or non-finite (overflowing) text.
double? parseDecimal(String input) {
  final text = input.trim();
  if (!_decimal.hasMatch(text)) return null;
  final value = double.tryParse(text.replaceFirst(',', '.'));
  return value != null && value.isFinite ? value : null;
}
