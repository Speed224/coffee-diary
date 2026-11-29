import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';
import '../core/settings/settings_providers.dart';
import '../core/ui/handed.dart';

class _Destination {
  const _Destination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.showNewBrew,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations) label;
  final bool showNewBrew;
}

// Order matches the branches of the shell route.
final List<_Destination> _destinations = [
  _Destination(
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
    label: (l) => l.navDiary,
    showNewBrew: true,
  ),
  _Destination(
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    label: (l) => l.navStock,
    showNewBrew: true,
  ),
  _Destination(
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    label: (l) => l.navSettings,
    showNewBrew: false,
  ),
];

/// Bottom-navigation scaffold around the tab branches.
class AppShell extends ConsumerWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final current = _destinations[shell.currentIndex];
    return Scaffold(
      body: shell,
      floatingActionButton: current.showNewBrew
          ? FloatingActionButton.extended(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(l10n.commonComingSoon))),
              icon: const Icon(Icons.add),
              label: Text(l10n.brewNew),
            )
          : null,
      floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label(l10n),
            ),
        ],
      ),
    );
  }
}
