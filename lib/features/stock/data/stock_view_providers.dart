import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_providers.dart';
import '../../../core/settings/stock_view.dart';
import 'coffees_providers.dart';

/// The Stock tab's sort and filters, from the settings (restored on start).
final stockViewProvider = Provider<StockView>(
  (ref) => ref.watch(settingsProvider.select((s) => s.stockView)),
);

/// Applies [edit] to the Stock view and saves it with the settings.
Future<void> changeStockView(
  WidgetRef ref,
  StockView Function(StockView) edit,
) => ref
    .read(settingsProvider.notifier)
    .change((s) => s.copyWith(stockView: edit(s.stockView)));

/// The Stock search text: kept while the app runs (across tabs), never
/// saved. Written by the bottom search bar, read by the list.
final stockQueryProvider = NotifierProvider<StockQuery, String>(StockQuery.new);

/// Holds [stockQueryProvider].
class StockQuery extends Notifier<String> {
  @override
  String build() => '';

  /// Replaces the search text.
  void set(String query) => state = query;
}

/// Whether the user has any coffee: Stock shows its search only then.
final stockHasCoffeesProvider = Provider<bool>(
  (ref) => ref.watch(coffeeViewsProvider).value?.isNotEmpty ?? false,
);
