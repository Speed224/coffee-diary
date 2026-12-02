import 'package:material_ui/material_ui.dart';

/// Page transition timing for every route (owner: the 450 ms Android and
/// 500 ms iOS defaults felt slow, "at least half a second").
abstract final class PageMotion {
  /// Opening a page.
  static const Duration push = Duration(milliseconds: 280);

  /// Going back.
  static const Duration pop = Duration(milliseconds: 220);
}

/// The platform default page transitions (predictive back on Android, the
/// Cupertino slide and back swipe on iOS) timed by [PageMotion]. Material
/// routes, go_router's `MaterialPage` included, take their durations from it.
PageTransitionsTheme appPageTransitions() => PageTransitionsTheme(
  builders: {
    for (final MapEntry(:key, :value)
        in const PageTransitionsTheme().builders.entries)
      key: TimedPageTransitionsBuilder(value),
  },
);

/// [inner]'s transition with its own [forward] and [reverse] durations.
class TimedPageTransitionsBuilder extends PageTransitionsBuilder {
  /// Wraps [inner]; durations default to [PageMotion].
  const TimedPageTransitionsBuilder(
    this.inner, {
    this.forward = PageMotion.push,
    this.reverse = PageMotion.pop,
  });

  /// The builder whose look (and gestures) is kept.
  final PageTransitionsBuilder inner;

  /// Push duration.
  final Duration forward;

  /// Pop duration.
  final Duration reverse;

  @override
  Duration get transitionDuration => forward;

  @override
  Duration get reverseTransitionDuration => reverse;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      inner.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => inner.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    child,
  );

  // Value equality: the theme is rebuilt, and ThemeData compares builders.
  @override
  bool operator ==(Object other) =>
      other is TimedPageTransitionsBuilder &&
      other.inner.runtimeType == inner.runtimeType &&
      other.forward == forward &&
      other.reverse == reverse;

  @override
  int get hashCode => Object.hash(inner.runtimeType, forward, reverse);
}
