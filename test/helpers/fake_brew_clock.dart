import 'package:coffee_diary/features/brew/ui/timer/brew_clock.dart';

/// A [BrewClock] the test advances by hand: no real waiting.
class FakeBrewClock implements BrewClock {
  /// Starts at [start] (UTC) with the monotonic clock at zero.
  FakeBrewClock([DateTime? start])
    : _wall = start ?? DateTime.utc(2026, 3, 1, 8);

  DateTime _wall;
  Duration _mono = Duration.zero;

  /// Moves both clocks by [by]; [wallExtra] moves only the wall clock forward
  /// (device sleep) and [wallBack] sets it back (clock change).
  void advance(Duration by, {Duration? wallExtra, Duration? wallBack}) {
    _mono += by;
    _wall = _wall.add(by);
    if (wallExtra != null) _wall = _wall.add(wallExtra);
    if (wallBack != null) _wall = _wall.subtract(wallBack);
  }

  @override
  DateTime now() => _wall;

  @override
  Duration monotonic() => _mono;
}
