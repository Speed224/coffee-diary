import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/settings/stock_view.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/tokens.dart';
import '../data/coffees_providers.dart';
import '../data/coffees_repository.dart';
import '../data/stock_overview.dart';
import '../data/stock_view_providers.dart';
import 'stock_actions.dart';
import 'widgets/coffee_stock_card.dart';
import 'widgets/stock_view_sheets.dart';

/// The Stock tab: searchable list of coffees with the grams left per bag.
class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final coffees = ref.watch(coffeeViewsProvider);
    final lots = ref.watch(lotStocksProvider);
    final defaultThreshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    final view = ref.watch(stockViewProvider);
    final loaded = coffees.value != null && lots.value != null;
    final all = coffees.value ?? const <CoffeeView>[];
    final shown = loaded
        ? buildStockOverview(
            coffees: coffees.value!,
            lots: lots.value!,
            view: view,
            query: _query,
            labelOf: (item) => catalogLabel(l10n, item),
            defaultThreshold: defaultThreshold,
          )
        : const <CoffeeStock>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navStock),
        actions: [
          IconButton(
            icon: const Icon(Icons.sort),
            tooltip: l10n.stockSortTooltip,
            onPressed: () => showStockSheet(context, StockSortSheet.coffees()),
          ),
          IconButton(
            icon: Badge(
              isLabelVisible: view.filterCount > 0,
              label: Text('${view.filterCount}'),
              child: const Icon(Icons.filter_list),
            ),
            tooltip: l10n.stockFiltersTooltip,
            onPressed: () => showStockSheet(context, const StockFiltersSheet()),
          ),
        ],
      ),
      body: Column(
        children: [
          if (all.isNotEmpty) _controls(l10n),
          Expanded(
            child: !loaded
                ? const SizedBox.shrink()
                : all.isEmpty
                ? EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: l10n.stockEmptyTitle,
                    message: l10n.stockEmptyMessage,
                  )
                : shown.isEmpty
                ? _noMatches(l10n, view)
                : ListView.builder(
                    padding: const EdgeInsets.only(
                      bottom: Sizes.fabStackClearance,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (context, i) =>
                        _card(shown[i], defaultThreshold),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _card(CoffeeStock stock, int defaultThreshold) {
    final id = stock.view.coffee.id;
    return CoffeeStockCard(
      key: ValueKey(id),
      stock: stock,
      defaultThreshold: defaultThreshold,
      onTap: () => context.push(AppRoutes.coffee(id)),
      actions: coffeeActions(
        context,
        ref,
        coffeeId: id,
        coffeeName: stock.view.coffee.name,
        bagCount: stock.active.length + stock.archived.length,
      ),
      inUseMessage: context.l10n.stockInUseError,
    );
  }

  Widget _controls(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(Spacing.m, Spacing.s, Spacing.m, 0),
    child: SearchBar(
      hintText: l10n.stockSearchHint,
      leading: const Icon(Icons.search),
      onChanged: (v) => setState(() => _query = v),
    ),
  );

  /// The search, the filters or "in stock" hide every coffee.
  Widget _noMatches(AppLocalizations l10n, StockView view) {
    if (_query.trim().isNotEmpty) {
      return EmptyState(icon: Icons.search_off, title: l10n.commonNoResults);
    }
    if (view.filterCount > 0) {
      return EmptyState(
        icon: Icons.filter_list_off,
        title: l10n.stockFiltersEmpty,
        action: TextButton(
          onPressed: () => changeStockView(ref, (v) => v.withoutFilters),
          child: Text(l10n.mapFiltersClear),
        ),
      );
    }
    return EmptyState(
      icon: Icons.inventory_2_outlined,
      title: l10n.stockNothingInStockTitle,
      message: l10n.stockNothingInStockMessage,
      action: TextButton(
        onPressed: () =>
            changeStockView(ref, (v) => v.copyWith(status: StockFilter.all)),
        child: Text(l10n.stockFilterAll),
      ),
    );
  }
}
