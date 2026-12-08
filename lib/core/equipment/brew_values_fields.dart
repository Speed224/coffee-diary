import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/field_pair.dart';
import '../ui/number_field.dart';
import '../ui/ratio_pill.dart';
import '../ui/tokens.dart';
import '../utils/numbers.dart';
import '../utils/text.dart';
import 'brew_field.dart';
import 'brew_method_config.dart';
import 'brew_values.dart';
import 'brew_values_format.dart';
import 'grind_setting_fields.dart';
import 'grinder_field.dart';
import 'method_labels.dart';

/// Holds the typed brew values for [BrewValuesFields] (also M4's recipe prefill).
///
/// It owns one text controller per numeric or text field and the grinder id,
/// and notifies on every change so the ratio pill updates while typing.
class BrewValuesController extends ChangeNotifier {
  /// Creates the controller; [locale] formats numbers in [load].
  BrewValuesController({
    required this.locale,
    BrewValues initial = const BrewValues(),
  }) : _loaded = initial {
    for (final c in _texts.values) {
      c.addListener(notifyListeners);
    }
    _fill(initial);
  }

  /// Locale used to format loaded numbers (e.g. `it` writes `15,5`).
  final String locale;

  final Map<BrewField, TextEditingController> _texts = {
    for (final f in BrewField.values)
      if (f.isNumeric || f.input == BrewInput.text) f: TextEditingController(),
  };
  String? _grinderId;
  double? _grindClicks;
  int? _grindRpm;
  BrewValues _loaded;

  /// The text controller of a numeric or text [field].
  TextEditingController textOf(BrewField field) => _texts[field]!;

  /// The chosen grinder id.
  String? get grinderId => _grinderId;

  /// Another grinder clears [grindClicks], [grindRpm] and their loaded memory
  /// (they mean nothing on a different grinder).
  set grinderId(String? id) {
    if (id == _grinderId) return;
    _grinderId = id;
    _grindClicks = null;
    _grindRpm = null;
    _loaded = BrewValues(
      grindSetting: blankToNull(_texts[BrewField.grindSetting]!.text),
    );
    notifyListeners();
  }

  /// The chosen click position.
  double? get grindClicks => _grindClicks;

  set grindClicks(double? value) {
    if (value == _grindClicks) return;
    _grindClicks = value;
    notifyListeners();
  }

  /// The chosen grinder speed.
  int? get grindRpm => _grindRpm;

  set grindRpm(int? value) {
    if (value == _grindRpm) return;
    _grindRpm = value;
    notifyListeners();
  }

  /// The values given at construction or to the last [load]; what a stored
  /// record held (B11: a stored value is never hidden).
  BrewValues get loaded => _loaded;

  void _fill(BrewValues v) {
    for (final entry in _texts.entries) {
      if (!entry.key.isNumeric) continue;
      entry.value.text = formatFieldDecimal(locale, v.amountOf(entry.key));
    }
    _texts[BrewField.grindSetting]!.text = v.grindSetting ?? '';
    _grinderId = v.grinderId;
    _grindClicks = v.grindClicks;
    _grindRpm = v.grindRpm;
    _loaded = v;
  }

  /// Replaces every field with [v] and notifies once.
  void load(BrewValues v) {
    _fill(v);
    notifyListeners();
  }

  double? _number(BrewField f) => parseDecimal(_texts[f]!.text);

  /// The typed values; unparsable or empty numbers are null.
  BrewValues toValues() => BrewValues(
    doseGrams: _number(BrewField.dose),
    waterGrams: _number(BrewField.water),
    beverageGrams: _number(BrewField.beverage),
    waterTempC: _number(BrewField.temperature)?.round(),
    grinderId: _grinderId,
    grindSetting: blankToNull(_texts[BrewField.grindSetting]!.text),
    grindClicks: _grindClicks,
    grindRpm: _grindRpm,
  );

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// The value fields a [method] asks for, in enum order, plus the live ratio pill.
///
/// This holds the only `switch` over `BrewInput` that builds controls (see
/// `brewFieldValueText` for text): which control each field uses.
class BrewValuesFields extends StatelessWidget {
  /// Creates the fields; the [controller] outlives method changes.
  const BrewValuesFields({
    required this.method,
    required this.controller,
    this.extraFields = const {},
    this.helperOf,
    this.afterOf,
    this.computedLabels = const {},
    super.key,
  });

  /// The method deciding which fields show.
  final BrewMethod method;

  /// Holds the typed values.
  final BrewValuesController controller;

  /// Fields shown even when the method does not list them (stored values).
  final Set<BrewField> extraFields;

  /// Helper text under a numeric field from the typed values (e.g. the
  /// "Pours add up to" hint, the yield estimate); null for none.
  final String? Function(BrewField field, BrewValues values)? helperOf;

  /// A widget placed right after [field]'s control (the TDS field after
  /// Coffee in cup, the grind hints after the grind setting); null for none.
  final Widget? Function(BrewField field, BrewValues values)? afterOf;

  /// Numeric fields whose value is computed elsewhere (the blend's Dose, the
  /// sum of its bags): each shows read-only under the given label.
  final Map<BrewField, String> computedLabels;

  Widget _field(BuildContext context, BrewField field, BrewValues values) {
    final l10n = context.l10n;
    final label = computedLabels[field] ?? brewFieldLabel(l10n, field);
    Widget number(String suffix) => NumberField(
      label: label,
      controller: controller.textOf(field),
      decimals: field.decimals,
      min: field.min,
      max: field.max,
      required: field.alwaysOn,
      readOnly: computedLabels.containsKey(field),
      suffixText: suffix,
      helperText: helperOf?.call(field, values),
    );
    return switch (field.input) {
      BrewInput.grams => number(l10n.unitGramsSuffix),
      BrewInput.celsius => number(l10n.unitCelsiusSuffix),
      BrewInput.grinder => GrinderField(
        selectedId: controller.grinderId,
        onChanged: (id) => controller.grinderId = id,
      ),
      BrewInput.text => GrindSettingFields(
        controller: controller,
        label: label,
        textController: controller.textOf(field),
      ),
      BrewInput.timer => const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final values = controller.toValues();
        final basis = effectiveRatioBasis(method.fields, method.ratioBasis);
        final ratio = method.fields.contains(basis.field)
            ? brewRatio(values, basis)
            : null;
        final shown = method.valueFieldsWith(extraFields);
        // Dose and the ratio's other field share a row, the ratio pill under.
        final pair =
            shown.contains(BrewField.dose) &&
                shown.contains(basis.field) &&
                basis.field != BrewField.dose
            ? [BrewField.dose, basis.field]
            : const <BrewField>[];
        Widget? afterOrNull(BrewField f) => afterOf?.call(f, values);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.m,
          children: [
            if (pair.isNotEmpty) ...[
              FieldPair(
                _field(context, pair[0], values),
                _field(context, pair[1], values),
              ),
              if (ratio != null)
                RatioPill(
                  label: l10n.brewRatioCaption,
                  value: brewRatioText(l10n, ratio),
                ),
              for (final f in pair) ?afterOrNull(f),
            ],
            for (final f in shown)
              if (!pair.contains(f)) ...[
                _field(context, f, values),
                ?afterOrNull(f),
              ],
            if (pair.isEmpty && ratio != null)
              RatioPill(
                label: l10n.brewRatioCaption,
                value: brewRatioText(l10n, ratio),
              ),
          ],
        );
      },
    );
  }
}
