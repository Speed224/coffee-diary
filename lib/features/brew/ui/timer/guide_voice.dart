import 'dart:async';
import 'dart:math' as math;

import '../../../../core/brew/guide_speech.dart';
import '../../../../core/brew/guide_text.dart';
import '../../../../core/brew/guided_plan.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/platform/speech.dart';
import '../../../../core/settings/app_settings.dart';
import 'brew_timer.dart';

/// The voice coach of a guided run (ADR-0056, ADR-0062): says each step at its
/// start, how long to wait after a pour, and counts 3-2-1 before a step.
///
/// The brew form calls [update] on every timer event; a one-shot timer wakes
/// it for the next cue. Settings are read at each call, so the switch applies
/// to the next cue. Cues that pass while the voice is off are skipped
/// silently and no timer runs.
class GuideVoice {
  /// Creates the coach; [l10n] gives the app language's strings at the time.
  GuideVoice({
    required this.speech,
    required this.settings,
    required this.l10n,
    this.onLost,
    this.schedule = Timer.new,
  });

  /// Makes the one-shot timer of the next cue (tests pass a recorder).
  final Timer Function(Duration, void Function()) schedule;

  /// The text-to-speech service.
  final Speech speech;

  /// Reads the current settings.
  final AppSettings Function() settings;

  /// The strings of the app language at the time of the call.
  final AppLocalizations Function() l10n;

  /// Called once when the voice turns out not to be usable (it disappeared
  /// after it was switched on); the coach then stays silent.
  final void Function(SpeechStatus status)? onLost;

  int _said = 0;
  SpeechStatus? _status;
  bool _told = false;
  Timer? _next;
  GuidedPlan? _plan;
  List<GuideCue> _cues = const [];

  /// Cues of the plan already said (or passed with the voice off).
  int get said => _said;

  /// Follows [timer]: idle starts over, paused is quiet, running says the
  /// cues that are due and schedules the next one (one one-shot timer).
  Future<void> update(BrewTimer timer) async {
    final on = settings().guideVoice;
    switch (timer.status) {
      case TimerStatus.idle:
        _said = 0;
        _next?.cancel();
        if (on) await speech.stop();
        return;
      case TimerStatus.paused:
        _next?.cancel();
        if (on) await speech.stop();
        return;
      case TimerStatus.running:
        break;
    }
    // Read before any await: the form may be gone by the time speech is ready.
    final strings = l10n();
    final g = timer.guide;
    if (g == null) return;
    if (!identical(g, _plan)) {
      _plan = g;
      _cues = guideCues(g);
    }
    final elapsed = timer.elapsed().inMilliseconds;
    final r = guideSpeechAt(
      _cues,
      elapsedMs: elapsed,
      shiftMs: timer.guideShiftMs,
      said: _said,
    );
    _said = r.said;
    _next?.cancel();
    final at = r.nextAtMs;
    if (on && at != null) {
      _next = schedule(
        Duration(milliseconds: math.max(0, at - elapsed)),
        () => unawaited(update(timer)),
      );
    }
    final say = r.speech;
    if (say == null || !on || !await _ready()) return;
    // A pause or a reset while the engine got ready: stay quiet.
    if (timer.status != TimerStatus.running) return;
    await speech.speak(
      guideSpeechText(strings, say, grams: guideSpokenGrams(strings)),
    );
  }

  Future<bool> _ready() async {
    _status ??= await speech.prepare(l10n().localeName);
    final status = _status!;
    if (status != SpeechStatus.ready && !_told) {
      _told = true;
      onLost?.call(status);
    }
    return status == SpeechStatus.ready;
  }

  /// Forgets what the engine said (the switch was turned on again, perhaps
  /// after a voice was installed).
  void forget() {
    _status = null;
    _told = false;
  }

  /// Stops speaking.
  Future<void> stop() {
    _next?.cancel();
    return speech.stop();
  }

  /// Frees the engine (screen left).
  Future<void> release() {
    _next?.cancel();
    _status = null;
    return speech.release();
  }
}
