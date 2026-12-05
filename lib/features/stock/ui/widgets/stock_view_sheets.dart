import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/settings/stock_view.dart';
import '../../../../core/ui/chips_field.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/picker_field.dart';
import '../../../../core/ui/safe_bottom.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/fold.dart';
import '../../data/coffees_providers.dart';
import '../../data/stock_view_providers.dart';

/// Opens [sheet] as the stock list's modal bottom sheet.
Future<void> showStockSheet(BuildContext context, Widget sheet) =>
    showSafeSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => sheet,
    );

/// A sort of the stock views: key and direction, applied as they change.
/// One sheet for both sorts kept in [StockView]: the Stock list's
/// ([StockSortSheet.coffees]) and the bags inside a coffee
/// ([StockSortSheet.bags]).
class StockSortSheet<K extends Enum> extends ConsumerWidget {
  /// Creates the sheet for the sort read by [keyOf] and [descendingOf] and
  /// written by [change] (null leaves that part as is).
  const StockSortSheet({
    required this.options,
    required this.keyOf,
    required this.descendingOf,
    required this.change,
    super.key,
  });

  /// The Stock list's sort.
  static StockSortSheet<StockSort> coffees() => StockSortSheet(
    options: StockSort.values,
    keyOf: (v) => v.sort,
    descendingOf: (v) => v.descending,
    change: (v, k, d) => v.copyWith(sort: k, descending: d),
  );

  /// The sort of the bags inside a coffee.
  static StockSortSheet<BagSort> bags() => StockSortSheet(
    options: BagSort.values,
    keyOf: (v) => v.bagSort,
    descendingOf: (v) => v.bagDescending,
    change: (v, k, d) => v.copyWith(bagSort: k, bagDescending: d),
  );

  /// The sort keys, in chip order (ARB `stockSortKey` cases).
  final List<K> options;

  /// The current key.
  final K Function(StockView) keyOf;

  /// The current direction.
  final bool Function(StockView) descendingOf;

  /// The view with the new key or direction.
  final StockView Function(StockView, K?, bool?) change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(stockViewProvider);
    return _SheetBody(
      title: l10n.stockSortTitle,
      children: [
        ChipsField<K>(
          label: l10n.stockSortBy,
          options: options,
          selected: {keyOf(view)},
          labelOf: (k) => l10n.stockSortKey(k.name),
          onChanged: (k) =>
              changeStockView(ref, (v) => change(v, k.first, null)),
        ),
        ChipsField<bool>(
          label: l10n.stockSortOrder,
          options: const [false, true],
          selected: {descendingOf(view)},
          labelOf: (d) =>
              d ? l10n.stockSortDescending : l10n.stockSortAscending,
          iconOf: (d) => d ? Icons.arrow_downward : Icons.arrow_upward,
          onChanged: (d) =>
              changeStockView(ref, (v) => change(v, null, d.first)),
        ),
      ],
    );
  }
}

/// The stock list's filters, applied as they change: bag state, origin,
/// roaster, process, roast level, low stock and favourites. The choices are the values
/// the coffees use.
class StockFiltersSheet extends ConsumerWidget {
  /// Creates the sheet.
  const StockFiltersSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(stockViewProvider);
    final coffees = ref.watch(coffeeViewsProvider).value ?? const [];
    String all(String? label) => label ?? l10n.mapFilterAll;

    Widget catalog(
      CatalogKind kind,
      String? selected,
      StockView Function(StockView, String?) set,
    ) {
      final items = ref.watch(catalogItemsProvider(kind)).value ?? const [];
      final used = {
        for (final c in coffees)
          for (final i in c.items[kind] ?? const <CatalogItem>[]) i.id,
      };
      String? labelOf(String? id) {
        final item = items.where((i) => i.id == id).firstOrNull;
        return item == null ? null : catalogLabel(l10n, item);
      }

      return ChoicePickerField<String?>(
        label: catalogKindTitle(l10n, kind),
        options: [
          null,
          for (final i in items)
            if (used.contains(i.id)) i.id,
        ],
        selected: selected,
        labelOf: (id) => all(labelOf(id)),
        onChanged: (id) => changeStockView(ref, (v) => set(v, id)),
        searchable: true,
      );
    }

    final roasters = {
      for (final c in coffees)
        if (c.coffee.roaster != null) c.coffee.roaster!,
    }.toList()..sort(compareFolded);
    return _SheetBody(
      title: l10n.stockFiltersTitle,
      children: [
        ChipsField<StockFilter>(
          label: l10n.stockFilterShow,
          options: StockFilter.values,
          selected: {view.status},
          labelOf: (s) => l10n.stockFilterStatus(s.name),
          onChanged: (s) =>
              changeStockView(ref, (v) => v.copyWith(status: s.first)),
        ),
        catalog(
          CatalogKind.origin,
          view.originId,
          (v, id) => v.copyWith(originId: id),
        ),
        ChoicePickerField<String?>(
          label: l10n.fieldRoaster,
          options: [null, ...roasters],
          selected: view.roaster,
          labelOf: all,
          onChanged: (r) => changeStockView(ref, (v) => v.copyWith(roaster: r)),
          searchable: true,
        ),
        catalog(
          CatalogKind.process,
          view.processId,
          (v, id) => v.copyWith(processId: id),
        ),
        catalog(
          CatalogKind.roastLevel,
          view.roastLevelId,
          (v, id) => v.copyWith(roastLevelId: id),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.stockFilterLowOnly),
          value: view.lowStockOnly,
          onChanged: (on) =>
              changeStockView(ref, (v) => v.copyWith(lowStockOnly: on)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.stockFilterFavorites),
          value: view.favoritesOnly,
          onChanged: (on) =>
              changeStockView(ref, (v) => v.copyWith(favoritesOnly: on)),
        ),
        // Filters apply live; the sheet closes on dismiss (no OK).
        HandedAlign(
          child: TextButton(
            onPressed: view.filterCount == 0
                ? null
                : () => changeStockView(ref, (v) => v.withoutFilters),
            child: Text(l10n.mapFiltersClear),
          ),
        ),
      ],
    );
  }
}

/// A sheet's title and fields, scrollable.
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Spacing.m,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        ...children,
      ],
    ),
  );
}
