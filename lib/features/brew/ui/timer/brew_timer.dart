import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/brew/guided_plan.dart';
import '../../../../core/brew/recipe_plan.dart';
import 'brew_clock.dart';

/// Where the timer is.
enum TimerStatus {
  /// Not started (or reset).
  idle,

  /// Counting.
  running,

  /// Paused: the total is set; Save, Resume (after a live run), Undo, Reset.
  paused,
}

/// What the big button does next (ADR-0044).
enum TimerAction {
  /// Start the clock (and the bloom pour, or the first pour).
  start,

  /// Close the open pour or the bloom pour.
  endPour,

  /// Close the bloom.
  endBloom,

  /// Start the next pour.
  startPour,

  /// Pause: nothing else is left (or the clock reached [maxBrewTime]).
  pause,
}

/// What an accepted tap did; feedback (haptics, sound, keep-awake) and the
/// form's dirty flag follow it.
enum TimerEvent {
  /// The timer started.
  started,

  /// A pour started.
  pourStarted,

  /// A pour (or the bloom pour) ended.
  pourEnded,

  /// The bloom ended.
  bloomEnded,

  /// The timer paused.
  paused,

  /// The timer continued after a pause.
  resumed,

  /// The last tap was undone.
  undone,

  /// Time and marks were cleared.
  reset,

  /// A guided step is a few seconds away (light cue; no tap).
  stepSoon,

  /// A guided step started by itself (strong cue; no tap).
  stepDue,

  /// The user tapped Next step.
  stepSkipped,
}

/// Seconds before a guided step at which [TimerEvent.stepSoon] fires.
const Duration stepLead = Duration(seconds: 3);

/// No lead cue for a step closer than this to the one before it.
const Duration stepLeadMinGap = Duration(seconds: 4);

/// One pour of the timer; [end] is null while open (or unknown when loaded).
typedef _Pour = ({Duration start, Duration? end});

/// Everything an undo restores.
class _Snapshot {
  _Snapshot(BrewTimer t)
    : status = t._status,
      startedAt = t._startedAt,
      wall0 = t._wall0,
      mono0 = t._mono0,
      banked = t._banked,
      total = t._total,
      bloomPourEnd = t._bloomPourEnd,
      bloomEnd = t._bloomEnd,
      bloomPourOpen = t._bloomPourOpen,
      bloomOpen = t._bloomOpen,
      pours = List.of(t._pours),
      live = t._live,
      shiftMs = t._shiftMs,
      fired = t._fired,
      soonDone = t._soonDone;

  final TimerStatus status;
  final DateTime? startedAt;
  final DateTime? wall0;
  final Duration mono0;
  final Duration banked;
  final Duration? total;
  final Duration? bloomPourEnd;
  final Duration? bloomEnd;
  final bool bloomPourOpen;
  final bool bloomOpen;
  final List<_Pour> pours;
  final bool live;
  final int shiftMs;
  final int fired;
  final int soonDone;
}

/// The brew timer state machine (ADR-0013, ADR-0044).
///
/// State is the start pair (wall and monotonic) of the current running span,
/// the time banked by earlier spans, the marks and the total, never a
/// counter. It reads time only through [BrewClock]. Paused time is not
/// counted: Resume starts a new span on top of the banked total.
///
/// The phases are data ([TimerPhases]): with a bloom, Start opens the bloom
/// pour, then End pour, End bloom; with pours, Start pour and End pour
/// alternate (without a bloom, Start also opens the first pour). Starting a
/// pour or pausing closes whatever is open at that instant. Every accepted
/// tap can be undone (an auto-close goes with the tap that caused it).
///
/// Guided mode (ADR-0049): with a guided plan attached ([guide]) the same
/// machine is driven by the plan. [tick] fires every planned event that is
/// due through the transitions the buttons use, each recorded at its
/// planned instant. Next step ([skipStep]) fires the next planned event now
/// and moves the rest earlier; Pause holds the plan (a pour in progress is
/// not split, paused time is not counted).
///
/// Every accepted action starts a [tapGuard] window in which all controls
/// ignore taps. Auto events do not.
class BrewTimer extends ChangeNotifier {
  /// Creates a timer; [initial] times load it paused (or idle when empty).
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
  DateTime? _wall0;
  Duration _mono0 = Duration.zero;
  Duration _banked = Duration.zero;
  Duration? _total;
  Duration? _bloomPourEnd;
  Duration? _bloomEnd;
  bool _bloomPourOpen = false;
  bool _bloomOpen = false;
  final List<_Pour> _pours = [];
  bool _live = false;
  final List<_Snapshot> _history = [];
  Duration? _lastAction;
  GuidedPlan? _guide;
  int _shiftMs = 0;
  int _fired = 0;
  int _soonDone = 0;

  /// Where the timer is.
  TimerStatus get status => _status;

  /// The phases the big button walks through.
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

  /// The attached guided plan; null for the normal manual timer.
  GuidedPlan? get guide => _guide;

  /// Whether a guided plan is attached.
  bool get guided => _guide != null;

  /// How far the pending steps moved (<= 0, ms) after Next step.
  int get guideShiftMs => _shiftMs;

  /// How many of the plan's events are done.
  int get guideFired => _fired;

  /// Attaches the guided [plan] for the next Start (null, or a plan without
  /// times, clears it). Idle or showing loaded times: just sets it. Paused
  /// after a live run: a different plan (or none) detaches the guide, closing
  /// what is open at the total, and the rest of the run is manual; a manual
  /// run never gains one. Throws [StateError] while running.
  set guide(RecipePlan? plan) {
    if (_status == TimerStatus.running) {
      throw StateError('The guide cannot change while the timer runs');
    }
    final next = plan != null && plan.isGuided ? plan : null;
    if (next == _guide?.plan) return;
    if (_status == TimerStatus.paused && _live) {
      if (_guide == null) return;
      final total = _total!;
      // A pour that starts at the total has no length: drop it.
      if (_openPour && _pours.last.start >= total) _pours.removeLast();
      _closeAll(total);
      _guide = null;
    } else {
      _guide = next == null ? null : GuidedPlan(next);
    }
    notifyListeners();
  }

  /// UTC wall-clock start of the run; null when idle or loaded from storage.
  DateTime? get startedAt => _startedAt;

  /// What the big button does next; null unless idle or running (paused:
  /// the bar shows Save there).
  TimerAction? get nextAction =>
      _actionAt(_status == TimerStatus.running ? elapsed() : Duration.zero);

  // The action for a reading [at] taken once, so a tap decides and marks on
  // the same value. At the clamp only pause is left (no marks at the total).
  TimerAction? _actionAt(Duration at) {
    switch (_status) {
      case TimerStatus.idle:
        return TimerAction.start;
      case TimerStatus.paused:
        return null;
      case TimerStatus.running:
        if (at >= maxBrewTime || _guide != null) return TimerAction.pause;
        if (_bloomPourOpen) return TimerAction.endPour;
        if (_bloomOpen) return TimerAction.endBloom;
        if (_openPour) return TimerAction.endPour;
        if (_phases.pours && _pours.length < maxPours) {
          return TimerAction.startPour;
        }
        return TimerAction.pause;
    }
  }

  bool get _openPour => _pours.isNotEmpty && _pours.last.end == null;

  /// Whether the next big-button action concerns the bloom (painted green):
  /// Start of a method with a bloom, or the open bloom pour or bloom.
  bool get nextIsBloom => switch (_status) {
    TimerStatus.idle => _guide?.startsWithBloom ?? _phases.bloom,
    TimerStatus.running => _guide == null && (_bloomPourOpen || _bloomOpen),
    TimerStatus.paused => false,
  };

  /// Whether the bloom (its water or its rest) is still open.
  bool get bloomOpen => _bloomPourOpen || _bloomOpen;

  /// Whether the separate Pause button is shown (running, and the big
  /// button is not Pause already).
  bool get showsPause =>
      _status == TimerStatus.running && nextAction != TimerAction.pause;

  /// Whether the timer can continue: paused after a live run, not after load.
  bool get canResume => _status == TimerStatus.paused && _live;

  /// Whether Undo has a tap to take back.
  bool get canUndo => _status != TimerStatus.idle && _history.isNotEmpty;

  /// Whether Reset is offered: only while paused (loaded times included); a
  /// running brew is paused first.
  bool get canReset => _status == TimerStatus.paused;

  /// Whether the small "Start pour" skip-ahead is offered: running with
  /// pours left, and the big button is End bloom (the bloom water already
  /// ended) or End pour of a pour after the bloom. Not for the bloom water.
  bool get canSkipToPour {
    if (_status != TimerStatus.running || _bloomPourOpen || guided) {
      return false;
    }
    if (!_phases.pours || _pours.length >= maxPours) return false;
    final next = nextAction;
    return (next == TimerAction.endBloom && _bloomOpen) ||
        (next == TimerAction.endPour && _openPour);
  }

  /// Whether Next step is offered: a guided run with an event left.
  bool get canSkipStep =>
      _status == TimerStatus.running &&
      _guide != null &&
      _fired < _guide!.events.length &&
      elapsed() < maxBrewTime;

  /// Time shown: 0 when idle, the total when paused; while running, the
  /// banked time plus the ADR-0013 rule for the current span, clamped to
  /// [maxBrewTime].
  Duration elapsed() {
    switch (_status) {
      case TimerStatus.idle:
        return Duration.zero;
      case TimerStatus.paused:
        return _total!;
      case TimerStatus.running:
        final wall = _clock.now().difference(_wall0!);
        final mono = _clock.monotonic() - _mono0;
        var span = mono;
        if (wall > mono) {
          // Move the monotonic origin back by the gap, so later readings never
          // fall below this one even if the wall clock is set back.
          _mono0 -= wall - mono;
          span = wall;
        }
        if (span.isNegative) span = Duration.zero;
        final value = _banked + span;
        return value > maxBrewTime ? maxBrewTime : value;
    }
  }

  /// When the bloom water stopped, from the start.
  Duration? get bloomPourEnd => _bloomPourEnd;

  /// When the bloom ended, from the start.
  Duration? get bloomEnd => _bloomEnd;

  /// The pours so far as intervals (an open pour has no end).
  List<({Duration start, Duration? end})> get pours =>
      List.unmodifiable(_pours);

  /// Whether a tap would be accepted now (outside the guard window).
  bool acceptsTap() {
    final last = _lastAction;
    return last == null || _clock.monotonic() - last >= tapGuard;
  }

  /// Records the undo point, applies [change] and reports [event].
  TimerEvent _accept(TimerEvent event, void Function() change) {
    _history.add(_Snapshot(this));
    change();
    _lastAction = _clock.monotonic();
    notifyListeners();
    return event;
  }

  /// The big button: start, end pour, end bloom, start pour or pause. Null
  /// when guarded or paused.
  TimerEvent? next() {
    if (!acceptsTap()) return null;
    final at = elapsed();
    _tick(at);
    switch (_actionAt(at)) {
      case null:
        return null;
      case TimerAction.start:
        return _accept(TimerEvent.started, _start);
      case TimerAction.endPour:
        return _accept(TimerEvent.pourEnded, () {
          if (_bloomPourOpen) {
            _bloomPourEnd = at;
            _bloomPourOpen = false;
          } else {
            _closePour(at);
          }
        });
      case TimerAction.endBloom:
        return _accept(TimerEvent.bloomEnded, () {
          _bloomEnd = at;
          _bloomOpen = false;
        });
      case TimerAction.startPour:
        return _accept(TimerEvent.pourStarted, () => _startPour(at));
      case TimerAction.pause:
        return _accept(TimerEvent.paused, () => _pause(at));
    }
  }

  void _start() {
    _clear();
    _status = TimerStatus.running;
    _live = true;
    _startedAt = _clock.now().toUtc();
    _wall0 = _clock.now();
    _mono0 = _clock.monotonic();
    final g = _guide;
    if (g != null ? g.startsWithBloom : _phases.bloom) {
      _bloomPourOpen = true;
      _bloomOpen = true;
    } else if (g != null ? g.startsWithPour : _phases.pours) {
      _pours.add((start: Duration.zero, end: null));
    }
  }

  // Closes everything open at [at]: the bloom pour, the bloom, a pour.
  void _closeAll(Duration at) {
    if (_bloomPourOpen) _bloomPourEnd = at;
    if (_bloomOpen) _bloomEnd = at;
    _bloomPourOpen = false;
    _bloomOpen = false;
    _closePour(at);
  }

  void _closePour(Duration at) {
    if (_openPour) _pours.last = (start: _pours.last.start, end: at);
  }

  void _startPour(Duration at) {
    _closeAll(at);
    _pours.add((start: at, end: null));
  }

  void _pause(Duration at) {
    // A guided pause holds what is open: it continues after Resume.
    if (_guide == null) _closeAll(at);
    _total = at;
    _banked = at;
    _status = TimerStatus.paused;
  }

  /// Starts the next pour now, closing an open pour or bloom at the same
  /// instant (the big button once nothing is open, the small skip-ahead
  /// while the bloom or a pour is open; see [canSkipToPour]). One undo
  /// takes back the pour and its auto-close. Null when guarded, not
  /// running, the method has no pours or [maxPours] is reached.
  TimerEvent? startPour() {
    if (_status != TimerStatus.running || !acceptsTap()) return null;
    if (!_phases.pours || _pours.length >= maxPours || guided) return null;
    final at = elapsed();
    if (at >= maxBrewTime) return null;
    return _accept(TimerEvent.pourStarted, () => _startPour(at));
  }

  /// The Pause button: closes whatever is open and sets the total. Null when
  /// guarded or not running.
  TimerEvent? pause() {
    if (_status != TimerStatus.running || !acceptsTap()) return null;
    final at = elapsed();
    _tick(at);
    return _accept(TimerEvent.paused, () => _pause(at));
  }

  /// Continues after a pause; the paused time is not counted. Null when
  /// guarded or not resumable.
  TimerEvent? resume() {
    if (!canResume || !acceptsTap()) return null;
    return _accept(TimerEvent.resumed, () {
      _banked = _total!;
      _total = null;
      _wall0 = _clock.now();
      _mono0 = _clock.monotonic();
      _status = TimerStatus.running;
    });
  }

  /// Takes back the last accepted tap (with any auto-close it caused). Undo
  /// of a pause continues as if it never happened. Null when guarded or
  /// nothing is left to undo.
  TimerEvent? undo() {
    if (!canUndo || !acceptsTap()) return null;
    final s = _history.removeLast();
    _status = s.status;
    _startedAt = s.startedAt;
    // Same span: keep the origin moved back after a sleep (never decreasing).
    if (s.wall0 != _wall0 || s.mono0 < _mono0) _mono0 = s.mono0;
    _wall0 = s.wall0;
    _banked = s.banked;
    _total = s.total;
    _bloomPourEnd = s.bloomPourEnd;
    _bloomEnd = s.bloomEnd;
    _bloomPourOpen = s.bloomPourOpen;
    _bloomOpen = s.bloomOpen;
    _pours
      ..clear()
      ..addAll(s.pours);
    _live = s.live;
    _shiftMs = s.shiftMs;
    _fired = s.fired;
    _soonDone = s.soonDone;
    _lastAction = _clock.monotonic();
    notifyListeners();
    return TimerEvent.undone;
  }

  /// Clears time and marks (after the bar's confirm). Null when guarded or
  /// idle.
  TimerEvent? reset() {
    if (!canReset || !acceptsTap()) return null;
    _clear();
    _history.clear();
    _lastAction = _clock.monotonic();
    notifyListeners();
    return TimerEvent.reset;
  }

  // Clears the run; the undo history is the caller's business (Start keeps
  // it so Start can be undone).
  void _clear() {
    _status = TimerStatus.idle;
    _startedAt = null;
    _wall0 = null;
    _mono0 = Duration.zero;
    _banked = Duration.zero;
    _total = null;
    _bloomPourEnd = null;
    _bloomEnd = null;
    _bloomPourOpen = false;
    _bloomOpen = false;
    _pours.clear();
    _live = false;
    _shiftMs = 0;
    _fired = 0;
    _soonDone = 0;
  }

  /// Shows stored or edited times: paused (not resumable, nothing to undo),
  /// or idle when [t] has no total.
  void load(BrewTiming t) {
    _clear();
    _history.clear();
    final total = t.totalMs;
    if (total != null) {
      Duration ms(int v) => Duration(milliseconds: v);
      _status = TimerStatus.paused;
      _total = ms(total);
      _banked = _total!;
      _bloomPourEnd = t.bloomPourEndMs == null ? null : ms(t.bloomPourEndMs!);
      _bloomEnd = t.bloomEndMs == null ? null : ms(t.bloomEndMs!);
      _pours.addAll([
        for (final p in t.pours)
          (start: ms(p.startMs), end: p.endMs == null ? null : ms(p.endMs!)),
      ]);
    }
    notifyListeners();
  }

  /// The marks so far in milliseconds; the total is null while running and
  /// an open pour has no end. For the live timeline. A guided run paused
  /// with something open shows it closed at the total (a pour that starts
  /// at the total has no length and is left out); the timer itself keeps it
  /// open until Resume.
  BrewTiming get marks {
    final total = _total;
    final hold = total != null && _guide != null && _live;
    int? ms(Duration? d, {bool open = false}) =>
        (hold && open ? total : d)?.inMilliseconds;
    return BrewTiming(
      totalMs: total?.inMilliseconds,
      bloomPourEndMs: ms(_bloomPourEnd, open: _bloomPourOpen),
      bloomEndMs: ms(_bloomEnd, open: _bloomOpen),
      pours: [
        for (final p in _pours)
          if (!(hold && p.end == null && p.start >= total))
            PourInterval(
              p.start.inMilliseconds,
              ms(p.end, open: p.end == null),
            ),
      ],
    );
  }

  /// Fires the guided events that are due at the clock's reading and
  /// returns the cue to give: [TimerEvent.stepDue] when any fired (once,
  /// also after a catch-up), else [TimerEvent.stepSoon] when the next
  /// group is at most [stepLead] away, its lead cue was not given and it
  /// is [stepLeadMinGap] or more after the previous group. Empty unless a
  /// guided run is running. Called by the bar's ticker; a tap starts it too
  /// (with its own reading) and no auto event starts the tap guard.
  List<TimerEvent> tick() =>
      _status == TimerStatus.running ? _tick(elapsed()) : const [];

  List<TimerEvent> _tick(Duration at) {
    final g = _guide;
    if (g == null || _status != TimerStatus.running) return const [];
    final now = at.inMilliseconds;
    var any = false;
    while (_fired < g.events.length) {
      final e = g.events[_fired];
      final when = e.atMs + _shiftMs;
      if (when > now) break;
      _apply(e, Duration(milliseconds: when));
      _fired++;
      any = true;
    }
    if (any) {
      _soonDone = math.max(_soonDone, _fired);
      notifyListeners();
      return const [TimerEvent.stepDue];
    }
    if (_fired < g.events.length && _soonDone <= _fired) {
      final e = g.events[_fired];
      final before = _fired == 0 ? 0 : g.events[_fired - 1].atMs;
      if (e.atMs + _shiftMs - now <= stepLead.inMilliseconds &&
          e.atMs - before >= stepLeadMinGap.inMilliseconds) {
        _soonDone = g.groupEnd(_fired);
        return const [TimerEvent.stepSoon];
      }
    }
    return const [];
  }

  // One planned event, through the transitions the buttons use.
  void _apply(GuideEvent e, Duration at) {
    switch (e.kind) {
      case GuideEventKind.bloomPourEnd:
        _bloomPourEnd = at;
        _bloomPourOpen = false;
      case GuideEventKind.pourStart:
        _startPour(at);
      case GuideEventKind.pourEnd:
        _closePour(at);
      case GuideEventKind.action || GuideEventKind.end:
        break;
    }
  }

  // The latest recorded instant, so Next step never records a zero-length
  // pour or bloom.
  Duration get _lastMark {
    var last = _bloomEnd ?? _bloomPourEnd ?? Duration.zero;
    for (final p in _pours) {
      final t = p.end ?? p.start;
      if (t > last) last = t;
    }
    return last;
  }

  /// Next step: the next planned group (the end of the pour in progress, the
  /// next start, an action) happens now and every later step moves earlier
  /// by the same amount. Null when guarded, not guided or nothing is left.
  TimerEvent? skipStep() {
    if (!canSkipStep || !acceptsTap()) return null;
    final at = elapsed();
    _tick(at);
    final g = _guide!;
    if (_fired >= g.events.length) return null;
    return _accept(TimerEvent.stepSkipped, () {
      final floor = _lastMark;
      final when = at > floor ? at : floor + const Duration(milliseconds: 1);
      final end = g.groupEnd(_fired);
      _shiftMs = when.inMilliseconds - g.events[_fired].atMs;
      for (; _fired < end; _fired++) {
        _apply(g.events[_fired], when);
      }
      _soonDone = math.max(_soonDone, _fired);
    });
  }

  /// The times in milliseconds; empty when idle. Throws [StateError] while
  /// running.
  BrewTiming toTiming() {
    switch (_status) {
      case TimerStatus.idle:
        return const BrewTiming();
      case TimerStatus.running:
        throw StateError('The timer is still running');
      case TimerStatus.paused:
        return marks;
    }
  }
}
