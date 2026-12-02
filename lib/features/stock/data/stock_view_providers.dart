import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_providers.dart';
import '../../../core/settings/stock_view.dart';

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
