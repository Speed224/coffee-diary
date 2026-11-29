import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/empty_state.dart';

/// Coffee bags tab (empty state until bags exist).
class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navStock)),
      body: EmptyState(
        icon: Icons.inventory_2_outlined,
        title: l10n.stockEmptyTitle,
        message: l10n.stockEmptyMessage,
      ),
    );
  }
}
