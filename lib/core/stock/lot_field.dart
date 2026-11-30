import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import 'stock_math.dart';
import 'stock_providers.dart';

/// The picker label of [c]: coffee name, roaster, roast date and grams left,
/// skipping missing parts.
String lotChoiceLabel(AppLocalizations l10n, String locale, LotChoice c) {
  final roaster = c.coffee.roaster?.trim() ?? '';
  final roast = c.stock.lot.roastDate;
  return [
    c.coffee.name,
    if (roaster.isNotEmpty) roaster,
    if (roast != null) DateFormat.MMMd(locale).format(roast),
    l10n.unitGramsDecimal(c.stock.remainingGrams),
  ].join(' · ');
}

/// The bags to offer: active ones plus [selectedId], recently brewed first
/// (never used last), then coffee name A–Z, then roast date newest first.
List<LotChoice> sortLotChoices(List<LotChoice> all, String? selectedId) {
  int byDateDesc(DateTime? a, DateTime? b) =>
      a == null ? (b == null ? 0 : 1) : (b == null ? -1 : b.compareTo(a));
  return [
    for (final c in all)
      if (!c.stock.lot.archived || c.stock.lot.id == selectedId) c,
  ]..sort((a, b) {
    final used = byDateDesc(a.stock.lastBrewedAt, b.stock.lastBrewedAt);
    if (used != 0) return used;
    final name = a.coffee.name.toLowerCase().compareTo(
      b.coffee.name.toLowerCase(),
    );
    if (name != 0) return name;
    return byDateDesc(a.stock.lot.roastDate, b.stock.lot.roastDate);
  });
}

/// An optional bag picker with search and a "No bag" option (brew form).
///
/// Lists active bags plus the current one, even when archived. With a [dose]
/// it shows under the field the grams left after the brew, or a warning when
/// the bag runs short (B3).
class LotField extends ConsumerWidget {
  /// Creates the picker; [onChanged] gets the new bag id, or null for "No bag".
  const LotField({
    required this.selectedId,
    required this.onChanged,
    this.dose,
    this.counted = 0,
    super.key,
  });

  /// The chosen bag id.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String?> onChanged;

  /// The dose of this brew in grams; null hides the helper line.
  final double? dose;

  /// The dose this brew already used from the chosen bag (editing a brew).
  final double counted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final all = ref.watch(lotChoicesProvider).value ?? const <LotChoice>[];
    final current = all.where((c) => c.stock.lot.id == selectedId).firstOrNull;
    final options = sortLotChoices(all, selectedId);
    final dose = this.dose;
    final left = current == null || dose == null
        ? null
        : remainingAfterBrew(current.stock, dose: dose, counted: counted);
    final helper = left == null
        ? null
        : left < 0
        ? l10n.brewLotOverdrawn(-left)
        : l10n.brewLotLeftAfter(left);
    String label(LotChoice? c) =>
        c == null ? l10n.brewNoLot : lotChoiceLabel(l10n, locale, c);

    Future<void> open() async {
      final picked = await showChoiceSheet<LotChoice?>(
        context: context,
        title: l10n.brewLotField,
        options: [null, ...options],
        selected: current,
        labelOf: label,
        searchable: true,
      );
      if (picked != null) onChanged(picked.value?.stock.lot.id);
    }

    return PickerField(
      label: l10n.brewLotField,
      value: current == null ? null : label(current),
      helperText: helper,
      onTap: open,
      onClear: current == null ? null : () => onChanged(null),
    );
  }
}
