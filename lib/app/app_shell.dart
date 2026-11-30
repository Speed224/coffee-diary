import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';
import '../core/settings/settings_providers.dart';
import '../core/ui/handed.dart';
import 'router.dart';

/// The primary action of a tab, shown as the shell FAB.
class _ShellAction {
  const _ShellAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String Function(AppLocalizations) label;
  final void Function(BuildContext) onPressed;
}

void _comingSoon(BuildContext context) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.commonComingSoon)));

class _Destination {
  const _Destination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.action,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations) label;
  final _ShellAction? action;
}

// Order matches the branches of the shell route.
final List<_Destination> _destinations = [
  _Destination(
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
    label: (l) => l.navDiary,
    action: _ShellAction(
      icon: Icons.add,
      label: (l) => l.brewNew,
      onPressed: _comingSoon,
    ),
  ),
  _Destination(
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    label: (l) => l.navStock,
    action: _ShellAction(
      icon: Icons.add,
      label: (l) => l.stockAddCoffee,
      onPressed: (context) => context.push(AppRoutes.coffeeNew),
    ),
  ),
  _Destination(
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    label: (l) => l.navSettings,
  ),
];

/// Bottom-navigation scaffold around the tab branches.
class AppShell extends ConsumerWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final action = _destinations[shell.currentIndex].action;
    return Scaffold(
      body: shell,
      floatingActionButton: action == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => action.onPressed(context),
              icon: Icon(action.icon),
              label: Text(action.label(l10n)),
            ),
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
