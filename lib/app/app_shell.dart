import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';
import '../core/photos/photo_flow.dart';
import '../core/settings/app_settings.dart';
import '../core/settings/settings_providers.dart';
import '../core/ui/handed.dart';
import '../core/ui/tokens.dart';
import 'router.dart';

/// The primary action of a tab, shown as the shell FAB.
class _ShellAction {
  const _ShellAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.secondary,
  });

  /// A small button stacked above this one, on the same handed side.
  final _ShellAction? secondary;

  final IconData icon;
  final String Function(AppLocalizations) label;
  final void Function(BuildContext) onPressed;
}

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
      onPressed: (context) => context.push(AppRoutes.brewNew),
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
      secondary: _ShellAction(
        icon: Icons.photo_camera_outlined,
        label: (l) => l.stockAddFromPhoto,
        onPressed: _addCoffeeFromPhoto,
      ),
    ),
  ),
  _Destination(
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights,
    label: (l) => l.navStats,
  ),
  _Destination(
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    label: (l) => l.navSettings,
  ),
];

/// Asks camera or gallery, then opens the new-coffee form on that source.
Future<void> _addCoffeeFromPhoto(BuildContext context) async {
  final source = await pickPhotoSource(context);
  if (source != null && context.mounted) {
    unawaited(context.push(AppRoutes.coffeeNew, extra: source));
  }
}

/// Bottom-navigation scaffold around the tab branches.
class AppShell extends ConsumerWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  Widget _fabs(
    BuildContext context,
    _ShellAction action,
    AppLocalizations l10n,
    Handedness handedness,
  ) {
    final main = FloatingActionButton.extended(
      onPressed: () => action.onPressed(context),
      icon: Icon(action.icon),
      label: Text(action.label(l10n)),
    );
    final secondary = action.secondary;
    if (secondary == null) return main;
    // Physical alignment: a hand does not mirror in RTL.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: handedness.crossAxis,
        spacing: Spacing.m,
        children: [
          FloatingActionButton.small(
            heroTag: null,
            tooltip: secondary.label(l10n),
            onPressed: () => secondary.onPressed(context),
            child: Icon(secondary.icon),
          ),
          main,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final action = _destinations[shell.currentIndex].action;
    final handedness = ref.watch(handednessProvider);
    final order = handedness.navOrder(_destinations.length);
    return Scaffold(
      body: shell,
      floatingActionButton: action == null
          ? null
          : _fabs(context, action, l10n, handedness),
      floatingActionButtonLocation: handedness.fabLocation,
      // Physical order, not mirrored by RTL (like HandedActionPair).
      bottomNavigationBar: Directionality(
        textDirection: TextDirection.ltr,
        child: NavigationBar(
          selectedIndex: order.indexOf(shell.currentIndex),
          onDestinationSelected: (v) => shell.goBranch(
            order[v],
            initialLocation: order[v] == shell.currentIndex,
          ),
          destinations: [
            for (final i in order)
              Directionality(
                textDirection: Directionality.of(context),
                child: NavigationDestination(
                  icon: Icon(_destinations[i].icon),
                  selectedIcon: Icon(_destinations[i].selectedIcon),
                  label: _destinations[i].label(l10n),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
