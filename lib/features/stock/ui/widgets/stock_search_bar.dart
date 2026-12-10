import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/search_field.dart';
import '../../data/stock_view_providers.dart';

/// The Stock row at the bottom of the tab, above the navigation (the shell's
/// bar accessory): search field, then the tab's [actions] (camera, +). While
/// typing, the shell lifts it above the keyboard and drops the actions. With
/// no coffee there is no field and no frame, the actions stay in place.
class StockSearchBar extends ConsumerStatefulWidget {
  /// Creates the bar.
  const StockSearchBar({this.actions = const [], super.key});

  /// The buttons beside the field, inner to outer.
  final List<Widget> actions;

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
    return BottomSearchBar(
      search: ref.watch(stockHasCoffeesProvider),
      actions: widget.actions,
      hint: context.l10n.stockSearchHint,
      controller: _controller,
      onChanged: ref.read(stockQueryProvider.notifier).set,
    );
  }
}
