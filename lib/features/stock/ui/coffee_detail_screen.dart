import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/stock/lots_repository.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/tokens.dart';
import '../data/coffees_providers.dart';
import '../data/stock_overview.dart';
import 'widgets/coffee_header.dart';
import 'widgets/lot_tile.dart';

enum _CoffeeAction { edit, delete }

enum _LotAction { archive, unarchive, delete }

/// A coffee with its bags; edit, delete and add a bag from here.
class CoffeeDetailScreen extends ConsumerWidget {
  const CoffeeDetailScreen({required this.coffeeId, super.key});

  final String coffeeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(coffeeViewProvider(coffeeId)).value;
    final lots = ref.watch(lotStocksProvider).value;
    final threshold = ref.watch(
      settingsProvider.select((s) => s.lowStockDefaultGrams),
    );
    if (view == null || lots == null) return Scaffold(appBar: AppBar());
    final stock = buildStockOverview(
      coffees: [view],
      lots: lots,
      filter: StockFilter.all,
      query: '',
      labelOf: (_) => '',
    ).single;
    final bagCount = stock.active.length + stock.archived.length;

    Widget tile(LotStock s) => LotTile(
      stock: s,
      threshold: s.thresholdWith(threshold),
      onTap: () => context.push(AppRoutes.lotEdit(s.lot.id)),
      trailing: _lotMenu(context, ref, s.lot),
    );

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.l10n.shareCardAction,
            onPressed: () => context.push(AppRoutes.coffeeShare(coffeeId)),
          ),
          PopupMenuButton<_CoffeeAction>(
            onSelected: (a) => switch (a) {
              _CoffeeAction.edit => context.push(
                AppRoutes.coffeeEdit(coffeeId),
              ),
              _CoffeeAction.delete => _confirmDelete(
                context,
                title: l10n.coffeeDeleteTitle,
                message: l10n.coffeeDeleteMessage(bagCount),
                confirmLabel: l10n.coffeeDelete,
                delete: () =>
                    ref.read(coffeesRepositoryProvider).delete(coffeeId),
                leaveScreen: true,
              ),
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _CoffeeAction.edit,
                child: Text(l10n.coffeeEdit),
              ),
              PopupMenuItem(
                value: _CoffeeAction.delete,
                child: Text(l10n.coffeeDelete),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Sizes.fabClearance),
        children: [
          CoffeeHeader(view: view),
          if (bagCount == 0)
            EmptyState(
              icon: Icons.inventory_2_outlined,
              title: l10n.coffeeNoBagsTitle,
              message: l10n.coffeeNoBagsMessage,
            ),
          if (stock.active.isNotEmpty) ...[
            SectionHeader(l10n.coffeeBags),
            for (final s in stock.active) tile(s),
          ],
          if (stock.archived.isNotEmpty) ...[
            SectionHeader(l10n.coffeeArchivedBags),
            for (final s in stock.archived) tile(s),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => context.push(AppRoutes.lotNew(coffeeId)),
        icon: const Icon(Icons.add),
        label: Text(l10n.coffeeAddBag),
      ),
      floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
    );
  }

  Widget _lotMenu(BuildContext context, WidgetRef ref, Lot lot) {
    final l10n = context.l10n;
    final repo = ref.read(lotsRepositoryProvider);
    return PopupMenuButton<_LotAction>(
      onSelected: (a) => switch (a) {
        _LotAction.archive => _run(
          context,
          () => repo.setArchived(lot.id, true),
        ),
        _LotAction.unarchive => _run(
          context,
          () => repo.setArchived(lot.id, false),
        ),
        _LotAction.delete => _confirmDelete(
          context,
          title: l10n.lotDeleteTitle,
          message: l10n.lotDeleteMessage,
          confirmLabel: l10n.lotDelete,
          delete: () => repo.delete(lot.id),
        ),
      },
      itemBuilder: (_) => [
        if (lot.archived)
          PopupMenuItem(
            value: _LotAction.unarchive,
            child: Text(l10n.lotUnarchive),
          )
        else
          PopupMenuItem(
            value: _LotAction.archive,
            child: Text(l10n.lotArchive),
          ),
        PopupMenuItem(value: _LotAction.delete, child: Text(l10n.lotDelete)),
      ],
    );
  }
}

void _showError(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// Runs a write and reports a failure with a SnackBar.
Future<void> _run(BuildContext context, Future<void> Function() action) async {
  final l10n = context.l10n;
  try {
    await action();
  } on Exception {
    if (context.mounted) _showError(context, l10n.commonSaveError);
  }
}

/// Confirms, then deletes; a bag or coffee used by brews gets a hint to archive.
Future<void> _confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required Future<void> Function() delete,
  bool leaveScreen = false,
}) async {
  final l10n = context.l10n;
  final confirmed = await showConfirmDialog(
    context: context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    destructive: true,
  );
  if (!confirmed || !context.mounted) return;
  try {
    await delete();
    if (leaveScreen && context.mounted) context.pop();
  } on StockInUseException {
    if (context.mounted) _showError(context, l10n.stockInUseError);
  } on Exception {
    if (context.mounted) _showError(context, l10n.commonSaveError);
  }
}
