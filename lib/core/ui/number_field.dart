import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../utils/numbers.dart';
import 'field_pair.dart';

/// A numeric form field: accepts `,` or `.`, validates required, number and range.
class NumberField extends StatelessWidget {
  /// [decimals] is the number of decimal places allowed (0 = whole numbers).
  const NumberField({
    required this.label,
    this.controller,
    this.decimals = 0,
    this.min,
    this.max,
    this.required = false,
    this.suffixText,
    this.hintText,
    this.helperText,
    this.helperStyle,
    this.autofocus = false,
    this.readOnly = false,
    this.extraValidator,
    super.key,
  });

  /// Field label.
  final String label;

  /// Holds the typed text; parse it with `parseDecimal`.
  final TextEditingController? controller;

  /// Decimal places allowed.
  final int decimals;

  /// Smallest accepted value, if any.
  final num? min;

  /// Largest accepted value, if any.
  final num? max;

  /// Whether an empty value is an error.
  final bool required;

  /// Unit shown after the text.
  final String? suffixText;

  /// Hint shown while empty.
  final String? hintText;

  /// Helper text under the field (wraps up to three lines).
  final String? helperText;

  /// Style of [helperText] (a warning colour); the theme's when null.
  final TextStyle? helperStyle;

  /// Whether the field takes focus (and the keyboard) when shown.
  final bool autofocus;

  /// Shows a computed value: not editable, no keyboard or focus, a faint fill;
  /// the checks still run, so an out-of-range value shows its error.
  final bool readOnly;

  /// Extra check on the trimmed text, run after the built-in ones pass (also
  /// on an empty optional field); returns an error text or null.
  final String? Function(String text)? extraValidator;

  String? _validate(String? text, AppLocalizations l10n, String locale) {
    final raw = (text ?? '').trim();
    if (raw.isEmpty) {
      return required ? l10n.validationRequired : extraValidator?.call(raw);
    }
    final value = parseDecimal(raw);
    final fraction = raw.split(RegExp('[.,]')).skip(1).join();
    if (value == null || fraction.length > decimals) {
      return l10n.validationNumber;
    }
    final f = NumberFormat.decimalPattern(locale).format;
    final low = min != null && value < min!;
    final high = max != null && value > max!;
    if (!low && !high) return extraValidator?.call(raw);
    if (min != null && max != null) {
      return l10n.validationRange(f(min!), f(max!));
    }
    return low ? l10n.validationMin(f(min!)) : l10n.validationMax(f(max!));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    return TextFormField(
      controller: controller,
      autofocus: autofocus && !readOnly,
      readOnly: readOnly,
      canRequestFocus: !readOnly,
      enableInteractiveSelection: !readOnly,
      keyboardType: TextInputType.numberWithOptions(decimal: decimals > 0),
      textInputAction: FieldPair.inputAction(context),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(decimals > 0 ? r'[0-9.,]' : '[0-9]'),
        ),
      ],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (text) => _validate(text, l10n, locale),
      decoration: InputDecoration(
        filled: readOnly,
        fillColor: readOnly
            ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.04)
            : null,
        labelText: label,
        suffixText: suffixText,
        hintText: hintText,
        helperText: helperText,
        helperStyle: helperStyle,
        helperMaxLines: 3,
      ),
    );
  }
}
