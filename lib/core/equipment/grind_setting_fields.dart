import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/number_field.dart';
import '../ui/step_slider_field.dart';
import '../ui/tokens.dart';
import '../utils/numbers.dart';
import 'brew_values.dart';
import 'brew_values_fields.dart';
import 'brew_values_format.dart';
import 'equipment_providers.dart';
import 'grind_scale.dart';

/// Which grind controls to show for [grinder] and the [loaded] stored values.
///
/// A stored value is never hidden (B11): clicks or RPM stay visible when the
/// grinder has no such scale, and the text stays while a text value is stored.
({bool text, bool clicks, bool rpm}) grindControls(
  Grinder? grinder,
  BrewValues loaded,
) => (
  text: grinder?.clickScale == null || loaded.grindSetting != null,
  clicks: grinder?.clickScale != null || loaded.grindClicks != null,
  rpm: grinder?.rpmScale != null || loaded.grindRpm != null,
);

/// The grind setting controls of a brew or recipe: a clicks slider and/or an
/// RPM slider when the grinder has those scales, else number fields for stored
/// values, plus the free text (what `BrewInput.text` builds).
class GrindSettingFields extends ConsumerWidget {
  /// Creates the controls over [controller]; [textController] is the free text.
  const GrindSettingFields({
    required this.controller,
    required this.label,
    required this.textController,
    super.key,
  });

  /// Holds the clicks, RPM and grinder id.
  final BrewValuesController controller;

  /// Label of the free-text field.
  final String label;

  /// Free-text grind setting.
  final TextEditingController textController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = controller.grinderId;
    final grinders = ref.watch(grindersProvider).value ?? const <Grinder>[];
    final grinder = grinders.where((g) => g.id == id).firstOrNull;
    final show = grindControls(grinder, controller.loaded);
    final clicks = grinder?.clickScale;
    final rpm = grinder?.rpmScale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Spacing.m,
      children: [
        if (show.clicks)
          clicks == null
              ? _ValueNumberField(
                  key: const ValueKey('clicks'),
                  label: l10n.grinderClicksTitle,
                  initial: controller.grindClicks,
                  decimals: 2,
                  min: minClicks,
                  max: maxClicks,
                  onChanged: (v) => controller.grindClicks = v,
                )
              : StepSliderField(
                  label: l10n.grinderClicksTitle,
                  value: controller.grindClicks,
                  scale: clicks.including(controller.grindClicks),
                  format: (v) => withDialText(
                    l10n.unitClicks(v),
                    v,
                    grinder?.dialNotation,
                  ),
                  onChanged: (v) => controller.grindClicks = v,
                ),
        if (show.rpm)
          rpm == null
              ? _ValueNumberField(
                  key: const ValueKey('rpm'),
                  label: l10n.grinderRpmTitle,
                  initial: controller.grindRpm?.toDouble(),
                  decimals: 0,
                  min: minRpm,
                  max: maxRpm,
                  onChanged: (v) => controller.grindRpm = v?.round(),
                )
              : StepSliderField(
                  label: l10n.grinderRpmTitle,
                  value: controller.grindRpm?.toDouble(),
                  scale: rpm.including(controller.grindRpm?.toDouble()),
                  format: (v) => l10n.unitRpm(v.round()),
                  onChanged: (v) => controller.grindRpm = v?.round(),
                ),
        if (show.text)
          TextFormField(
            controller: textController,
            decoration: InputDecoration(labelText: label),
          ),
      ],
    );
  }
}

/// A number field kept in sync with a nullable value (unparsable = null).
class _ValueNumberField extends StatefulWidget {
  const _ValueNumberField({
    required this.label,
    required this.initial,
    required this.decimals,
    required this.min,
    required this.max,
    required this.onChanged,
    super.key,
  });

  final String label;
  final double? initial;
  final int decimals;
  final num min, max;
  final ValueChanged<double?> onChanged;

  @override
  State<_ValueNumberField> createState() => _ValueNumberFieldState();
}

class _ValueNumberFieldState extends State<_ValueNumberField> {
  // Created on first build so the number uses the app language.
  late final _text = _create();

  String _format(double? v) => v == null
      ? ''
      : NumberFormat(
          '0.##',
          Localizations.localeOf(context).toString(),
        ).format(v);

  TextEditingController _create() =>
      TextEditingController(text: _format(widget.initial))
        ..addListener(() => widget.onChanged(parseDecimal(_text.text)));

  @override
  void didUpdateWidget(_ValueNumberField old) {
    super.didUpdateWidget(old);
    // A loaded value (recipe prefill) replaces what is typed; typing itself
    // reports the parsed value back, which then equals the text.
    if (widget.initial != parseDecimal(_text.text)) {
      _text.text = _format(widget.initial);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NumberField(
    label: widget.label,
    controller: _text,
    decimals: widget.decimals,
    min: widget.min,
    max: widget.max,
  );
}
