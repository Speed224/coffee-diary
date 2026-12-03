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
