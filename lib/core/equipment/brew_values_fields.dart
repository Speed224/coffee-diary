import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/number_field.dart';
import '../ui/tokens.dart';
import '../utils/numbers.dart';
import '../utils/text.dart';
import 'brew_field.dart';
import 'brew_values.dart';
import 'brew_values_format.dart';
import 'grinder_field.dart';
import 'method_labels.dart';

/// Holds the typed brew values for [BrewValuesFields] (also M4's recipe prefill).
///
/// It owns one text controller per numeric or text field and the grinder id,
/// and notifies on every change so the ratio line updates while typing.
class BrewValuesController extends ChangeNotifier {
  /// Creates the controller; [locale] formats numbers in [load].
  BrewValuesController({
    required this.locale,
    BrewValues initial = const BrewValues(),
  }) {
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

  /// The text controller of a numeric or text [field].
  TextEditingController textOf(BrewField field) => _texts[field]!;

  /// The chosen grinder id.
  String? get grinderId => _grinderId;

  set grinderId(String? id) {
    if (id == _grinderId) return;
    _grinderId = id;
    notifyListeners();
  }

  void _fill(BrewValues v) {
    final f = NumberFormat('0.#', locale).format;
    for (final entry in _texts.entries) {
      if (!entry.key.isNumeric) continue;
      final amount = v.amountOf(entry.key);
      entry.value.text = amount == null ? '' : f(amount);
    }
    _texts[BrewField.grindSetting]!.text = v.grindSetting ?? '';
    _grinderId = v.grinderId;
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
  );

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// The value fields a [method] asks for, in enum order, plus the ratio line.
///
/// This holds the only `switch` over `BrewInput` that builds controls (see `brewFieldValueText` for text): which control each field uses.
class BrewValuesFields extends StatelessWidget {
  /// Creates the fields; the [controller] outlives method changes.
  const BrewValuesFields({
    required this.method,
    required this.controller,
    this.extraFields = const {},
    super.key,
  });

  /// The method deciding which fields show.
  final BrewMethod method;

  /// Holds the typed values.
  final BrewValuesController controller;

  /// Fields shown even when the method does not list them (stored values).
  final Set<BrewField> extraFields;

  Widget _field(BuildContext context, BrewField field) {
    final l10n = context.l10n;
    final label = brewFieldLabel(l10n, field);
    Widget number(String suffix) => NumberField(
      label: label,
      controller: controller.textOf(field),
      decimals: field.decimals,
      min: field.min,
      max: field.max,
      required: field.alwaysOn,
      suffixText: suffix,
    );
    return switch (field.input) {
      BrewInput.grams => number(l10n.unitGramsSuffix),
      BrewInput.celsius => number(l10n.unitCelsiusSuffix),
      BrewInput.grinder => GrinderField(
        selectedId: controller.grinderId,
        onChanged: (id) => controller.grinderId = id,
      ),
      BrewInput.text => TextFormField(
        controller: controller.textOf(field),
        decoration: InputDecoration(labelText: label),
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
        final basis = effectiveRatioBasis(method.fields, method.ratioBasis);
        final ratio = method.fields.contains(basis.field)
            ? brewRatio(controller.toValues(), basis)
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.m,
          children: [
            for (final f in BrewField.values)
              if (!f.isTimer &&
                  (method.fields.contains(f) || extraFields.contains(f)))
                _field(context, f),
            if (ratio != null)
              Text(
                l10n.brewRatioLabel(brewRatioText(l10n, ratio)),
                style: Theme.of(context).textTheme.titleMedium,
              ),
          ],
        );
      },
    );
  }
}
