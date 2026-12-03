part of 'brew_timer.dart';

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

/// The guided half of [BrewTimer] (ADR-0049): the step engine over the same
/// state, in the same library so it uses the same private transitions.
extension GuidedTimer on BrewTimer {
  /// Whether Next step is offered: a guided run with an event left.
  bool get canSkipStep =>
      _status == TimerStatus.running &&
      _guide != null &&
      _fired < _guide!.events.length &&
      elapsed() < maxBrewTime;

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
      _changed();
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
}
