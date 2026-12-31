import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/platform/launch_actions.dart';
import 'router.dart';
import 'routes.dart';

/// The screen each [LaunchAction] opens; the one action-to-route mapping.
String launchActionRoute(LaunchAction action) => switch (action) {
  LaunchAction.newBrew => AppRoutes.brewNew,
  LaunchAction.openLink => AppRoutes.coffeeImport,
};

/// Opens the screen of a home-screen shortcut or coffee link (ADR-0045, ADR-0050): at cold start, when
/// the native side reports one while running, and on resume.
///
/// Same flow as the reminder taps in `RatingReminderHost`: the native side
/// keeps the action until Dart takes it, so nothing is lost before the first
/// frame.
class LaunchActionHost extends ConsumerStatefulWidget {
  /// Wraps [child], normally the router's navigator.
  const LaunchActionHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  @override
  ConsumerState<LaunchActionHost> createState() => _LaunchActionHostState();
}

class _LaunchActionHostState extends ConsumerState<LaunchActionHost> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<void>? _launched;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_open()));
    _launched = ref
        .read(launchActionsProvider)
        .launched
        .listen((_) => unawaited(_open()));
    unawaited(_open());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_launched?.cancel());
    super.dispose();
  }

  /// Pushes the screen of the waiting action, so whatever is open (an unsaved
  /// form, a running timer) stays underneath. A shortcut whose screen is
  /// already on top does nothing (no second form); a second link replaces the
  /// import preview on top instead of stacking another.
  Future<void> _open() async {
    final request = await ref.read(launchActionsProvider).take();
    if (request == null || !mounted) return;
    final route = launchActionRoute(request.action);
    final router = ref.read(routerProvider);
    final onTop = router.state.uri.path == route;
    if (request.link != null) {
      unawaited(
        onTop
            ? router.pushReplacement(route, extra: request.link)
            : router.push(route, extra: request.link),
      );
    } else if (!onTop) {
      unawaited(router.push(route));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
