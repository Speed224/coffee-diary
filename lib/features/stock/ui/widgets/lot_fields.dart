import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/stock/lots_repository.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/numbers.dart';

/// Holds the values of the bag fields; notifies when a date changes.
///
/// Shared by the coffee form (first bag) and the bag form.
class LotFieldsController extends ChangeNotifier {
  /// Starts from [lot] when editing, else empty with today as purchase date.
  ///
  /// [locale] formats the price text (e.g. `12,50` for Italian).
  LotFieldsController({Lot? lot, DateTime? today, String? locale})
    : weight = TextEditingController(text: lot?.weightGrams.toString()),
      price = TextEditingController(text: _priceText(lot?.price, locale)),
      threshold = TextEditingController(
        text: lot?.lowStockThresholdGrams?.toString(),
      ),
      notes = TextEditingController(text: lot?.notes),
      _roastDate = lot?.roastDate,
      _purchaseDate = lot == null
          ? calendarDateUtc(today ?? DateTime.now())
          : lot.purchaseDate;

  /// Weight in grams.
  final TextEditingController weight;

  /// Price as typed.
  final TextEditingController price;

  /// Low-stock threshold in grams (blank = settings default).
  final TextEditingController threshold;

  /// Free notes.
  final TextEditingController notes;

  DateTime? _roastDate;
  DateTime? _purchaseDate;

  /// Roast date (date-only UTC).
  DateTime? get roastDate => _roastDate;
  set roastDate(DateTime? value) {
    _roastDate = value;
    notifyListeners();
  }

  /// Purchase date (date-only UTC).
  DateTime? get purchaseDate => _purchaseDate;
  set purchaseDate(DateTime? value) {
    _purchaseDate = value;
    notifyListeners();
  }

  /// The weight as typed, or null when blank or not a whole number.
  int? get weightGrams {
    final value = parseDecimal(weight.text);
    return value == null || value != value.roundToDouble()
        ? null
        : value.round();
  }

  /// The draft to save, or null while the weight is blank.
  ///
  /// Call it after the form validated, so every value is in range.
  LotDraft? toDraft() {
    final grams = weightGrams;
    if (grams == null) return null;
    return LotDraft(
      weightGrams: grams,
      roastDate: _roastDate,
      purchaseDate: _purchaseDate,
      price: parseDecimal(price.text),
      lowStockThresholdGrams: parseDecimal(threshold.text)?.round(),
      notes: notes.text,
    );
  }

  @override
  void dispose() {
    weight.dispose();
    price.dispose();
    threshold.dispose();
    notes.dispose();
    super.dispose();
  }
}

/// Formats [price] with [locale]'s decimal separator (no grouping), so
/// `parseDecimal` reads it back.
String? _priceText(double? price, String? locale) =>
    price == null ? null : NumberFormat('0.00', locale).format(price);

/// The bag form fields, used by the coffee and the bag forms.
class LotFields extends ConsumerWidget {
  /// Binds the fields to [controller]; [weightRequired] makes weight mandatory.
  const LotFields({
    required this.controller,
    required this.weightRequired,
    this.weightHelperText,
    super.key,
  });

  /// Values of the fields.
  final LotFieldsController controller;

  /// Whether an empty weight is an error.
  final bool weightRequired;

  /// Helper under the weight field.
  final String? weightHelperText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final defaultThreshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.m,
        children: [
          NumberField(
            label: l10n.fieldWeight,
            controller: controller.weight,
            min: 1,
            max: 100000,
            required: weightRequired,
            suffixText: l10n.unitGramsSuffix,
            helperText: weightHelperText,
          ),
          DateField(
            label: l10n.fieldRoastDate,
            value: controller.roastDate,
            onChanged: (d) => controller.roastDate = d,
          ),
          DateField(
            label: l10n.fieldPurchaseDate,
            value: controller.purchaseDate,
            onChanged: (d) => controller.purchaseDate = d,
          ),
          NumberField(
            label: l10n.fieldPrice,
            controller: controller.price,
            decimals: 2,
            min: 0,
            max: 1000000,
          ),
          NumberField(
            label: l10n.fieldLowStock,
            controller: controller.threshold,
            min: 0,
            max: 5000,
            suffixText: l10n.unitGramsSuffix,
            helperText: l10n.fieldLowStockHint(defaultThreshold),
          ),
          TextFormField(
            controller: controller.notes,
            decoration: InputDecoration(labelText: l10n.fieldNotes),
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    );
  }
}
