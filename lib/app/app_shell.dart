import 'dart:async';
import 'dart:math' as math;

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

// NavigationBar clamps its label text scale to this (private upstream).
const double _navLabelMaxScale = 1.3;

// Center mode may shrink the labels to this share of their size, so a long
// label ("Impostazioni") does not spread the band over the whole width.
const double _navLabelMinShrink = 0.85;

/// Layout of the bottom navigation for [handedness] on a bar [width] wide:
/// the empty [side] at each outer edge and the label text scaler.
///
/// Center packs the destinations into a middle band of `count` items, each
/// [Sizes.navCenterItem] wide or as wide as the widest label (selected style,
/// clamped scale, shrunk at most to [_navLabelMinShrink]) plus `Spacing.s`.
/// Labels never wrap unless they would at full width too.
({double side, TextScaler labels}) _navLayout(
  BuildContext context,
  AppLocalizations l10n,
  Handedness handedness,
  double width,
) {
  final scaler = MediaQuery.textScalerOf(context)
      .clamp(maxScaleFactor: _navLabelMaxScale);
  if (handedness != Handedness.center) return (side: 0, labels: scaler);
  final style = Theme.of(context).navigationBarTheme.labelTextStyle
      ?.resolve({WidgetState.selected});
  var widest = 0.0;
  for (final d in _destinations) {
    final painter = TextPainter(
      text: TextSpan(text: d.label(l10n), style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  final count = _destinations.length;
  final item = math.min(
    width / count,
    math.max(Sizes.navCenterItem, widest * _navLabelMinShrink + Spacing.s),
  );
  final shrink = widest == 0
      ? 1.0
      : ((item - Spacing.s) / widest).clamp(_navLabelMinShrink, 1.0);
  final size = style?.fontSize ?? 14;
  return (
    side: handedness.navSideInset(width: width, count: count, item: item),
    labels: shrink == 1
        ? scaler
        : TextScaler.linear(scaler.scale(size) / size * shrink),
  );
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
    final media = MediaQuery.of(context);
    final nav = _navLayout(context, l10n, handedness, media.size.width);
    return Scaffold(
      body: shell,
      // No frills between tabs (owner): the FABs appear, disappear and move
      // instantly. The slot is never null (an empty box on tabs without an
      // action), so Scaffold keeps no exiting copy of the previous FAB.
      floatingActionButton: action == null
          ? const SizedBox.shrink()
          : _fabs(context, action, l10n, handedness),
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButtonLocation: handedness.fabLocation,
      // Physical order, not mirrored by RTL (like HandedActionPair). Center
      // packs the destinations in the middle through the bar's own SafeArea
      // (side padding), so its background still spans the whole width.
      bottomNavigationBar: MediaQuery(
        data: media.copyWith(
          padding: media.padding.copyWith(
            left: math.max(media.padding.left, nav.side),
            right: math.max(media.padding.right, nav.side),
          ),
          textScaler: nav.labels,
        ),
        child: Directionality(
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
      ),
    );
  }
}
