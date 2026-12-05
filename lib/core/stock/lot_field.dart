import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../settings/settings_providers.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import '../utils/fold.dart';
import 'lot_choice_row.dart';
import 'stock_math.dart';
import 'stock_providers.dart';

String _oneLine(String? text) =>
    (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Bag notes, " - ", coffee notes (either alone), whitespace runs as one
/// space; null when both are blank.
String? lotChoiceNotes(LotChoice c) {
  final parts = [
    _oneLine(c.stock.lot.notes),
    _oneLine(c.coffee.notes),
  ].where((p) => p.isNotEmpty);
  return parts.isEmpty ? null : parts.join(' - ');
}

/// What the sheet's search matches: name, roaster, bag notes, coffee notes.
String lotChoiceSearchText(LotChoice c) => [
  c.coffee.name,
  c.coffee.roaster,
  c.stock.lot.notes,
  c.coffee.notes,
].map(_oneLine).where((p) => p.isNotEmpty).join(' ');

/// The full sentence a screen reader reads for a row (BP15).
String lotChoiceLabel(
  AppLocalizations l10n,
  String locale,
  LotChoice c,
  int defaultThreshold,
) {
  final roaster = _oneLine(c.coffee.roaster);
  final roast = c.stock.lot.roastDate;
  final opened = c.stock.effectiveOpenedDate;
  final notes = lotChoiceNotes(c);
  final date = DateFormat.yMMMd(locale);
  final status = switch (c.stock.statusWith(defaultThreshold)) {
    StockStatus.ok => null,
    StockStatus.low => l10n.stockStatusLow,
    StockStatus.finished => l10n.stockStatusFinished,
    StockStatus.overdrawn => l10n.stockStatusOverdrawn,
  };
  return [
    c.coffee.name,
    if (c.coffee.favorite) l10n.coffeeFavorite,
    if (roaster.isNotEmpty) roaster,
    l10n.lotRowGramsLeft(
      NumberFormat.decimalPattern(locale).format(c.stock.remainingGrams),
    ),
    ?status,
    if (roast != null) l10n.lotRowRoastedFull(date.format(roast)),
    if (opened != null) l10n.lotRowOpened(date.format(opened)),
    ?notes,
  ].join(', ');
}

/// The bags to offer: active ones plus [selectedId], favourite coffees first,
/// then recently brewed first (never used last), then coffee name A–Z, then roast date newest first.
List<LotChoice> sortLotChoices(List<LotChoice> all, String? selectedId) {
  int byDateDesc(DateTime? a, DateTime? b) =>
      a == null ? (b == null ? 0 : 1) : (b == null ? -1 : b.compareTo(a));
  return [
    for (final c in all)
      if (!c.stock.lot.archived || c.stock.lot.id == selectedId) c,
  ]..sort((a, b) {
    if (a.coffee.favorite != b.coffee.favorite) {
      return a.coffee.favorite ? -1 : 1;
    }
    final used = byDateDesc(a.stock.lastBrewedAt, b.stock.lastBrewedAt);
    if (used != 0) return used;
    final name = compareFolded(a.coffee.name, b.coffee.name);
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
    final threshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    LotChoiceRow row(LotChoice c, {required bool animate}) => LotChoiceRow(
      name: c.coffee.name,
      roaster: c.coffee.roaster,
      gramsLeft: c.stock.remainingGrams,
      low: c.stock.statusWith(threshold) != StockStatus.ok,
      favorite: c.coffee.favorite,
      roastDate: c.stock.lot.roastDate,
      openedDate: c.stock.effectiveOpenedDate,
      notes: lotChoiceNotes(c),
      animate: animate,
      semanticLabel: lotChoiceLabel(l10n, locale, c, threshold),
    );

    Future<void> open() async {
      final picked = await showChoiceSheet<LotChoice?>(
        context: context,
        title: l10n.brewLotField,
        options: [null, ...options],
        selected: current,
        labelOf: (c) => c == null ? l10n.brewNoLot : lotChoiceSearchText(c),
        titleOf: (c, selected) =>
            c == null ? Text(l10n.brewNoLot) : row(c, animate: selected),
        searchable: true,
      );
      if (picked != null) onChanged(picked.value?.stock.lot.id);
    }

    return PickerField(
      label: l10n.brewLotField,
      content: current == null ? null : row(current, animate: true),
      helperText: helper,
      onTap: open,
      onClear: current == null ? null : () => onChanged(null),
    );
  }
}
