import 'package:material_ui/material_ui.dart';

import '../brew/brew_timing.dart';
import '../l10n/l10n.dart';
import '../utils/durations.dart';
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

/// A form field for a time: `m:ss`, `h:mm:ss`, or plain seconds.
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
      keyboardType: TextInputType.datetime,
      textInputAction: TextInputAction.next,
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
