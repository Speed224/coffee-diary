import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/settings/stock_view.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/filter_button.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import '../data/coffees_providers.dart';
import '../data/coffees_repository.dart';
import '../data/stock_overview.dart';
import '../data/stock_view_providers.dart';
import 'stock_actions.dart';
import 'widgets/coffee_stock_card.dart';
import 'widgets/stock_view_sheets.dart';

/// The Stock tab: searchable list of coffees with the grams left per bag.
///
/// The search sits at the bottom, in the thumb zone: the shell shows
/// `StockSearchBar` above the navigation, in one row with the camera and +.
class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  String get _query => ref.watch(stockQueryProvider);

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
            icon: const Icon(Icons.swap_vert),
            tooltip: l10n.stockSortTooltip,
            onPressed: () => showStockSheet(context, StockSortSheet.coffees()),
          ),
          FilterButton(
            count: view.filterCount,
            tooltip: l10n.stockFiltersTooltip,
            onPressed: () => showStockSheet(context, const StockFiltersSheet()),
          ),
        ],
      ),
      body: !loaded
          ? (coffees.loadFailed || lots.loadFailed
                ? const LoadError()
                : const SizedBox.shrink())
          : all.isEmpty
          ? EmptyState(
              icon: Icons.inventory_2_outlined,
              title: l10n.stockEmptyTitle,
              message: l10n.stockEmptyMessage,
            )
          : shown.isEmpty
          ? _noMatches(l10n, view)
          : ListView.builder(
              // Scrolling the list closes the search keyboard.
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: Spacing.s),
              itemCount: shown.length,
              itemBuilder: (context, i) => _card(shown[i], defaultThreshold),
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
        activeBags: stock.active,
      ),
      inUseMessage: context.l10n.stockInUseError,
    );
  }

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
