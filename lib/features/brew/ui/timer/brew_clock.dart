import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The two clocks the brew timer reads (ADR-0013).
abstract interface class BrewClock {
  /// The wall clock; it counts through device sleep but can be changed.
  DateTime now();

  /// A monotonic time; it never goes back but may pause while the device sleeps.
  Duration monotonic();
}

/// The device clocks: `DateTime.now()` and one started [Stopwatch].
class SystemBrewClock implements BrewClock {
  /// Creates the clock and starts its stopwatch.
  SystemBrewClock() : _watch = Stopwatch()..start();

  final Stopwatch _watch;

  @override
  DateTime now() => DateTime.now();

  @override
  Duration monotonic() => _watch.elapsed;
}

/// The brew clock; tests override it with a fake.
final brewClockProvider = Provider<BrewClock>((ref) => SystemBrewClock());
