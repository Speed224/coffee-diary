import 'package:material_ui/material_ui.dart';

import '../brew/brew_timing.dart';
import '../l10n/l10n.dart';
import '../utils/durations.dart';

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
      ),
    );
  }
}
