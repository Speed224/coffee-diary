import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../brew/brew_timing.dart';
import '../l10n/l10n.dart';
import '../utils/durations.dart';
import 'field_pair.dart';
import 'theme.dart';

/// Text controller for a [DurationField] that keeps the stored precision.
///
/// While the text still equals the formatted [initial], [duration] returns
/// [initial] itself (sub-second parts survive); otherwise it parses the text.
class DurationController extends TextEditingController {
  /// Creates the controller showing [initial] as `m:ss` (empty when null).
  DurationController({Duration? initial})
    : _initial = initial,
      super(text: initial == null ? '' : formatBrewDuration(initial));

  final Duration? _initial;

  /// The entered duration; null when empty or not parseable.
  Duration? get duration {
    final initial = _initial;
    if (initial != null && text == formatBrewDuration(initial)) return initial;
    return parseBrewDuration(text);
  }
}

/// Formats a time while it is typed, so digits alone are enough.
///
/// Digits are laid out like a stopwatch entry ([formatDurationDigits]):
/// `316` shows `3:16`, `10000` shows `1:00:00`. A typed or pasted `.`, `,` or
/// `:` is a separator (`3,16` is `3:16`): that text, like a paste or an edit in
/// the middle, is kept as typed until its separators are deleted. Other characters are dropped. An edit that
/// would pass [maxDurationDigits] digits or [maxBrewTime] is refused. The caret
/// stays at the end.
class DurationInputFormatter extends TextInputFormatter {
  /// Creates the formatter.
  const DurationInputFormatter();

  static final RegExp _separator = RegExp('[.,:]');
  static final RegExp _comma = RegExp('[.,]');
  static final RegExp _other = RegExp(r'[^\d:]');
  static final RegExp _nonDigit = RegExp(r'\D');

  /// Longest text kept as typed (`48:00:00`).
  static const int _maxLength = 8;

  /// [digits] without leading zeros beyond a `0:ss` form, then laid out.
  static String _auto(String digits) {
    var d = digits.replaceAll(_nonDigit, '');
    while (d.length > 3 && d.startsWith('0')) {
      d = d.substring(1);
    }
    return formatDurationDigits(d);
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    final raw = newValue.text;
    final text = raw.replaceAll(_comma, ':').replaceAll(_other, '');
    // Typing at the end of an auto-formatted text keeps it auto-formatted:
    // digits added, or characters deleted. Anything else with a separator
    // (a typed `.`, a paste, an edit in the middle) is kept as typed.
    final typing =
        old == _auto(old) &&
        (raw.startsWith(old)
            ? !raw.substring(old.length).contains(_separator)
            : old.startsWith(raw));
    final asTyped = text.contains(':') && !typing;
    final result = asTyped ? text : _auto(text);
    final digits = result.replaceAll(_nonDigit, '');
    if (asTyped
        ? result.length > _maxLength
        : digits.length > maxDurationDigits) {
      return oldValue;
    }
    final value = parseBrewDuration(result);
    if (value != null && value > maxBrewTime) return oldValue;
    // Unchanged text keeps the composing range and selection (like the SDK's
    // FilteringTextInputFormatter).
    if (result == newValue.text) return newValue;
    return TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: result.length),
    );
  }
}

/// A form field for a time: `m:ss`, `h:mm:ss`, or digits only (`316` is 3:16).
///
/// Shows the number keyboard; [DurationInputFormatter] adds the colons.
///
/// Validates the format and the [maxBrewTime] limit before [validator].
class DurationField extends StatelessWidget {
  /// Creates the field.
  const DurationField({
    required this.label,
    required this.controller,
    this.required = false,
    this.validator,
    this.helperText,
    this.icon,
    this.accent = false,
    super.key,
  });

  /// Field label.
  final String label;

  /// Holds the typed text and the stored value.
  final DurationController controller;

  /// Whether an empty value is an error.
  final bool required;

  /// Extra check on a valid (or empty, null) duration; returns an error text.
  final String? Function(Duration?)? validator;

  /// Helper line under the field.
  final String? helperText;

  /// Optional prefix icon.
  final IconData? icon;

  /// Paints the label, icon and outline in the green (tertiary) role, e.g. bloom.
  final bool accent;

  String? _validate(AppLocalizations l10n) {
    if (controller.text.trim().isEmpty) {
      return required ? l10n.validationRequired : validator?.call(null);
    }
    final value = controller.duration;
    if (value == null) return l10n.validationDurationFormat;
    if (value > maxBrewTime) return l10n.validationDurationMax;
    return validator?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final tint = accent ? theme.colorScheme.tertiary : null;
    final softTint = accent
        ? theme.extension<AppColors>()?.tertiaryOutline
        : null;
    final inputs = theme.inputDecorationTheme;
    // The theme's field border with only its color replaced (width stays).
    InputBorder? tinted(InputBorder? base, Color? color) =>
        color == null || base is! OutlineInputBorder
        ? base
        : base.copyWith(borderSide: base.borderSide.copyWith(color: color));
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: const [DurationInputFormatter()],
      textInputAction: FieldPair.inputAction(context),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (_) => _validate(l10n),
      decoration: InputDecoration(
        labelText: label,
        hintText: l10n.durationHint,
        helperText: helperText,
        prefixIcon: icon == null ? null : Icon(icon, color: tint),
        labelStyle: tint == null ? null : TextStyle(color: tint),
        floatingLabelStyle: tint == null ? null : TextStyle(color: tint),
        enabledBorder: tinted(inputs.enabledBorder, softTint),
        focusedBorder: tinted(inputs.focusedBorder, tint),
      ),
    );
  }
}
