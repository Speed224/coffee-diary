import 'dart:async';

/// A [Timer] that fires only through [FakeTimers].
class FakeTimer implements Timer {
  FakeTimer._(this.duration, this.dueAt, this._callback);

  /// The duration it was started with.
  final Duration duration;

  /// Virtual time at which it fires.
  final Duration dueAt;

  final void Function() _callback;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  @override
  void cancel() => isActive = false;
}

/// Manual timers on a virtual clock: nothing fires until [advance] or
/// [fireNext]. Pass [startTimer] where a service takes a timer factory.
class FakeTimers {
  Duration _elapsed = Duration.zero;

  /// Every timer ever started, in order.
  final List<FakeTimer> all = [];

  /// The timers still pending.
  List<FakeTimer> get pending => [
    for (final t in all)
      if (t.isActive) t,
  ];

  /// The most recently started pending timer, or null.
  FakeTimer? get active => pending.lastOrNull;

  /// The factory to inject.
  Timer startTimer(Duration duration, void Function() callback) {
    final timer = FakeTimer._(duration, _elapsed + duration, callback);
    all.add(timer);
    return timer;
  }

  /// Moves virtual time forward and fires the timers that came due, earliest
  /// first.
  void advance(Duration by) {
    final target = _elapsed + by;
    while (true) {
      final due = pending.where((t) => t.dueAt <= target).toList()
        ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
      if (due.isEmpty) break;
      final next = due.first;
      _elapsed = next.dueAt > _elapsed ? next.dueAt : _elapsed;
      next.isActive = false;
      next._callback();
    }
    _elapsed = target;
  }

  /// Fires the pending timer that is due first, whatever its duration.
  void fireNext() {
    final list = pending..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    if (list.isEmpty) return;
    final next = list.first;
    if (next.dueAt > _elapsed) _elapsed = next.dueAt;
    next.isActive = false;
    next._callback();
  }

  /// Forgets everything.
  void clear() {
    for (final t in all) {
      t.isActive = false;
    }
    all.clear();
    _elapsed = Duration.zero;
  }
}
