import 'package:flutter/foundation.dart';

import '../../../../core/brew/brew_timing.dart';
import 'brew_clock.dart';

/// Where the timer is.
enum TimerStatus {
  /// Not started (or cleared).
  idle,

  /// Counting.
  running,

  /// Stopped; the total is set.
  stopped,
}

/// What the big button does next.
enum TimerAction {
  /// Start the timer.
  start,

  /// Mark the end of the bloom.
  endBloom,

  /// Mark a pour.
  pour,

  /// Stop the timer.
  stop,
}

/// What an accepted tap did; feedback (haptics, sound) follows it.
enum TimerEvent {
  /// The timer started.
  started,

  /// The bloom end was marked.
  bloomEnded,

  /// A pour was marked.
  poured,

  /// The timer stopped.
  stopped,

  /// The timer continued after a stop.
  resumed,
}

/// The brew timer state machine (ADR-0013).
///
/// State is a start pair (wall and monotonic), the marks and the total, never
/// a counter. It reads time only through [BrewClock]. Every accepted action
/// starts a [tapGuard] window in which all controls ignore taps.
class BrewTimer extends ChangeNotifier {
  /// Creates a timer; [initial] times start it stopped (or idle when empty).
  BrewTimer({
    required BrewClock clock,
    required TimerPhases phases,
    BrewTiming initial = const BrewTiming(),
  }) {
    _clock = clock;
    _phases = phases;
    load(initial);
  }

  /// Taps closer than this to the last accepted action are ignored (B6).
  static const Duration tapGuard = Duration(milliseconds: 500);

  late final BrewClock _clock;
  TimerPhases _phases = const TimerPhases();
  TimerStatus _status = TimerStatus.idle;
  DateTime? _startedAt;
  Duration _monoStart = Duration.zero;
  Duration? _bloomEnd;
  final List<Duration> _pours = [];
  Duration? _total;
  bool _canResume = false;
  Duration? _lastAction;

  /// Where the timer is.
  TimerStatus get status => _status;

  /// The phases the pill walks through.
  TimerPhases get phases => _phases;

  /// Changes the phases; throws [StateError] while running.
  set phases(TimerPhases p) {
    if (_status == TimerStatus.running) {
      throw StateError('Phases cannot change while the timer runs');
    }
    if (p == _phases) return;
    _phases = p;
    notifyListeners();
  }

  /// UTC wall-clock start of the current run; null when loaded from storage.
  DateTime? get startedAt => _startedAt;

  /// What the pill does next; null once stopped.
  TimerAction? get nextAction =>
      _actionAt(_status == TimerStatus.running ? elapsed() : Duration.zero);

  // The action for a reading [at] taken once, so a tap decides and marks on
  // the same value. At the clamp only stop is left (no marks at the total).
  TimerAction? _actionAt(Duration at) {
    switch (_status) {
      case TimerStatus.idle:
        return TimerAction.start;
      case TimerStatus.stopped:
        return null;
      case TimerStatus.running:
        if (at >= maxBrewTime) return TimerAction.stop;
        if (_phases.bloom && _bloomEnd == null && _pours.isEmpty) {
          return TimerAction.endBloom;
        }
        if (_phases.pours && _pours.length < maxPourMarks) {
          return TimerAction.pour;
        }
        return TimerAction.stop;
    }
  }

  /// Whether the secondary Stop button is shown beside the pill.
  bool get showsStop =>
      _status == TimerStatus.running && nextAction != TimerAction.stop;

  /// Whether the timer can continue: stopped after a live run, not after load.
  bool get canResume => _status == TimerStatus.stopped && _canResume;

  /// Time shown: 0 when idle, the ADR-0013 rule while running (clamped to
  /// [maxBrewTime]), the total once stopped.
  Duration elapsed() {
    switch (_status) {
      case TimerStatus.idle:
        return Duration.zero;
      case TimerStatus.stopped:
        return _total!;
      case TimerStatus.running:
        final wall = _clock.now().difference(_startedAt!);
        final mono = _clock.monotonic() - _monoStart;
        var value = mono;
        if (wall > mono) {
          // Move the monotonic origin back by the gap, so later readings never
          // fall below this one even if the wall clock is set back.
          _monoStart -= wall - mono;
          value = wall;
        }
        if (value.isNegative) return Duration.zero;
        return value > maxBrewTime ? maxBrewTime : value;
    }
  }

  /// When the bloom ended, from the start.
  Duration? get bloomEnd => _bloomEnd;

  /// When each pour was marked, from the start.
  List<Duration> get pours => List.unmodifiable(_pours);

  /// Whether a tap would be accepted now (outside the guard window).
  bool acceptsTap() {
    final last = _lastAction;
    return last == null || _clock.monotonic() - last >= tapGuard;
  }

  TimerEvent _accept(TimerEvent event) {
    _lastAction = _clock.monotonic();
    notifyListeners();
    return event;
  }

  /// The pill: start, end bloom, pour or stop. Null when guarded or stopped.
  TimerEvent? primary() {
    if (!acceptsTap()) return null;
    final at = elapsed();
    switch (_actionAt(at)) {
      case null:
        return null;
      case TimerAction.start:
        _status = TimerStatus.running;
        _startedAt = _clock.now().toUtc();
        _monoStart = _clock.monotonic();
        _bloomEnd = null;
        _pours.clear();
        _total = null;
        _canResume = false;
        return _accept(TimerEvent.started);
      case TimerAction.endBloom:
        _bloomEnd = at;
        return _accept(TimerEvent.bloomEnded);
      case TimerAction.pour:
        _pours.add(at);
        return _accept(TimerEvent.poured);
      case TimerAction.stop:
        return _stop();
    }
  }

  TimerEvent _stop() {
    _total = elapsed();
    _status = TimerStatus.stopped;
    _canResume = true;
    return _accept(TimerEvent.stopped);
  }

  /// The secondary Stop. Null when guarded or not running.
  TimerEvent? stop() {
    if (_status != TimerStatus.running || !acceptsTap()) return null;
    return _stop();
  }

  /// Continues from the original start as if Stop never happened.
  /// Null when guarded or not resumable.
  TimerEvent? resume() {
    if (!canResume || !acceptsTap()) return null;
    _total = null;
    _status = TimerStatus.running;
    return _accept(TimerEvent.resumed);
  }

  /// Shows stored or edited times: stopped (not resumable), or idle when
  /// [t] has no total.
  void load(BrewTiming t) {
    final total = t.totalMs;
    _startedAt = null;
    _canResume = false;
    _bloomEnd = null;
    _pours.clear();
    if (total == null) {
      _status = TimerStatus.idle;
      _total = null;
    } else {
      _status = TimerStatus.stopped;
      _total = Duration(milliseconds: total);
      final bloom = t.bloomEndMs;
      _bloomEnd = bloom == null ? null : Duration(milliseconds: bloom);
      _pours.addAll(t.pourMs.map((ms) => Duration(milliseconds: ms)));
    }
    notifyListeners();
  }

  /// The times in milliseconds; empty when idle. Throws [StateError] while
  /// running.
  BrewTiming toTiming() {
    switch (_status) {
      case TimerStatus.idle:
        return const BrewTiming();
      case TimerStatus.running:
        throw StateError('The timer is still running');
      case TimerStatus.stopped:
        return BrewTiming(
          totalMs: _total!.inMilliseconds,
          bloomEndMs: _bloomEnd?.inMilliseconds,
          pourMs: [for (final p in _pours) p.inMilliseconds],
        );
    }
  }
}
