import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/capped_list.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/favorite_star.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/record_actions.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/waiting_page.dart';
import '../data/coffees_providers.dart';
import '../data/stock_overview.dart';
import '../data/stock_view_providers.dart';
import 'stock_actions.dart';
import 'widgets/coffee_header.dart';
import 'widgets/lot_tile.dart';
import 'widgets/stock_view_sheets.dart';

/// A coffee with its bags; edit, delete and add a bag from here.
class CoffeeDetailScreen extends ConsumerWidget {
  const CoffeeDetailScreen({required this.coffeeId, super.key});

  final String coffeeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final viewState = ref.watch(coffeeViewProvider(coffeeId));
    final lotsState = ref.watch(lotStocksProvider);
    final threshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    final view = viewState.value;
    final lots = lotsState.value;
    if (view == null || lots == null) {
      return WaitingPage(of: [viewState, lotsState]);
    }
    final stock = groupStock(coffees: [view], lots: lots).single;
    final order = ref.watch(stockViewProvider);
    final active = sortBags(stock.active, order);
    final archived = sortBags(stock.archived, order);
    final bagCount = stock.active.length + stock.archived.length;

    Widget tile(LotStock s) {
      final actions = lotActions(context, ref, s);
      return RecordActions(
        actions: actions,
        inUseMessage: l10n.stockInUseError,
        child: LotTile(
          stock: s,
          threshold: s.thresholdWith(threshold),
          onTap: () => context.push(AppRoutes.lotEdit(s.lot.id)),
          trailing: RecordActionsButton(
            actions: actions,
            inUseMessage: l10n.stockInUseError,
          ),
        ),
      );
    }

    return FloatingActionScaffold(
      appBar: AppBar(
        actions: [
          FavoriteToggle(
            value: view.coffee.favorite,
            onChanged: (on) => unawaited(
              ref.read(coffeesRepositoryProvider).setFavorite(coffeeId, on),
            ),
          ),
          IconButton(
            icon: const Icon(suggestIcon),
            tooltip: l10n.suggestTitle,
            onPressed: () =>
                context.push(AppRoutes.suggestions(coffeeIds: {coffeeId})),
          ),
          if (bagCount > 1)
            IconButton(
              icon: const Icon(Icons.swap_vert),
              tooltip: l10n.coffeeBagsSortTooltip,
              onPressed: () => showStockSheet(context, StockSortSheet.bags()),
            ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.l10n.shareCardAction,
            onPressed: () => context.push(AppRoutes.coffeeShare(coffeeId)),
          ),
          RecordActionsButton(
            actions: coffeeActions(
              context,
              ref,
              coffeeId: coffeeId,
              coffeeName: view.coffee.name,
              bagCount: bagCount,
              activeBags: active,
              share: false,
              onDeleted: () {
                if (context.mounted) context.pop();
              },
            ),
            inUseMessage: l10n.stockInUseError,
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: FloatingActionScaffold.clearance(context),
        ),
        children: [
          CoffeeHeader(view: view),
          if (bagCount == 0)
            EmptyState(
              icon: Icons.inventory_2_outlined,
              title: l10n.coffeeNoBagsTitle,
              message: l10n.coffeeNoBagsMessage,
            ),
          if (active.isNotEmpty) ...[
            SectionHeader(l10n.coffeeBags),
            CappedList(
              key: const ValueKey('active'),
              itemCount: active.length,
              itemBuilder: (_, i) => tile(active[i]),
            ),
          ],
          if (archived.isNotEmpty) ...[
            SectionHeader(l10n.coffeeArchivedBags),
            CappedList(
              key: const ValueKey('archived'),
              itemCount: archived.length,
              itemBuilder: (_, i) => tile(archived[i]),
            ),
          ],
        ],
      ),
      action: AddFab(
        label: l10n.coffeeAddBag,
        onPressed: () => context.push(AppRoutes.lotNew(coffeeId)),
      ),
    );
  }
}
