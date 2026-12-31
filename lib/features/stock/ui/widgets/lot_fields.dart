import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/stock/lots_repository.dart';
import '../../../../core/stock/stock_math.dart' as math;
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
      pricePerKg = TextEditingController(
        text: _priceText(math.pricePerKg(lot?.price, lot?.weightGrams), locale),
      ),
      _locale = locale,
      threshold = TextEditingController(
        text: lot?.lowStockThresholdGrams?.toString(),
      ),
      notes = TextEditingController(text: lot?.notes),
      _roastDate = lot?.roastDate,
      _openedDate = lot?.openedDate,
      _purchaseDate = lot == null
          ? calendarDateUtc(today ?? DateTime.now())
          : lot.purchaseDate {
    _priceSeen = price.text;
    _perKgSeen = pricePerKg.text;
    _weightSeen = weight.text;
    weight.addListener(_onWeight);
    price.addListener(_onPrice);
    pricePerKg.addListener(_onPerKg);
  }

  /// Weight in grams.
  final TextEditingController weight;

  /// Price as typed.
  final TextEditingController price;

  /// Price per kilogram as typed; derived from [price] and the weight unless it
  /// was typed last (the anchor, OF8).
  final TextEditingController pricePerKg;

  final String? _locale;
  bool _perKgAnchor = false;
  bool _writing = false;

  /// Low-stock threshold in grams (blank = settings default).
  final TextEditingController threshold;

  /// Free notes.
  final TextEditingController notes;

  DateTime? _roastDate;
  DateTime? _purchaseDate;
  DateTime? _openedDate;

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

  /// Opened date (date-only UTC); null = the first brew's day (ADR-0055).
  DateTime? get openedDate => _openedDate;
  set openedDate(DateTime? value) {
    _openedDate = value;
    notifyListeners();
  }

  // Writes [target] without feeding the change back; blank when [value] is null.
  void _write(TextEditingController target, double? value) {
    _writing = true;
    target.text = _priceText(value, _locale) ?? '';
    _writing = false;
    if (target == price) _priceSeen = target.text;
    if (target == pricePerKg) _perKgSeen = target.text;
  }

  // Last text seen per controller: selection and focus changes also notify.
  late String _priceSeen, _perKgSeen, _weightSeen;

  void _setAnchor({required bool perKg}) {
    if (_perKgAnchor == perKg) return;
    _perKgAnchor = perKg;
    if (weightGrams == null) notifyListeners();
  }

  void _onPrice() {
    if (_writing || price.text == _priceSeen) return;
    _priceSeen = price.text;
    _setAnchor(perKg: false);
    _write(pricePerKg, math.pricePerKg(parseDecimal(price.text), weightGrams));
  }

  void _onPerKg() {
    if (_writing || pricePerKg.text == _perKgSeen) return;
    _perKgSeen = pricePerKg.text;
    _setAnchor(perKg: true);
    _write(
      price,
      math.priceFromPerKg(parseDecimal(pricePerKg.text), weightGrams),
    );
  }

  /// Which price field waits for the weight: the one computed from the
  /// other (per kg unless per kg was typed last); null once a weight is set.
  TextEditingController? get waitingForWeight => weightGrams != null
      ? null
      : _perKgAnchor
      ? price
      : pricePerKg;

  void _onWeight() {
    if (weight.text == _weightSeen) return;
    final hadWeight = _gramsOf(_weightSeen) != null;
    _weightSeen = weight.text;
    if (hadWeight != (weightGrams != null)) notifyListeners();
    if (_perKgAnchor) {
      // Per kg is kept; the price follows (kept as is until a weight exists).
      final perKg = parseDecimal(pricePerKg.text);
      final next = math.priceFromPerKg(perKg, weightGrams);
      if (next != null) _write(price, next);
    } else {
      _write(
        pricePerKg,
        math.pricePerKg(parseDecimal(price.text), weightGrams),
      );
    }
  }

  /// Fills the given values (a label read); null values are left alone.
  void prefill({int? weightGrams, DateTime? roastDate, double? price}) {
    if (weightGrams != null) weight.text = '$weightGrams';
    if (price != null) this.price.text = _priceText(price, _locale)!;
    if (roastDate != null) this.roastDate = roastDate;
  }

  /// The weight as typed, or null when blank or not a whole number.
  int? get weightGrams => _gramsOf(weight.text);

  static int? _gramsOf(String text) {
    final value = parseDecimal(text);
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
      openedDate: _openedDate,
      price: parseDecimal(price.text),
      lowStockThresholdGrams: parseDecimal(threshold.text)?.round(),
      notes: notes.text,
    );
  }

  @override
  void dispose() {
    weight.dispose();
    price.dispose();
    pricePerKg.dispose();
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
    this.firstBrewedAt,
    super.key,
  });

  /// Values of the fields.
  final LotFieldsController controller;

  /// Whether an empty weight is an error.
  final bool weightRequired;

  /// Helper under the weight field.
  final String? weightHelperText;

  /// When the bag was first brewed (UTC); null for a new bag or no brew.
  final DateTime? firstBrewedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final defaultThreshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final waiting = controller.waitingForWeight;
        final needsWeight = l10n.lotPriceNeedsWeight;
        final first = math.openedDateOf(null, firstBrewedAt);
        final openedHint = first == null
            ? null
            : l10n.lotOpenedFirstBrew(
                DateFormat.yMMMd(Localizations.localeOf(context).toString())
                    .format(first),
              );
        return Column(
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
            DateField(
              label: l10n.lotOpenedDate,
              value: controller.openedDate,
              onChanged: (d) => controller.openedDate = d,
              hintText: openedHint,
              helperText: l10n.lotOpenedHelper,
            ),
            // Not a FieldPair: one price computes the other, so the keyboard
            // closes instead of moving on (R25).
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Spacing.m,
              children: [
                Expanded(
                  child: NumberField(
                    label: l10n.fieldPrice,
                    controller: controller.price,
                    decimals: 2,
                    min: 0,
                    max: 1000000,
                    helperText: waiting == controller.price
                        ? needsWeight
                        : null,
                  ),
                ),
                Expanded(
                  child: NumberField(
                    label: l10n.fieldPricePerKg,
                    controller: controller.pricePerKg,
                    decimals: 2,
                    min: 0,
                    helperText: waiting == controller.pricePerKg
                        ? needsWeight
                        : null,
                  ),
                ),
              ],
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
        );
      },
    );
  }
}
