import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/empty_state.dart';

/// Brew diary tab (empty state until brews exist).
class DiaryScreen extends StatelessWidget {
  const DiaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navDiary)),
      body: EmptyState(
        icon: Icons.menu_book_outlined,
        title: l10n.diaryEmptyTitle,
        message: l10n.diaryEmptyMessage,
      ),
    );
  }
}
