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
import '../core/ui/icon_action_button.dart';
import '../core/ui/tokens.dart';
import '../features/stock/ui/widgets/stock_search_bar.dart';
import 'router.dart';

/// The primary action of a tab, shown as the shell FAB (an [AddFab]).
class _ShellAction {
  const _ShellAction({
    required this.label,
    required this.onPressed,
    this.icon = addIcon,
    this.secondary,
  });

  /// A small button beside this one, on its inner side (in the tab's bar).
  final _ShellAction? secondary;

  /// The secondary's glyph; the primary is always the add FAB's "+".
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
    this.bottom,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations) label;
  final _ShellAction? action;

  /// A bar between the tab and the navigation (Stock's row) that holds the
  /// tab's buttons (inner to outer); lifted above the keyboard while typing
  /// in it. Tabs without one float the primary [AddFab] above the navigation.
  final Widget Function(List<Widget> actions)? bottom;
}

// Order matches the branches of the shell route.
final List<_Destination> _destinations = [
  _Destination(
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book,
    label: (l) => l.navDiary,
    action: _ShellAction(
      label: (l) => l.brewNew,
      onPressed: (context) => context.push(AppRoutes.brewNew),
    ),
  ),
  _Destination(
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    label: (l) => l.navStock,
    action: _ShellAction(
      label: (l) => l.stockAddCoffee,
      onPressed: (context) => context.push(AppRoutes.coffeeNew),
      secondary: _ShellAction(
        icon: Icons.photo_camera_outlined,
        label: (l) => l.stockAddFromPhoto,
        onPressed: _addCoffeeFromPhoto,
      ),
    ),
    bottom: (actions) => StockSearchBar(actions: actions),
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
  if (!handedness.centered) return (side: 0, labels: scaler);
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
class AppShell extends ConsumerStatefulWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A menu, sheet or dialog belongs to the tab it was opened on: leaving
    // the tab closes it (they live on the root navigator, above the shell).
    if (oldWidget.shell.currentIndex != widget.shell.currentIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(
          context,
          rootNavigator: true,
        ).popUntil((route) => route is! PopupRoute);
      });
    }
  }

  /// Icon-only buttons (the long-press menu must not be covered by a label),
  /// named by their tooltips, inner to outer: the secondary, then the primary.
  List<Widget> _buttons(
    BuildContext context,
    _ShellAction action,
    AppLocalizations l10n,
  ) {
    final secondary = action.secondary;
    return [
      if (secondary != null)
        IconFab(
          small: true,
          icon: secondary.icon,
          label: secondary.label(l10n),
          onPressed: () => secondary.onPressed(context),
        ),
      AddFab(
        label: action.label(l10n),
        onPressed: () => action.onPressed(context),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    final l10n = context.l10n;
    final destination = _destinations[shell.currentIndex];
    final action = destination.action;
    final bottom = destination.bottom;
    final handedness = ref.watch(handednessProvider);
    final order = handedness.navOrder(_destinations.length);
    // Typing in the tab's bottom bar (Stock's search; no other field lives
    // on a tab, and a pushed page or dialog makes the shell not current):
    // the bar alone rides on the keyboard, the navigation and the FABs step
    // aside (the row keeps only its field). Scaffold never lifts its bottom
    // bar itself.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typing =
        bottom != null &&
        keyboard > 0 &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final buttons = action == null || typing
        ? <Widget>[]
        : _buttons(context, action, l10n);
    return Scaffold(
      body: shell,
      // No frills between tabs (owner): the FABs appear, disappear and move
      // instantly. The slot is never null (an empty box on tabs without an
      // action), so Scaffold keeps no exiting copy of the previous FAB; an
      // empty FAB reserves no room. A tab with a bar holds its buttons in
      // the bar instead (no FAB slot).
      // Without a bar only the primary floats: a secondary needs a bar.
      floatingActionButton: bottom != null || buttons.isEmpty
          ? const SizedBox.shrink()
          : buttons.last,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButtonLocation: handedness.fabLocation,
      // The tab's bar stays the first child, so its field keeps its focus
      // when the navigation leaves; the key keeps the navigation's state
      // when a tab with a bar comes or goes.
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: typing ? keyboard : 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bottom != null) bottom(buttons),
            if (!typing)
              KeyedSubtree(
                key: const ValueKey(#navigation),
                child: _navigation(l10n, handedness, order),
              ),
          ],
        ),
      ),
    );
  }

  /// Physical order, not mirrored by RTL (like HandedActionPair). Centered
  /// modes pack the destinations in the middle through the bar's own
  /// SafeArea (side padding), so its background still spans the whole width.
  /// The Builder reads the slot's MediaQuery, which Scaffold has stripped
  /// of the top inset: the shell's own one would let the bar's SafeArea
  /// add the status bar height to the bar (rc.6 empty band).
  Widget _navigation(
    AppLocalizations l10n,
    Handedness handedness,
    List<int> order,
  ) {
    final shell = widget.shell;
    return Builder(
      builder: (context) {
        final media = MediaQuery.of(context);
        final nav = _navLayout(context, l10n, handedness, media.size.width);
        return MediaQuery(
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
        );
      },
    );
  }
}
