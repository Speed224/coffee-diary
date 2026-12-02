import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/search_field.dart';
import '../../data/stock_view_providers.dart';

/// The Stock search at the bottom of the tab, above the navigation (the
/// shell's bar accessory): the FABs float above it and, while typing, the
/// shell lifts it above the keyboard. Hidden while there is no coffee.
class StockSearchBar extends ConsumerStatefulWidget {
  /// Creates the bar.
  const StockSearchBar({super.key});

  @override
  ConsumerState<StockSearchBar> createState() => _StockSearchBarState();
}

class _StockSearchBarState extends ConsumerState<StockSearchBar> {
  // Restores the text when the bar comes back (another tab, first coffee).
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(stockQueryProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(stockHasCoffeesProvider)) return const SizedBox.shrink();
    return BottomSearchBar(
      hint: context.l10n.stockSearchHint,
      controller: _controller,
      onChanged: ref.read(stockQueryProvider.notifier).set,
    );
  }
}
